"""One consent boundary shared by all child-context AI generation routes."""
from datetime import datetime,timezone
import json
from sqlalchemy import func, or_
from .. import models
from ..tenancy import get_child, visible_children, center_id_for
from ..serializers import iso
from ..config import get_settings
from ..errors import AppError
from .center_time import aware, center_zone

def require_provider_consent(child,provider):
    consent=child.consent_record or {}
    restricted=(get_settings().production_like or (get_settings().public_test_mode and consent.get('synthetic_data') is not True)
                or provider!='gemini' or 'external_ai_providers' in consent)
    if (restricted or consent.get('allow_external_ai') is False) and consent.get('allow_external_ai') is not True:
        raise AppError(403,'AI_CONSENT_REQUIRED','Guardian permission is required before sending child information to the AI provider')
    providers=consent.get('external_ai_providers',['gemini'] if consent.get('allow_external_ai') is True else [])
    if restricted and (not isinstance(providers,list) or provider not in providers):
        raise AppError(403,'AI_PROVIDER_CONSENT_REQUIRED','Guardian permission for the selected AI provider is required')


def ai_child_context(db,user,child,purpose):
    if get_settings().production_like and not get_settings().ai_clinical_tasks_enabled:
        raise AppError(503,'AI_CLINICAL_ACCEPTANCE_REQUIRED','AI care tasks are awaiting clinical and data-processing acceptance')
    if user is not None:
        child=get_child(db,user,child.id)
    require_provider_consent(child,get_settings().ai_generation_provider)
    now=datetime.now(timezone.utc);dob=child.birth_date or aware(child.dob).date()
    medical=child.medical or {}
    if medical.get('medications') and medical.get('current_medications') and medical['medications']!=medical['current_medications']:
        raise AppError(422,'AI_SAFETY_CONFLICT','Medication records need clinical reconciliation before AI can use them')
    age=now.year-dob.year-((now.month,now.day)<(dob.month,dob.day))
    context={'data_provenance':'Synthetic testing records; not measured clinical evidence' if (child.consent_record or {}).get('synthetic_data') else 'Recorded care information; observations may be unverified','age':max(0,age),'diagnosis':child.diagnosis,'severity':child.severity,
        'primary_concerns':child.primary_concerns,'therapy_targets':child.therapy_targets,
        'functional_baseline':child.functional_baseline,'home_context':child.home_context}
    if purpose=='diet':
        context['nutrition_profile']=child.nutrition_profile
        context.update({key:(child.medical or {})[key] for key in ('allergies','dietary_restrictions') if key in (child.medical or {})})
        context['safety_status']={key:'unknown' if key not in medical or medical[key] is None else
            'recorded_empty_unverified' if medical[key] in ('',[],{}) else 'reported_unverified'
            for key in ('allergies','dietary_restrictions')}
    if user is not None and user.role!='parent':
        # Explicit medical fields only; never send arbitrary intake JSON or contacts.
        context['medical_history']={key:(child.medical or {})[key] for key in (
            'birth_history','milestones_delay','hearing_issues','vision_issues',
            'conditions','medications','current_medications','allergies','dietary_restrictions')
            if key in (child.medical or {})}
    if db is not None and user is not None:
        context['care_records']=care_records(db,child,parent=user.role=='parent')
        sources=context['care_records'].pop('_source_manifest',[])
        context=bounded_context(context)
        labels={row['source'] for rows in context.get('care_records',{}).values() if isinstance(rows,list)
                for row in rows if isinstance(row,dict) and 'source' in row}
        db.info['ai_context_sources']=[row for row in sources if row['label'] in labels]
        db.info['ai_context_omissions']=context.get('context_omissions',[])
    return context


def resolve_chat_child(db,user,*,child_id=None,child_name=None,parent_id=None):
    """Names are display/input, never an authorization boundary or a guessed match."""
    if child_id:
        child=get_child(db,user,child_id)
        if child_name and child.name.strip().casefold()!=child_name.strip().casefold():
            raise AppError(422,'CHILD_MISMATCH','The child name does not match this conversation')
    else:
        query=visible_children(db,user)
        if parent_id:query=query.filter(models.Child.parent_id==parent_id)
        if child_name:
            query=query.filter(func.lower(func.trim(models.Child.name))==child_name.strip().lower())
        rows=query.order_by(models.Child.name,models.Child.id).limit(2).all()
        if not rows:raise AppError(404,'CHILD_NOT_FOUND','No accessible child matches this name')
        if len(rows)>1:
            raise AppError(409,'CHILD_AMBIGUOUS' if child_name else 'CHILD_REQUIRED',
                'Open the correct child profile to start chat' if child_name else 'Enter a child name to start chat')
        child=get_child(db,user,rows[0].id)
    if parent_id and child.parent_id!=parent_id:
        raise AppError(422,'CHILD_MISMATCH','Child does not belong to this parent')
    return child


