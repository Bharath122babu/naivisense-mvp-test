"""Import the owner's synthetic seed into an EMPTY, isolated demo database.

Source assessments/plans are preserved. Session/log history is deterministic
synthetic expansion of the supplied behaviour rates, never clinical evidence.
"""
from datetime import date,datetime,time,timedelta,timezone
from zoneinfo import ZoneInfo
import calendar,hashlib,json,math,random,secrets
from .. import models
from ..security import hash_password
from ..validation import ensure_phone,ensure_email,THERAPY_TYPES
from ..routers.assessments import compute,_snapshot
from ..routers.plans import _validate_home,_validate_diet
from .centre_codes import assign_code
from .center_time import aware
from .plan_schedule import occurrence_start, scheduled_on

ZONE=ZoneInfo('Asia/Kolkata')


def stable_id(ref):return hashlib.sha256(('naivisense-sdg-v1:'+ref).encode()).hexdigest()[:24]


def validate_seed(data):
    if not isinstance(data,dict) or not all(k in data for k in ('centre','centre_head','staff','families')):
        raise ValueError('Seed requires centre, centre_head, staff and families')
    people=[data['centre_head'],*data['staff'],*[f['parent'] for f in data['families']]]
    refs=[p['ref'] for p in people]
    children=[c for f in data['families'] for c in f['children']]
    refs.extend(c['ref'] for c in children)
    if len(refs)!=len(set(refs)):raise ValueError('Seed references must be unique')
    phones=[ensure_phone(p['phone']) for p in people]
    emails=[ensure_email(p.get('email')) for p in people if p.get('email')]
    if len(phones)!=len(set(phones)) or len(emails)!=len(set(emails)):raise ValueError('Duplicate account phone/email')
    staff={s['ref']:s for s in data['staff']}
    for member in staff.values():
        if member['role'] not in {'therapist','lead_therapist','dietician','clinical_psychologist'}:raise ValueError('Unsupported staff role')
    for child in children:
        if child['gender'] not in {'boy','girl','other'} or child['severity'] not in {'mild','moderate','severe'}:
            raise ValueError('Unsupported child gender/severity')
        if not 0<=child['age_years']<=25:raise ValueError('Invalid child age')
        for key,value in child['behaviour'].items():
            if not isinstance(value,(int,float)) or not math.isfinite(value) or not 0<=value<=1:raise ValueError('Behaviour rates must be 0..1')
        for assignment in child['assignments']:
            if assignment['therapist_ref'] not in staff or assignment['therapy_type'] not in THERAPY_TYPES:raise ValueError('Invalid assignment')
            for slot in assignment['weekly_slots']:
                if not 0<=slot['day']<=6:raise ValueError('Invalid weekday')
                time.fromisoformat(slot['time'])
        for assessment in child['assessments']:
            if assessment['assessor_ref'] not in staff or assessment['type'] not in {'initial','monthly','quarterly'}:raise ValueError('Invalid assessor/type')
            if not 0<=assessment['day']<=59:raise ValueError('Assessment offset must be 0..59')
            compute(assessment['domain_data'])
        for plan in child['home_plans']:
            if plan['therapist_ref'] not in staff:raise ValueError('Unknown home-plan author')
        if child.get('diet_plan') and child['diet_plan']['dietician_ref'] not in staff:raise ValueError('Unknown diet-plan author')
    return children


def _task_days(values):
    return [calendar.day_abbr[x].lower() if isinstance(x,int) and 0<=x<=6 else str(x).lower() for x in values]


def _session_scores(assessments,day,rng):
    anchors=[]
    for a in sorted(assessments,key=lambda a:a['day']):
        scores,overall,_=compute(a['domain_data'])
        def average(keys):
            known=[scores[k] for k in keys if scores.get(k) is not None]
            return sum(known)/len(known) if known else float(overall)
        anchors.append((a['day'],[average(['attention']),average(['social_communication','receptive_language','expressive_language']),
            average(['fine_motor','gross_motor']),average(['emotional_regulation','behavioral'])]))
    before=max((a for a in anchors if a[0]<=day),default=anchors[0],key=lambda a:a[0])
    after=min((a for a in anchors if a[0]>=day),default=anchors[-1],key=lambda a:a[0])
    ratio=(day-before[0])/max(1,after[0]-before[0])
    result={}
    for key,low,high in zip(('attention_score','communication_score','motor_score','behavior_score'),before[1],after[1]):
        value=(low+(high-low)*ratio)/10+rng.choice([-1,0,0,0,1])
        result[key]=max(0,min(10,round(value)))
    groups={'motor_score':['fine_motor','gross_motor'],'behavior_score':['emotional_regulation','behavioral']}
    proxy=[key for key,domains in groups.items() if not any(d in assessments[0]['domain_data'] for d in domains)]
    if proxy:result['synthetic_proxy_domains']=proxy
    return result


