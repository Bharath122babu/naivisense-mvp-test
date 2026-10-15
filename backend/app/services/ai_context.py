"""One consent boundary shared by all child-context AI generation routes."""
from datetime import datetime,timezone
import json
from sqlalchemy import func
from .. import models
from ..tenancy import get_child, visible_children
from ..serializers import iso
from ..config import get_settings
from ..errors import AppError
from .center_time import aware

def ai_child_context(db,user,child,purpose):
    if user is not None:
        child=get_child(db,user,child.id)
    if (get_settings().production_like or (get_settings().public_test_mode and (child.consent_record or {}).get('synthetic_data') is not True)) and (child.consent_record or {}).get('allow_external_ai') is not True:
        raise AppError(403,'AI_CONSENT_REQUIRED','Guardian permission is required before sending child information to the AI provider')
    now=datetime.now(timezone.utc);dob=aware(child.dob)
    age=now.year-dob.year-((now.month,now.day)<(dob.month,dob.day))
    context={'data_provenance':'Synthetic testing records; not measured clinical evidence' if (child.consent_record or {}).get('synthetic_data') else 'Recorded care information; observations may be unverified','age':max(0,age),'diagnosis':child.diagnosis,'severity':child.severity,
        'primary_concerns':child.primary_concerns,'therapy_targets':child.therapy_targets,
        'functional_baseline':child.functional_baseline,'home_context':child.home_context}
    if purpose=='diet':
        context['nutrition_profile']=child.nutrition_profile
        context.update({key:(child.medical or {})[key] for key in ('allergies','dietary_restrictions') if key in (child.medical or {})})
    if db is not None and user is not None:
        context['care_records']=care_records(db,child,parent=user.role=='parent')
    return _fit_context(_bounded(context)) if db is not None and user is not None else context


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


def _bounded(value,depth=0):
    """Keep valid JSON and signal bounded context; never slice a serialized object."""
    if isinstance(value,str):return value if len(value)<=1800 else value[:1800]+' [truncated]'
    if depth>=8:return '[nested content omitted]'
    if isinstance(value,dict):return {str(k):_bounded(v,depth+1) for k,v in list(value.items())[:40]}
    if isinstance(value,list):return [_bounded(v,depth+1) for v in value[:30]]
    return iso(value)


def _fit_context(context):
    """Omit whole records with an explicit notice rather than send oversized/cut JSON."""
    notices=[]
    records=context.get('care_records',{})
    while len(json.dumps(context,ensure_ascii=False,default=str))>58000:
        nonempty=[key for key,value in records.items() if isinstance(value,list) and value]
        if nonempty:
            largest=max(nonempty,key=lambda key:len(json.dumps(records[key],ensure_ascii=False,default=str)))
            records[largest].pop()
            notices.append(largest)
        else:
            candidates=[key for key in context if key not in {'care_records','context_omissions','age','allergies','dietary_restrictions'}]
            if not candidates:raise AppError(422,'AI_CONTEXT_TOO_LARGE','Safety context is too large; ask the clinical team to review the record')
            largest=max(candidates,key=lambda key:len(json.dumps(context[key],ensure_ascii=False,default=str)))
            context.pop(largest);notices.append(largest)
    if notices:context['context_omissions']=sorted(set(notices))
    return context


def care_records(db,child,*,parent):
    """Read fresh, child-scoped facts. Published plans are separate from AI drafts."""
    now=datetime.now(timezone.utc)
    result={'as_of':iso(now),'scope':'parent' if parent else 'clinical',
            'limits':'Most recent records only; absence is not evidence of no condition or progress.',
            'home_plans':[],'diet_plans':[],'progress':[],'goals':[]}
    for cls,key,prefix,items in ((models.HomePlan,'home_plans','H','tasks'),(models.DietPlan,'diet_plans','D','meals')):
        plans=db.query(cls).filter_by(center_id=child.center_id,child_id=child.id,is_active=True).filter(
            cls.start_date<=now,cls.end_date>=now).order_by(cls.updated_at.desc(),cls.id).limit(3).all()
        for plan in plans:
            if plan.draft_id:
                draft=db.get(models.AiDraft,plan.draft_id)
                if not draft or draft.status!='approved':continue
            fields=('title','description','start_date','end_date','general_guidelines','dos','donts',
                    'caregiver_instructions','safety',items)
            row={field:_bounded(getattr(plan,field)) for field in fields}
            row.update(source=f'{prefix}{len(result[key])+1}',updated_at=iso(plan.updated_at),state='published')
            if not parent:row['notes']=_bounded(plan.notes)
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
            result['progress'].append({'source':f'P{len(result["progress"])+1}','kind':kind,
                'date':iso(log.log_date),'item':getattr(log,item_field),'reported_status':log.status,
                'verification':verification.status if verification else 'pending',
                'notes':_bounded(log.notes) if not parent or log.logged_by==child.parent_id else None})
    goals=db.query(models.Goal).filter_by(center_id=child.center_id,child_id=child.id)
    if parent:goals=goals.filter(models.Goal.status.in_(['accepted','active','completed']))
    result['goals']=[{'source':f'G{i+1}',**{k:_bounded(getattr(g,k)) for k in
        ('title','description','status','target_date','updated_at')}} for i,g in enumerate(
        goals.order_by(models.Goal.updated_at.desc(),models.Goal.id).limit(10).all())]
    if not parent:
        assessments=db.query(models.Assessment).filter_by(center_id=child.center_id,child_id=child.id,is_complete=True).order_by(
            models.Assessment.date.desc(),models.Assessment.id).limit(3).all()
        result['assessments']=[{'source':f'A{i+1}',**{k:_bounded(getattr(a,k)) for k in
            ('date','type','domain_data','domain_scores','overall_score_pct','risk_level','general_notes')}} for i,a in enumerate(assessments)]
        sessions=db.query(models.Session).filter_by(center_id=child.center_id,child_id=child.id).filter(
            models.Session.scheduled_at<=now).order_by(models.Session.scheduled_at.desc(),models.Session.id).limit(10).all()
        result['sessions']=[{'source':f'S{i+1}',**{k:_bounded(getattr(s,k)) for k in
            ('scheduled_at','type','status','notes')}} for i,s in enumerate(sessions)]
    return result


def chat_child_context(db,user,child):
    base=ai_child_context(db,user,child,'diet')
    if user.role!='parent':
        base['medical_conditions']=_bounded((child.medical or {}).get('conditions',[]))
        base['recorded_medications']=_bounded((child.medical or {}).get('medications',[]))
    if user.role=='parent':
        # These are clinician intake fields, not published caregiver guidance.
        for key in ('functional_baseline','home_context','nutrition_profile'):base.pop(key,None)
    return _fit_context(_bounded(base))