SAFETY_FIELDS=frozenset({'allergies','dietary_restrictions','safety','safety_status','conditions',
                         'medical_conditions','medications','current_medications','recorded_medications'})
CONTEXT_LIMIT=58000


def _too_large():
    raise AppError(422,'AI_CONTEXT_TOO_LARGE','Safety context is too large; ask the clinical team to review the record')


def _has_safety(value):
    if isinstance(value,dict):return any(k in SAFETY_FIELDS or _has_safety(v) for k,v in value.items())
    if isinstance(value,list):return any(_has_safety(v) for v in value)
    return False


def _bounded(value,depth=0,*,required=False,notices=None,path='context'):
    """Required facts are exact or rejected; optional omissions are explicit."""
    notices=notices if notices is not None else []
    if required and len(json.dumps(value,ensure_ascii=False,default=str))>CONTEXT_LIMIT:_too_large()
    if depth>=32:_too_large()
    if isinstance(value,str):
        if required or len(value)<=1800:return value
        notices.append(path);return value[:1800]+' [truncated]'
    if depth>=8 and not required and not _has_safety(value):
        notices.append(path);return '[nested content omitted]'
    if isinstance(value,dict):
        result={}
        for i,(key,child) in enumerate(value.items()):
            protected=required or key in SAFETY_FIELDS
            if i>=40 and not protected and not _has_safety(child):notices.append(path+'.'+str(key));continue
            result[str(key)]=_bounded(child,depth+1,required=protected,notices=notices,path=path+'.'+str(key))
        return result
    if isinstance(value,list):
        result=[]
        for i,child in enumerate(value):
            if i>=30 and not required and not _has_safety(child):notices.append(path);continue
            result.append(_bounded(child,depth+1,required=required,notices=notices,path=f'{path}[{i}]'))
        return result
    return iso(value)


def bounded_context(value):
    notices=[];context=_bounded(value,notices=notices)
    if notices:context['context_omissions']=sorted(set(context.get('context_omissions',[])+notices))
    return _fit_context(context)


def _fit_context(context):
    """Omit whole records with an explicit notice rather than send oversized/cut JSON."""
    notices=list(context.get('context_omissions',[]))
    records=context.get('care_records',{})
    while len(json.dumps(context,ensure_ascii=False,default=str))>CONTEXT_LIMIT:
        nonempty=[key for key,value in records.items() if isinstance(value,list) and value and not _has_safety(value)]
        if nonempty:
            largest=max(nonempty,key=lambda key:len(json.dumps(records[key],ensure_ascii=False,default=str)))
            records[largest].pop()
            notices.append(largest)
        else:
            candidates=[key for key in context if key not in {'care_records','context_omissions','age'} and key not in SAFETY_FIELDS and not _has_safety(context[key])]
            if not candidates:_too_large()
            largest=max(candidates,key=lambda key:len(json.dumps(context[key],ensure_ascii=False,default=str)))
            context.pop(largest);notices.append(largest)
        if notices:context['context_omissions']=sorted(set(notices))
    if notices:context['context_omissions']=sorted(set(notices))
    if len(json.dumps(context,ensure_ascii=False,default=str))>CONTEXT_LIMIT:_too_large()
    return context