def import_sdg(db,data,*,as_of=None,password_factory=None):
    children=validate_seed(data)
    if db.query(models.User).first() is not None:raise ValueError('Importer requires an empty database; never deletes existing records')
    as_of=as_of or datetime.now(timezone.utc)
    today=as_of.astimezone(ZONE).date();base=today-timedelta(days=59)
    def at(day,hour=9,end=False):
        value=datetime.combine(base+timedelta(days=day),time(23,59,59) if end else time(hour),ZONE)
        return value.astimezone(timezone.utc)
    credentials=[];actors={};staff={s['ref']:s for s in data['staff']}
    password_factory=password_factory or (lambda:secrets.token_urlsafe(12))
    head_id=stable_id(data['centre_head']['ref'])
    def user(raw,role,center=True):
        password=password_factory()
        actor=models.User(id=stable_id(raw['ref']),role=role,name=raw['name'],phone=ensure_phone(raw['phone']),
            email=ensure_email(raw.get('email')),center_id=head_id if center else None,password_hash=hash_password(password),
            is_verified=True,must_change_password=False,created_at=at(0),updated_at=as_of)
        db.add(actor);db.flush();actors[raw['ref']]=actor
        credentials.append({'ref':raw['ref'],'role':role,'name':raw['name'],'phone':actor.phone,'password':password,'id':actor.id})
        return actor
    head=user(data['centre_head'],'center_head',False)
    owner=user({'ref':'synthetic_platform_owner','name':'Synthetic Demo Owner','phone':'+919999999901'},'platform_admin',False)
    centre=data['centre']
    profile=models.CenterProfile(user_id=head.id,center_name=centre['center_name'],city=centre['city'],address=centre['address'],
        latitude=centre['latitude'],longitude=centre['longitude'],contact_phone=ensure_phone(centre['contact_phone']),
        contact_email=ensure_email(centre['contact_email']),registration_number=centre['registration_number'],
        timezone='Asia/Kolkata',status='active',reviewed_by=owner.id,reviewed_at=as_of,
        status_reason='Synthetic seed centre for MVP testing')
    db.add(profile);assign_code(db,profile)
    for raw in data['staff']:
        actor=user(raw,raw['role'])
        slots=[{'day':(s['day']+1)%7,'from_time':s['from'],'to_time':s['to'],'mode':s['mode']} for s in raw['weekly_availability']]
        db.add(models.TherapistProfile(user_id=actor.id,center_id=head.id,gender=raw['gender'],qualification=raw['qualification'],
            years_experience=raw['years_experience'],session_modes=raw['session_modes'],session_duration=raw['session_duration'],
            available_slots=slots,therapy_methods=raw['therapy_types']))
        for slot in slots:db.add(models.SessionTiming(center_id=head.id,therapist_id=actor.id,**{k:slot[k] for k in ('day','from_time','to_time','mode')}))
    roster=[]
    for family in data['families']:
        parent=user(family['parent'],'parent')
        db.add(models.ParentProfile(user_id=parent.id,center_id=head.id))
        for source in family['children']:
            rng=random.Random(stable_id(source['ref']))
            dob=datetime.combine(date(today.year-source['age_years'],today.month,today.day),time(0),ZONE)
            child=models.Child(id=stable_id(source['ref']),name=source['name'],nickname=source['nickname'],dob=dob,
                gender=source['gender'],diagnosis=source['diagnosis'],severity=source['severity'],primary_concerns=source['primary_concerns'],
                therapy_targets=source['therapy_targets'],medical=source['medical'],home_context=source['home_context'],
                nutrition_profile=source['nutrition_profile'],parent_id=parent.id,center_id=head.id,parent_email=parent.email,
                consent_record={'synthetic_data':True},created_at=at(0),updated_at=as_of)
            db.add(child);db.flush()
            roster.append({'id':child.id,'name':child.name,'ref':source['ref'],'parent_id':parent.id,
                'therapist_ids':[actors[a['therapist_ref']].id for a in source['assignments']]})
            for assignment in source['assignments']:
                actor=actors[assignment['therapist_ref']];duration=staff[assignment['therapist_ref']]['session_duration']
                schedule=[]
                for slot in assignment['weekly_slots']:
                    start=datetime.combine(today,time.fromisoformat(slot['time']))
                    schedule.append({'days':[(slot['day']+1)%7],'from_time':slot['time'],
                        'to_time':(start+timedelta(minutes=duration)).strftime('%H:%M'),'enrollment_mode':assignment['mode']})
                db.add(models.ChildTherapist(child_id=child.id,therapist_id=actor.id,therapy_type=assignment['therapy_type'],schedule=schedule))
                for day in range(74):
                    local_day=base+timedelta(days=day)
                    for slot in assignment['weekly_slots']:
                        if local_day.weekday()!=slot['day']:continue
                        start=datetime.combine(local_day,time.fromisoformat(slot['time']),ZONE).astimezone(timezone.utc)
                        end=start+timedelta(minutes=duration);past=end<as_of
                        present=rng.random()<source['behaviour']['attendance_rate']
                        late=present and rng.random()<source['behaviour']['late_rate']
                        status=('completed' if present else 'cancelled') if past else 'scheduled'
                        style=source['session_note_style'];notes={}
                        if status=='completed':
                            notes={**_session_scores(source['assessments'],min(day,59),rng),'mood':rng.choice(style['mood_options']),
                                'activities':style['typical_activities'],'what_worked':rng.choice(style['what_worked']),
                                'what_didnt_work':rng.choice(style['what_didnt_work']),'homework':rng.choice(style['homework_ideas']),
                                'notes':'Synthetic session generated from the supplied SDG profile and assessment anchors. Unassessed session domains use a synthetic overall-score proxy, not a measured clinical outcome.',
                                'synthetic_generated':True,'submitted_at':end.isoformat()}
                        session=models.Session(center_id=head.id,child_id=child.id,therapist_id=actor.id,scheduled_at=start,end_at=end,
                            type=assignment['therapy_type'],mode=assignment['mode'],duration_min=duration,status=status,notes=notes,
                            offline_location=centre['address'] if assignment['mode']=='offline' else None,created_at=start,updated_at=end if past else as_of)
                        db.add(session);db.flush()
                        if past:db.add(models.Attendance(center_id=head.id,child_id=child.id,session_id=session.id,date=start,
                            status='late' if late else 'present' if present else 'absent',marked_by=parent.id,source='manual',
                            notes='Synthetic attendance generated from supplied attendance/late rates.',created_at=start,updated_at=end))
            previous=None
            for raw in sorted(source['assessments'],key=lambda a:a['day']):
                scores,overall,risk=compute(raw['domain_data'])
                assessment=models.Assessment(center_id=head.id,child_id=child.id,type=raw['type'],date=at(raw['day'],16),
                    assessed_by=actors[raw['assessor_ref']].id,is_complete=True,domain_data=raw['domain_data'],domain_scores=scores,
                    overall_score_pct=overall,developmental_quotient=overall,risk_level=risk,general_notes=raw['general_notes'],
                    previous=_snapshot(previous) if previous else None,created_at=at(raw['day'],16),updated_at=at(raw['day'],16))
                db.add(assessment);db.flush();previous=assessment
            for index,raw in enumerate(source['home_plans']):
                active=index==len(source['home_plans'])-1
                payload={**raw,'start_date':at(raw['start_day']).isoformat(),'end_date':at(max(raw['end_day'],73) if active else raw['end_day'],end=True).isoformat(),
                    'tasks':[{**t,'days_of_week':_task_days(t.get('days_of_week',[]))} for t in raw['tasks']]}
                values=_validate_home(payload,child.id)
                plan=models.HomePlan(id=stable_id(raw['ref']),center_id=head.id,child_id=child.id,therapist_id=actors[raw['therapist_ref']].id,
                    is_active=active,created_at=at(raw['start_day']),updated_at=at(raw['start_day']),**values)
                db.add(plan);db.flush()
                seen_occurrences=set()
                for day in range(raw['start_day'],min(raw['end_day']+1,60)):
                    if at(day,20)>as_of:continue
                    local_day=at(day,20).astimezone(ZONE).date()
                    for task in plan.tasks:
                        occurrence=(task['task_id'],occurrence_start(task,local_day))
                        if occurrence in seen_occurrences or not scheduled_on(task,local_day):continue
                        if rng.random()>source['behaviour']['home_task_completion']:continue
                        seen_occurrences.add(occurrence)
                        logged=at(day,20)
                        log=models.HomeTaskLog(center_id=head.id,home_plan_id=plan.id,child_id=child.id,task_id=task['task_id'],
                            log_date=logged.astimezone(ZONE).date(),logged_by=parent.id,status='completed',logged_at=logged,
                            notes='Synthetic caregiver completion generated from the supplied completion rate.',created_at=logged,updated_at=logged)
                        db.add(log);db.flush();_verification(db,log,'home',plan.therapist_id,as_of,rng)
            raw=source.get('diet_plan')
            if raw:
                payload={**raw,'dos':[{'title':v,'description':v} for v in raw['dos']],
                    'donts':[{'title':v,'description':v} for v in raw['donts']],
                    'start_date':at(raw['start_day']).isoformat(),'end_date':at(max(raw['end_day'],73),end=True).isoformat()}
                plan=models.DietPlan(center_id=head.id,child_id=child.id,therapist_id=actors[raw['dietician_ref']].id,
                    is_active=True,created_at=at(raw['start_day']),updated_at=at(raw['start_day']),**_validate_diet(payload))
                db.add(plan);db.flush()
                seen_occurrences=set()
                for day in range(raw['start_day'],min(raw['end_day']+1,60)):
                    if at(day,20)>as_of:continue
                    local_day=at(day,20).astimezone(ZONE).date()
                    for meal in plan.meals:
                        occurrence=(meal['meal_id'],occurrence_start(meal,local_day))
                        if occurrence in seen_occurrences or not scheduled_on(meal,local_day):continue
                        if rng.random()>source['behaviour']['meal_plan_adherence']:continue
                        seen_occurrences.add(occurrence)
                        logged=at(day,20)
                        log=models.MealLog(center_id=head.id,diet_plan_id=plan.id,child_id=child.id,meal_id=meal['meal_id'],
                            log_date=logged.astimezone(ZONE).date(),logged_by=parent.id,status='completed',logged_at=logged,
                            notes='Synthetic meal completion generated from the supplied adherence rate.',created_at=logged,updated_at=logged)
                        db.add(log);db.flush();_verification(db,log,'diet',plan.therapist_id,as_of,rng)
            for raw in source['goals']:
                actor=actors[raw['created_by_ref']]
                db.add(models.Goal(center_id=head.id,child_id=child.id,created_by=actor.id,title=raw['title'],description=raw['description'],
                    status=raw['status'],priority=raw['priority'],accepted_by=actor.id if raw['status'] in {'active','accepted','completed'} else None,
                    accepted_at=at(raw['created_day']) if raw['status'] in {'active','accepted','completed'} else None,
                    target_date=at(raw['target_day'],end=True),created_at=at(raw['created_day']),updated_at=at(raw['created_day'])))
            for raw in source['alerts']:
                db.add(models.Alert(center_id=head.id,child_id=child.id,raised_by=actors[raw['raised_by_ref']].id,
                    type=raw['type'],description=raw['description'],severity=raw['severity'],priority=raw['priority'],category=raw['category'],
                    source='synthetic_seed',status=raw['status'],resolution_note=raw.get('resolution_note'),
                    resolved_by=head.id if raw.get('resolved_day') is not None else None,
                    resolved_at=at(raw['resolved_day']) if raw.get('resolved_day') is not None else None,
                    created_at=at(raw['day']),updated_at=at(raw.get('resolved_day') or raw['day'])))
            for raw in source['concerns']:
                actor=actors.get(raw['created_by_ref'],parent)
                db.add(models.Concern(center_id=head.id,child_id=child.id,created_by=actor.id,created_by_role=actor.role,
                    category=raw['category'],description=raw['description'],status=raw['status'],resolution=raw.get('resolution'),
                    resolved_by=head.id if raw.get('resolved_day') is not None else None,
                    resolved_at=at(raw['resolved_day']) if raw.get('resolved_day') is not None else None,
                    created_at=at(raw['day']),updated_at=at(raw.get('resolved_day') or raw['day'])))
            for raw in source['payments']:
                db.add(models.Payment(center_id=head.id,parent_id=parent.id,child_id=child.id,type=raw['type'],
                    amount_paise=raw['amount_paise'],status=raw['status'],notes=raw['notes'],
                    paid_at=at(raw['paid_day']) if raw.get('paid_day') is not None else None,
                    created_at=at(raw['day']),updated_at=at(raw.get('paid_day') or raw['day'])))
    manifest={'synthetic':True,'seed_sha256':hashlib.sha256(json.dumps(data,sort_keys=True).encode()).hexdigest(),
        'base_date':base.isoformat(),'as_of':as_of.isoformat(),'weekday_mapping':'Seed Monday=0 → app Sunday=0',
        'inferred_dates':'Birthdays are approximated from supplied age_years.',
        'generated_history':'Sessions, attendance and completion/verification rows are synthetic expansions of seed rates.',
        'session_scores':'Seeded variation around interpolated supplied assessment scores; unassessed session domains use an explicit synthetic overall-score proxy. Supplied assessments retain their original missing domains.',
        'active_plan_extension':'Latest home and supplied diet plans remain active for 14 days after import for testing.'}
    db.add(models.SystemSetting(center_id=head.id,key='sdg_manifest',value=manifest,updated_by=head.id))
    db.flush()
    from .synthetic_workflows import fill_synthetic_workflows
    workflows=fill_synthetic_workflows(db,head.id,as_of=as_of)
    audit_sdg(db,expected_children=len(children))
    from .sdg_refinement import refine_sdg
    refinement=refine_sdg(db,head.id,as_of=as_of)
    counts={cls.__tablename__:db.query(cls).count() for cls in (models.User,models.Child,models.Assessment,models.Session,
        models.Attendance,models.HomePlan,models.DietPlan,models.HomeTaskLog,models.MealLog,models.Verification,models.Goal,models.Payment,
        models.SessionFeedback,models.SessionChangeRequest,models.Review,models.DietRequest,models.Notification)}
    return {'manifest':manifest,'counts':counts,'workflows':workflows,'refinement':refinement,'centre_code':profile.centre_code,'credentials':credentials,'children':roster}


def _verification(db,log,kind,reviewer,as_of,rng):
    old=(as_of-log.logged_at).days>2
    status=('approved' if rng.random()<0.93 else 'rejected') if old else 'pending'
    db.add(models.Verification(center_id=log.center_id,child_id=log.child_id,log_id=log.id,log_type=kind,status=status,
        verified_by=reviewer if old else None,verified_at=log.logged_at+timedelta(days=1) if old else None,
        remarks='Synthetic review state for testing only.',created_at=log.logged_at,updated_at=log.logged_at+timedelta(days=1) if old else log.logged_at))


def audit_sdg(db,*,expected_children):
    if db.query(models.Child).count()!=expected_children:raise ValueError('Imported child count differs from seed')
    sessions=db.query(models.Session).order_by(models.Session.scheduled_at).all()
    staff_end={};child_end={}
    for session in sessions:
        start=aware(session.scheduled_at);end=aware(session.end_at)
        # All slots, including cancelled history, must be internally coherent.
        for cache,key in ((staff_end,session.therapist_id),(child_end,session.child_id)):
            if key in cache and start<cache[key]:raise ValueError('Seed contains overlapping appointments')
            cache[key]=end
        if end<=start:raise ValueError('Invalid session duration')
        if session.status=='completed' and not session.notes:raise ValueError('Completed synthetic session has no scores')
    for child in db.query(models.Child):
        if db.query(models.Assessment).filter_by(child_id=child.id).count()!=3:raise ValueError('Expected three supplied assessments per child')
        if db.query(models.Session).filter_by(child_id=child.id,status='completed').count()<2:raise ValueError('Not enough completed records for child trend graphs')
        if db.query(models.HomePlan).filter_by(child_id=child.id,is_active=True).count()!=1:raise ValueError('Exactly one home plan must be active')