def care_records(db,child,*,parent,user=None):
    """Read fresh, child-scoped facts. Published plans are separate from AI drafts."""
    now=datetime.now(timezone.utc)
    local_now=now.astimezone(center_zone(db,child.center_id))
    result={'as_of':iso(now),'scope':'parent' if parent else 'clinical',
            'local_date':local_now.date().isoformat(),'timezone':str(local_now.tzinfo),
            'limits':'Most recent records only; absence is not evidence of no condition or progress.',
            'home_plans':[],'diet_plans':[],'progress':[],'goals':[]}
    sources=[]
    def source(row,label):
        sources.append({'label':label,'table':row.__tablename__,'id':row.id,
                        'updated_at':iso(row.updated_at),'version':getattr(row,'version',None)})
        return {'source':label}
    for cls,key,prefix,items in ((models.HomePlan,'home_plans','H','tasks'),(models.DietPlan,'diet_plans','D','meals')):
        plans=db.query(cls).filter_by(center_id=child.center_id,child_id=child.id,is_active=True).filter(
            cls.start_date<=now,cls.end_date>=now).order_by(cls.updated_at.desc(),cls.id).limit(3).all()
        for plan in plans:
            if plan.draft_id:
                draft=db.get(models.AiDraft,plan.draft_id)
                if not draft or draft.status!='approved':continue
            fields=('title','description','start_date','end_date','general_guidelines','dos','donts',
                    'caregiver_instructions','safety',items)
            row={field:getattr(plan,field) for field in fields}
            row.update(**source(plan,f'{prefix}{len(result[key])+1}'),updated_at=iso(plan.updated_at),state='published')
            if not parent:row['notes']=plan.notes
            result[key].append(row)
    for cls,kind,item_field,plan_cls,plan_field in (
        (models.HomeTaskLog,'home_task','task_id',models.HomePlan,'home_plan_id'),
        (models.MealLog,'meal','meal_id',models.DietPlan,'diet_plan_id')):
        logs=db.query(cls).join(plan_cls,getattr(cls,plan_field)==plan_cls.id).filter(
            cls.center_id==child.center_id,cls.child_id==child.id,
            plan_cls.center_id==child.center_id,plan_cls.child_id==child.id).order_by(cls.logged_at.desc(),cls.id).limit(10).all()
        for log in logs:
            verification=db.query(models.Verification).filter_by(center_id=child.center_id,child_id=child.id,
                log_id=log.id,log_type='home' if kind=='home_task' else 'diet').first()
            result['progress'].append({**source(log,f'P{len(result["progress"])+1}'),'kind':kind,
                'date':iso(log.log_date),'item':getattr(log,item_field),'reported_status':log.status,
                'verification':verification.status if verification else 'pending',
                'notes':log.notes if not parent or log.logged_by==child.parent_id else None})
    goals=db.query(models.Goal).filter_by(center_id=child.center_id,child_id=child.id)
    if parent:goals=goals.filter(models.Goal.status.in_(['accepted','active','completed']))
    result['goals']=[{**source(g,f'G{i+1}'),**{k:getattr(g,k) for k in
        ('title','description','status','target_date','updated_at')}} for i,g in enumerate(
        goals.order_by(models.Goal.updated_at.desc(),models.Goal.id).limit(10).all())]
    upcoming=db.query(models.Session).filter_by(center_id=child.center_id,child_id=child.id,status='scheduled').filter(
        models.Session.scheduled_at>=now).order_by(models.Session.scheduled_at,models.Session.id).limit(5).all()
    result['upcoming_sessions']=[{**source(s,f'U{i+1}'),'type':s.type,'status':s.status,
        'scheduled_at':aware(s.scheduled_at).astimezone(local_now.tzinfo).isoformat()} for i,s in enumerate(upcoming)]
    if not parent:
        role=user.role if user else 'therapist'
        assessments=db.query(models.Assessment).filter_by(center_id=child.center_id,child_id=child.id,is_complete=True).order_by(
            models.Assessment.date.desc(),models.Assessment.id).limit(5 if role in ('clinical_psychologist','lead_therapist') else 3).all()
        result['assessments']=[{**source(a,f'A{i+1}'),**{k:getattr(a,k) for k in
            ('date','type','domain_data','domain_scores','overall_score_pct','risk_level','general_notes')}} for i,a in enumerate(assessments)]
        sessions=db.query(models.Session).filter_by(center_id=child.center_id,child_id=child.id).filter(
            models.Session.scheduled_at<=now).order_by(models.Session.scheduled_at.desc(),models.Session.id).limit(10).all()
        result['sessions']=[{**source(s,f'S{i+1}'),**{k:getattr(s,k) for k in
            ('scheduled_at','type','status','notes')}} for i,s in enumerate(sessions)]
        for cls,key,prefix,fields in (
            (models.Alert,'alerts','T',('type','description','severity','priority','status','created_at')),
            (models.Concern,'concerns','C',('category','description','status','created_at')),
            (models.Review,'published_reviews','R',('review_type','period_start','period_end','text_observations','updated_at')),
            (models.Attendance,'attendance','V',('date','status','source','notes'))):
            query=db.query(cls).filter_by(center_id=child.center_id,child_id=child.id)
            if cls is models.Alert:query=query.filter(cls.status.in_(['open','seen','in_progress']))
            elif cls is models.Concern:query=query.filter(cls.status.in_(['open','in_progress']))
            elif cls is models.Review:
                if role in ('lead_therapist','center_head'):
                    query=query.filter(cls.status.in_(['pending','draft','published']))
                else:
                    query=query.filter_by(status='published')
            ordered=cls.date if cls is models.Attendance else cls.updated_at
            result[key]=[{**source(row,f'{prefix}{i+1}'),**{field:getattr(row,field) for field in fields}}
                for i,row in enumerate(query.order_by(ordered.desc(),cls.id).limit(10).all())]
        if role=='dietician':
            diet_reqs=db.query(models.DietRequest).filter_by(center_id=child.center_id,child_id=child.id).order_by(
                models.DietRequest.created_at.desc(),models.DietRequest.id).limit(5).all()
            result['diet_requests']=[{**source(dr,f'DR{i+1}'),'reason':dr.reason,'status':dr.status,
                'requested_by_role':dr.requested_by_role,'notes':dr.notes,'created_at':iso(dr.created_at)}
                for i,dr in enumerate(diet_reqs)]
    result['_source_manifest']=sources
    return result


def chat_child_context(db,user,child):
    base=ai_child_context(db,user,child,'diet')
    if user.role!='parent':
        base['medical_conditions']=_bounded((child.medical or {}).get('conditions',[]),required=True)
        base['recorded_medications']=_bounded((child.medical or {}).get('medications',[]),required=True)
        if user.role=='dietician':
            base['allergies']=_bounded((child.medical or {}).get('allergies',[]),required=True)
            base['dietary_restrictions']=_bounded((child.medical or {}).get('dietary_restrictions',[]),required=True)
            base['allergy_safety_directive']='CRITICAL: Never propose meals containing documented allergens or conflicting with dietary restrictions.'
        elif user.role=='clinical_psychologist':
            base['developmental_domains_guidance']='Assessments cover 15 standard developmental domains. Synthesize observations and progress trends; do not diagnose.'
    if user.role=='parent':
        # These are clinician intake fields, not published caregiver guidance.
        for key in ('functional_baseline','home_context','nutrition_profile'):base.pop(key,None)
    return bounded_context(base)


def chat_general_context(db,user):
    """Context when the conversation is general, administrative or centre-wide rather than child-specific."""
    role=user.role
    cid=center_id_for(user)
    now=datetime.now(timezone.utc)
    if role=='parent':
        kids=visible_children(db,user).all()
        return {
            'scope':'parent_general',
            'registered_children':[{'id':k.id,'name':k.name} for k in kids],
            'guidance':'General caregiving and platform support. For child-specific routines or progress, select that child.'
        }
    elif role in ('lead_therapist','center_head'):
        open_concerns=db.query(models.Concern).filter_by(center_id=cid).filter(models.Concern.status.in_(['open','in_progress'])).count()
        pending_reviews=db.query(models.Review).filter_by(center_id=cid).filter(models.Review.status.in_(['pending','draft'])).count()
        incomplete_sessions=db.query(models.Session).filter_by(center_id=cid,status='completed').filter(
            or_(models.Session.notes.is_(None),models.Session.notes=={})
        ).count()
        scheduled_today=db.query(models.Session).filter_by(center_id=cid,status='scheduled').filter(
            func.date(models.Session.scheduled_at)==now.date()
        ).count()
        return {
            'scope':'centre_oversight',
            'centre_metrics':{
                'open_concerns_count':open_concerns,
                'pending_reviews_count':pending_reviews,
                'incomplete_session_notes_count':incomplete_sessions,
                'sessions_scheduled_today':scheduled_today,
            },
            'guidance':'Supervisory oversight and quality control. Child records require opening the specific child.'
        }
    elif role=='therapist':
        my_sessions_today=db.query(models.Session).filter_by(center_id=cid,therapist_id=user.id,status='scheduled').filter(
            func.date(models.Session.scheduled_at)==now.date()
        ).count()
        my_incomplete_notes=db.query(models.Session).filter_by(center_id=cid,therapist_id=user.id,status='completed').filter(
            or_(models.Session.notes.is_(None),models.Session.notes=={})
        ).count()
        return {
            'scope':'therapist_general',
            'today_scheduled_sessions':my_sessions_today,
            'incomplete_documentation_count':my_incomplete_notes,
            'guidance':'General clinical workflow assistance. Select an assigned child for case-specific assistance.'
        }
    elif role=='dietician':
        pending_requests=db.query(models.DietRequest).filter_by(center_id=cid).filter(
            models.DietRequest.status.in_(['pending','assigned'])
        ).count()
        return {
            'scope':'nutrition_general',
            'pending_diet_requests_count':pending_requests,
            'guidance':'General pediatric nutrition support. Open a specific child for allergy checking and meal plan drafting.'
        }
    elif role=='clinical_psychologist':
        return {
            'scope':'psychology_general',
            'guidance':'Assessment analytics and observation synthesis across 15 developmental domains. Select a child for specific evaluations.'
        }
    return {'scope':'general','role':role}
