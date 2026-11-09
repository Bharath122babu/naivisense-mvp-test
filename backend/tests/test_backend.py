from __future__ import annotations
from datetime import datetime, timedelta, timezone
import itertools
import pytest

from app.db import SessionLocal
from app import models
from app.security import hash_password, issue_access
from app.services.rag import ingest, retrieve
from app.services.gemini import GeminiClient

_counter=itertools.count(100)

def auth(token): return {'Authorization':f'Bearer {token}'}

def admin_headers(client):
    phone='+919870000009'
    with SessionLocal() as db:
        if not db.query(models.User).filter_by(phone=phone).first():
            db.add(models.User(name='Test operator',phone=phone,password_hash=hash_password('operatorpass123'),role='platform_admin',is_verified=True));db.commit()
    r=client.post('/api/v1/auth/login',json={'phone':phone,'password':'operatorpass123'})
    assert r.status_code==200,r.text
    return auth(r.json()['accessToken'])


def provision_center(client,payload):
    return client.post('/api/v1/users/center-heads',headers=admin_headers(client),json=payload)


def register_center(client, label='Center'):
    n=next(_counter)
    phone=f'+91987000{n:04d}'
    r=provision_center(client,{'name':label,'phone':phone,'password':'strongpass123','role':'center_head','center_name':f'{label} Clinic'})
    assert r.status_code==201, r.text
    # Existing workflow fixtures represent already reviewed clinics.
    with SessionLocal() as db:
        profile=db.get(models.CenterProfile,r.json()['user']['_id']);profile.status='active'
        db.get(models.User,profile.user_id).must_change_password=False
        from app.services.centre_codes import assign_code
        assign_code(db,profile);db.commit()
    login=client.post('/api/v1/auth/login',json={'phone':phone,'password':'strongpass123'}).json()
    return {'token':login['accessToken'],'refresh':login['refreshToken'],'id':r.json()['user']['_id'],'phone':phone}

def bootstrap(client,label='A'):
    center=register_center(client,f'Center {label}')
    H=auth(center['token']); n=next(_counter)
    therapist=client.post('/api/v1/users/therapists',headers=H,json={'name':f'Therapist {label}','phone':f'+91987100{n:04d}','password':'strongpass123','qualification':'MOT','available_slots':[]})
    assert therapist.status_code==201, therapist.text
    n=next(_counter)
    parent=client.post('/api/v1/users/parents',headers=H,json={'name':f'Parent {label}','phone':f'+91987200{n:04d}','password':'strongpass123','email':f'p{n}@example.com'})
    assert parent.status_code==201, parent.text
    tid=therapist.json()['_id']; pid=parent.json()['_id']; n=next(_counter)
    # These synthetic fixtures predate invite onboarding; gate behavior has dedicated tests.
    with SessionLocal() as db:
        for uid in (tid,pid):db.get(models.User,uid).must_change_password=False
        db.commit()
    child=client.post('/api/v1/children',headers=H,json={
        'name':f'Child {label}','dob':'2020-01-01T00:00:00Z','gender':'boy','diagnosis':['asd'],'severity':'mild','therapy_targets':['speech'],'parent_id':pid,
        'therapists':[{'therapist_id':tid,'therapy_type':'speech','schedule':[{'enrollment_mode':'offline','days':[1,3],'from_time':'10:00','to_time':'11:00'}]}]
    })
    assert child.status_code==201, child.text
    tr=client.post('/api/v1/auth/login',json={'phone':therapist.json()['phone'],'password':'strongpass123'}); assert tr.status_code==200
    pr=client.post('/api/v1/auth/login',json={'phone':parent.json()['phone'],'password':'strongpass123'}); assert pr.status_code==200
    return {'center':center,'H':H,'therapist':therapist.json(),'T':auth(tr.json()['accessToken']),'parent':parent.json(),'P':auth(pr.json()['accessToken']),'child':child.json()}

def home_payload(child_id,title='Home A'):
    return {'child_id':child_id,'title':title,'description':'desc','start_date':(datetime.now(timezone.utc)-timedelta(days=30)).isoformat(),'end_date':(datetime.now(timezone.utc)+timedelta(days=30)).isoformat(),'general_guidelines':[{'category':'general','title':'Routine','description':'Keep consistent'}],'dos':['Do'], 'donts':['Avoid'],'caregiver_instructions':{'notes':['observe']},'safety':['Stop if distressed'],'tasks':[{'task_id':'t1','title':'Practice','time_of_day':'morning','duration_min':10,'frequency':'daily','days_of_week':['mon'],'goals':['g'],'benefits':['b'],'materials':[],'instructions':['i'],'target_count':1}]}

def diet_payload(child_id,title='Diet A'):
    return {'child_id':child_id,'title':title,'description':'desc','start_date':(datetime.now(timezone.utc)-timedelta(days=30)).isoformat(),'end_date':(datetime.now(timezone.utc)+timedelta(days=30)).isoformat(),'general_guidelines':[{'category':'general','title':'Hydration','description':'Water'}],'dos':[{'category':'general','title':'Do','description':'x'}],'donts':[{'category':'general','title':'Avoid','description':'x'}],'caregiver_instructions':{},'safety':[{'category':'general','title':'Safety','description':'x'}],'meals':[{'meal_id':'m1','name':'Breakfast','meal_time':'breakfast','scheduled_time':'08:00','calories_approx':300,'foods':[{'name':'Oats'}],'frequency':'daily','days_of_week':['mon']} ]}


def test_health_and_security_headers(client):
    r=client.get('/health'); assert r.status_code==200
    assert r.headers['x-content-type-options']=='nosniff'
    assert r.headers['x-frame-options']=='DENY'
    assert r.headers.get('x-request-id')


def test_public_registration_cannot_escalate_role(client):
    r=client.post('/api/v1/auth/register',json={'name':'Bad','phone':'+919999991111','password':'strongpass123','role':'therapist'})
    assert r.status_code==404


def test_error_envelope_is_flutter_compatible(client):
    r=client.post('/api/v1/auth/login',json={'phone':'bad','password':'bad'})
    assert r.status_code==401
    assert set(r.json()['error'])=={'code','message','details','retryable'}


def test_refresh_rotation_rejects_reuse(client):
    c=register_center(client,'Refresh')
    first=client.post('/api/v1/auth/refresh',json={'refreshToken':c['refresh']}); assert first.status_code==200
    second=client.post('/api/v1/auth/refresh',json={'refreshToken':c['refresh']}); assert second.status_code==401


def test_cross_tenant_child_access_is_blocked(client):
    a=bootstrap(client,'TenantA'); b=bootstrap(client,'TenantB')
    r=client.get(f"/api/v1/children/{b['child']['_id']}",headers=a['T'])
    assert r.status_code in {403,404}


def test_assessment_score_is_server_authoritative(client):
    x=bootstrap(client,'Assess')
    r=client.post('/api/v1/assessments',headers=x['T'],json={'child_id':x['child']['_id'],'assessment':{'type':'initial','overall_score_pct':1,'domain_scores':{'attention':1},'domain_data':{'attention':{'a':{'score':3},'b':{'score':3}}}}})
    assert r.status_code==201, r.text
    assert r.json()['overall_score_pct']==100 and r.json()['attention']==100


def test_assessment_rejects_out_of_range_scores(client):
    x=bootstrap(client,'AssessBad')
    r=client.post('/api/v1/assessments',headers=x['T'],json={'child_id':x['child']['_id'],'assessment':{'domain_data':{'attention':{'a':{'score':99}}}}})
    assert r.status_code==422


def test_session_overlap_is_rejected(client):
    x=bootstrap(client,'Session')
    body={'child_id':x['child']['_id'],'scheduled_at':'2030-03-01T10:00:00Z','duration_min':60,'type':'speech','mode':'offline'}
    a=client.post('/api/v1/sessions',headers=x['T'],json=body); assert a.status_code==201, a.text
    body['scheduled_at']='2030-03-01T10:30:00Z'
    b=client.post('/api/v1/sessions',headers=x['T'],json=body); assert b.status_code==409 and b.json()['error']['code']=='SESSION_CONFLICT'


def test_session_timing_rejects_inverted_window(client):
    x=bootstrap(client,'Timing')
    r=client.post('/api/v1/session-timings',headers=x['T'],json={'day':1,'from_time':'12:00','to_time':'10:00','mode':'offline','capacity':1})
    assert r.status_code==422


def test_home_plan_replacement_leaves_one_active(client):
    x=bootstrap(client,'Home')
    cid=x['child']['_id']
    a=client.post('/api/v1/home-plans',headers=x['T'],json=home_payload(cid,'One')); assert a.status_code==200, a.text
    b=client.post('/api/v1/home-plans',headers=x['T'],json=home_payload(cid,'Two')); assert b.status_code==200, b.text
    active=client.get('/api/v1/home-plans/active',headers=x['T'],params={'childId':cid}); assert active.json()['title']=='Two'
    db=SessionLocal()
    try: assert db.query(models.HomePlan).filter_by(child_id=cid,is_active=True).count()==1
    finally: db.close()


def test_diet_plan_replacement_leaves_one_active(client):
    x=bootstrap(client,'Diet')
    cid=x['child']['_id']
    assert client.post('/api/v1/diet-plans',headers=x['T'],json=diet_payload(cid,'One')).status_code==200
    assert client.post('/api/v1/diet-plans',headers=x['T'],json=diet_payload(cid,'Two')).status_code==200
    db=SessionLocal()
    try: assert db.query(models.DietPlan).filter_by(child_id=cid,is_active=True).count()==1
    finally: db.close()


def test_approved_diet_draft_edit_updates_linked_plan(client):
    x=bootstrap(client,'DietEdit'); cid=x['child']['_id']
    db=SessionLocal()
    try:
        d=models.AiDraft(center_id=x['center']['id'],child_id=cid,generated_by=x['therapist']['_id'],type='diet_plan',status='approved',structured_content=diet_payload(cid,'Old'))
        db.add(d); db.flush()
        p=models.DietPlan(center_id=x['center']['id'],child_id=cid,therapist_id=x['therapist']['_id'],draft_id=d.id,is_active=True,**{k:v for k,v in {
            'title':'Old','description':'desc','start_date':datetime(2030,1,1,tzinfo=timezone.utc),'end_date':datetime(2030,2,1,tzinfo=timezone.utc),'general_guidelines':[],'meals':diet_payload(cid)['meals'],'dos':[],'donts':[],'caregiver_instructions':{},'safety':[],'notes':'desc'}.items()})
        db.add(p);db.commit();did=d.id;pid=p.id
    finally: db.close()
    payload=diet_payload(cid,'Edited'); payload.pop('child_id',None)
    r=client.patch(f'/api/v1/diet-plans/drafts/{did}/update',headers=x['T'],json={'childId':cid,**payload}); assert r.status_code==200, r.text
    db=SessionLocal()
    try: assert db.get(models.DietPlan,pid).title=='Edited'
    finally: db.close()


def test_google_calendar_is_center_owned_and_not_faked(client):
    x=bootstrap(client,'Google')
    r=client.post('/api/v1/sessions',headers=x['T'],json={'child_id':x['child']['_id'],'scheduled_at':'2030-04-01T10:00:00Z','duration_min':45,'type':'speech','mode':'online'})
    assert r.status_code==201,r.text
    assert r.json()['calendar_sync_status']=='not_connected' and r.json()['meeting_link'] is None


def test_rag_parent_access_is_denied(client):
    x=bootstrap(client,'RagRole')
    assert client.get('/api/v1/rag',headers=x['P']).status_code==403


def test_rag_retrieval_is_center_scoped_with_portable_embedder(client):
    x=bootstrap(client,'RagA'); y=bootstrap(client,'RagB')
    class E:
        def __init__(self): self.inputs=[]
        def embed(self,text):
            self.inputs.append(text)
            base=[0.0]*768;base[0]=1.0 if 'speech' in text.lower() else 0.0;base[1]=1.0 if 'diet' in text.lower() else 0.0;return base
    db=SessionLocal(); e=E()
    try:
        ingest(db,center_id=x['center']['id'],uploaded_by=x['center']['id'],title='Speech',content='speech therapy articulation practice '*20,embedder=e)
        ingest(db,center_id=y['center']['id'],uploaded_by=y['center']['id'],title='Private diet',content='diet nutrition feeding '*20,embedder=e)
        hits=retrieve(db,center_id=x['center']['id'],query='speech help',top_k=10,embedder=e)
        assert hits and all('diet nutrition' not in h['content'] for h in hits)
        assert any(v.startswith('title: Speech | text:') for v in e.inputs)
        assert e.inputs[-1] == 'task: search result | query: speech help'
    finally: db.close()


def test_ai_without_key_fails_cleanly(client):
    x=bootstrap(client,'AI')
    r=client.post(f"/api/v1/home-plans/{x['child']['_id']}/ai-draft",headers=x['T'])
    assert r.status_code==503 and r.json()['error']['code']=='AI_NOT_CONFIGURED'


def test_video_rejects_spoofed_mime(client):
    x=bootstrap(client,'VideoSpoof')
    files={'video':('fake.mp4',b'not really an mp4','video/mp4')}
    r=client.post('/api/v1/videos',headers=x['T'],files=files,data={'title':'Spoof','child_id':x['child']['_id']})
    assert r.status_code==415 and r.json()['error']['code']=='INVALID_FILE_SIGNATURE'


def test_video_media_requires_same_tenant(client):
    x=bootstrap(client,'VideoA'); y=bootstrap(client,'VideoB')
    mp4=b'\x00\x00\x00\x18ftypmp42'+b'0'*64
    r=client.post('/api/v1/videos',headers=x['T'],files={'video':('x.mp4',mp4,'video/mp4')},data={'title':'Clinical clip','child_id':x['child']['_id'],'visibility':'internal'})
    assert r.status_code==200, r.text
    url=r.json()['url']
    assert client.get(url,headers=x['T']).status_code==200
    assert client.get(url,headers=y['T']).status_code==404


def test_payment_child_parent_linkage_is_validated(client):
    x=bootstrap(client,'PayA'); y=bootstrap(client,'PayB')
    r=client.post('/api/v1/payments',headers=x['H'],json={'parent_id':x['parent']['_id'],'child_id':y['child']['_id'],'amount_paise':1000,'type':'session'})
    assert r.status_code in {403,422}


def test_chat_center_head_cannot_attach_foreign_parent(client):
    x=bootstrap(client,'ChatA'); y=bootstrap(client,'ChatB')
    r=client.post('/api/v1/chatbot/thread',headers=x['H'],json={'parent_id':y['parent']['_id']})
    assert r.status_code==403


def test_offline_parent_checkin_requires_location(client):
    x=bootstrap(client,'Attendance')
    now=datetime.now(timezone.utc)
    db=SessionLocal()
    try:
        s=models.Session(center_id=x['center']['id'],child_id=x['child']['_id'],therapist_id=x['therapist']['_id'],scheduled_at=now-timedelta(minutes=5),end_at=now+timedelta(minutes=40),type='speech',mode='offline',duration_min=45,status='scheduled')
        db.add(s);db.commit();sid=s.id
    finally:db.close()
    r=client.post('/api/v1/attendance/parent-checkin',headers=x['P'],json={'session_id':sid})
    assert r.status_code==422 and r.json()['error']['code']=='LOCATION_REQUIRED'


def test_offline_parent_checkin_enforces_geofence(client):
    x=bootstrap(client,'Geo')
    configured=client.patch('/api/v1/centre',headers=x['H'],json={'latitude':22.7196,'longitude':75.8577})
    assert configured.status_code==200
    now=datetime.now(timezone.utc)
    db=SessionLocal()
    try:
        s=models.Session(center_id=x['center']['id'],child_id=x['child']['_id'],therapist_id=x['therapist']['_id'],scheduled_at=now-timedelta(minutes=5),end_at=now+timedelta(minutes=40),type='speech',mode='offline',duration_min=45,status='scheduled');db.add(s);db.commit();sid=s.id
    finally:db.close()
    far=client.post('/api/v1/attendance/parent-checkin',headers=x['P'],json={'session_id':sid,'location':{'lat':0,'lng':0}})
    assert far.status_code==403 and far.json()['error']['code']=='OUTSIDE_GEOFENCE'


def test_child_update_rejects_wrong_json_shape(client):
    x=bootstrap(client,'ChildShape')
    r=client.patch(f"/api/v1/children/{x['child']['_id']}",headers=x['H'],json={'medical':['not','object']})
    assert r.status_code==422


def test_center_coordinates_validate_instead_of_500(client):
    n=next(_counter)
    r=client.post('/api/v1/users/center-heads',headers=admin_headers(client),json={'name':'Coord Center','phone':f'+91987300{n:04d}','password':'strongpass123','center_name':'Coord','latitude':'abc'})
    assert r.status_code==422


def test_ready_checks_database(client):
    r=client.get('/ready'); assert r.status_code==200 and r.json()['database']=='ok'


def test_parent_video_list_is_limited_to_own_children(client):
    x=bootstrap(client,'VideoPrivacy')
    n=next(_counter)
    p2=client.post('/api/v1/users/parents',headers=x['H'],json={'name':'Other Parent','phone':f'+91987400{n:04d}','password':'strongpass123'})
    assert p2.status_code==201, p2.text
    c2=client.post('/api/v1/children',headers=x['H'],json={
        'name':'Other Child','dob':'2020-02-01T00:00:00Z','gender':'girl','diagnosis':['asd'],'severity':'mild','therapy_targets':['speech'],'parent_id':p2.json()['_id'],
        'therapists':[{'therapist_id':x['therapist']['_id'],'therapy_type':'speech','schedule':[{'enrollment_mode':'offline','days':[2],'from_time':'10:00','to_time':'11:00'}]}]
    })
    assert c2.status_code==201, c2.text
    db=SessionLocal()
    try:
        own=models.Video(center_id=x['center']['id'],child_id=x['child']['_id'],uploaded_by=x['therapist']['_id'],uploaded_by_role='therapist',title='Own family',url='/x',storage_key='/tmp/x',visibility='parent_visible')
        other=models.Video(center_id=x['center']['id'],child_id=c2.json()['_id'],uploaded_by=x['therapist']['_id'],uploaded_by_role='therapist',title='Other family',url='/y',storage_key='/tmp/y',visibility='parent_visible')
        db.add_all([own,other]);db.commit();other_id=other.id;own_id=own.id
    finally: db.close()
    r=client.get('/api/v1/videos',headers=x['P'])
    assert r.status_code==200, r.text
    ids={v['_id'] for v in r.json()}
    assert own_id in ids and other_id not in ids


def test_payment_session_must_belong_to_billed_parent(client):
    x=bootstrap(client,'PaySession')
    n=next(_counter)
    p2=client.post('/api/v1/users/parents',headers=x['H'],json={'name':'Other Parent','phone':f'+91987500{n:04d}','password':'strongpass123'})
    assert p2.status_code==201, p2.text
    c2=client.post('/api/v1/children',headers=x['H'],json={
        'name':'Other Child','dob':'2020-02-01T00:00:00Z','gender':'girl','diagnosis':['asd'],'severity':'mild','therapy_targets':['speech'],'parent_id':p2.json()['_id'],
        'therapists':[{'therapist_id':x['therapist']['_id'],'therapy_type':'speech','schedule':[{'enrollment_mode':'offline','days':[2],'from_time':'12:00','to_time':'13:00'}]}]
    })
    assert c2.status_code==201, c2.text
    s=client.post('/api/v1/sessions',headers=x['T'],json={'child_id':c2.json()['_id'],'scheduled_at':'2032-01-01T12:00:00Z','duration_min':45,'type':'speech','mode':'offline'})
    assert s.status_code==201, s.text
    r=client.post('/api/v1/payments',headers=x['H'],json={'parent_id':x['parent']['_id'],'session_id':s.json()['_id'],'amount_paise':2000,'type':'session'})
    assert r.status_code==422 and r.json()['error']['code']=='VALIDATION_ERROR'


def test_review_update_rejects_cross_child_video_linkage(client):
    x=bootstrap(client,'ReviewValidation')
    n=next(_counter)
    p2=client.post('/api/v1/users/parents',headers=x['H'],json={'name':'Review Parent 2','phone':f'+91987600{n:04d}','password':'strongpass123'})
    c2=client.post('/api/v1/children',headers=x['H'],json={
        'name':'Review Child 2','dob':'2020-02-01T00:00:00Z','gender':'girl','diagnosis':['asd'],'severity':'mild','therapy_targets':['speech'],'parent_id':p2.json()['_id'],
        'therapists':[{'therapist_id':x['therapist']['_id'],'therapy_type':'speech','schedule':[{'enrollment_mode':'offline','days':[2],'from_time':'14:00','to_time':'15:00'}]}]
    })
    assert p2.status_code==201 and c2.status_code==201
    review=client.post('/api/v1/reviews',headers=x['T'],json={'child_id':x['child']['_id'],'period_start':'2030-01-01T00:00:00Z','period_end':'2030-01-31T00:00:00Z','text_observations':'Stable progress'})
    assert review.status_code==200, review.text
    db=SessionLocal()
    try:
        v=models.Video(center_id=x['center']['id'],child_id=c2.json()['_id'],uploaded_by=x['therapist']['_id'],uploaded_by_role='therapist',title='Other child',url='/z',storage_key='/tmp/z',visibility='internal');db.add(v);db.commit();vid=v.id
    finally: db.close()
    r=client.patch(f"/api/v1/reviews/{review.json()['_id']}",headers=x['T'],json={'video_ids':[vid],'expected_version':review.json()['version']})
    assert r.status_code==422


def test_gemini_temperature_is_forwarded_and_validated(monkeypatch):
    captured={}
    class Response:
        status_code=200
        def __enter__(self):return self
        def __exit__(self,*args):return False
        def iter_bytes(self):
            import json
            yield json.dumps(self.json()).encode()
        def json(self):
            return {"candidates":[{"finishReason":"STOP","content":{"parts":[{"text":"ok"}]}}]}
    class Client:
        def __init__(self, *args, **kwargs): pass
        def __enter__(self): return self
        def __exit__(self, *args): return False
        def stream(self, method, url, **kwargs):
            captured.update(kwargs.get("json") or {})
            return Response()
    monkeypatch.setattr("app.services.gemini.httpx.Client", Client)
    c=GeminiClient(api_key="test-key", model="gemini-test")
    assert c.generate_text("system","prompt",temperature=0.25)=="ok"
    assert captured["generationConfig"]["temperature"]==0.25
    with pytest.raises(Exception) as exc:
        c.generate_text("system","prompt",temperature=3.0)
    assert getattr(exc.value,"code",None)=="VALIDATION_ERROR"


def test_child_future_dob_is_rejected(client):
    x=bootstrap(client,'FutureDob')
    r=client.post('/api/v1/children',headers=x['H'],json={
        'name':'Future Child','dob':'2999-01-01T00:00:00Z','gender':'boy','diagnosis':['asd'],'severity':'mild','therapy_targets':['speech'],'parent_id':x['parent']['_id'],
        'therapists':[{'therapist_id':x['therapist']['_id'],'therapy_type':'speech','schedule':[{'enrollment_mode':'offline','days':[1],'from_time':'10:00','to_time':'11:00'}]}]
    })
    assert r.status_code==422 and r.json()['error']['code']=='VALIDATION_ERROR'


def test_center_head_progress_log_routes_track_verification_state(client):
    x=bootstrap(client,'ProgressLogs'); cid=x['child']['_id']

    home=client.post('/api/v1/home-plans',headers=x['T'],json=home_payload(cid,'Progress Home'))
    assert home.status_code==200, home.text
    home_id=home.json()['_id']
    logged=client.post(f'/api/v1/home-plans/{home_id}/tasks/t1/log',headers=x['P'],data={'note':'Done today'})
    assert logged.status_code==200, logged.text

    diet=client.post('/api/v1/diet-plans',headers=x['T'],json=diet_payload(cid,'Progress Diet'))
    assert diet.status_code==200, diet.text
    diet_id=diet.json()['_id']
    meal=client.post(f'/api/v1/diet-plans/{diet_id}/meals/m1/log',headers=x['P'],json={'notes':'Ate breakfast'})
    assert meal.status_code==200, meal.text

    home_logs=client.get(f'/api/v1/home-plans/{home_id}/task-logs',headers=x['H'])
    meal_logs=client.get(f'/api/v1/diet-plans/{diet_id}/meal-logs',headers=x['H'])
    assert home_logs.status_code==200 and home_logs.json()[0]['status']=='pending'
    assert meal_logs.status_code==200 and meal_logs.json()[0]['status']=='pending'
    assert home_logs.json()[0]['task_id']=='t1' and home_logs.json()[0]['logged_at']
    assert meal_logs.json()[0]['meal_id']=='m1' and meal_logs.json()[0]['logged_at']

    db=SessionLocal()
    try:
        home_log=db.query(models.HomeTaskLog).filter_by(home_plan_id=home_id).one()
        meal_log=db.query(models.MealLog).filter_by(diet_plan_id=diet_id).one()
        home_log_id=home_log.id; meal_log_id=meal_log.id
    finally:
        db.close()

    assert client.post(f'/api/v1/verification/{home_log_id}',headers=x['H'],json={'status':'approved'}).status_code==200
    assert client.post(f'/api/v1/verification/{meal_log_id}',headers=x['H'],json={'status':'rejected'}).status_code==200

    home_logs=client.get(f'/api/v1/home-plans/{home_id}/task-logs',headers=x['H']).json()
    meal_logs=client.get(f'/api/v1/diet-plans/{diet_id}/meal-logs',headers=x['H']).json()
    assert home_logs[0]['status']=='approved'
    assert meal_logs[0]['status']=='rejected'


def test_progress_log_routes_enforce_tenant_boundaries(client):
    x=bootstrap(client,'ProgressTenantA'); y=bootstrap(client,'ProgressTenantB')
    foreign=client.post('/api/v1/home-plans',headers=y['T'],json=home_payload(y['child']['_id'],'Foreign Home'))
    assert foreign.status_code==200, foreign.text
    r=client.get(f"/api/v1/home-plans/{foreign.json()['_id']}/task-logs",headers=x['H'])
    assert r.status_code==403


def test_all_frontend_specialist_roles_can_be_enrolled_and_login(client):
    center=register_center(client,'SpecialistRoles')
    for index, role in enumerate(('lead_therapist','dietician','clinical_psychologist')):
        phone=f'+91988990{next(_counter):04d}'
        created=client.post('/api/v1/users/staff',headers=auth(center['token']),json={
            'name':f'{role} user',
            'phone':phone,
            'password':'strongpass123',
            'role':role,
            'qualification':'Qualified',
            'available_slots':[],
        })
        assert created.status_code==201, created.text
        assert created.json()['role']==role
        logged_in=client.post('/api/v1/auth/login',json={'phone':phone,'password':'strongpass123'})
        assert logged_in.status_code==200, logged_in.text
        assert logged_in.json()['user']['role']==role
        assert client.get('/api/v1/auth/me',headers=auth(logged_in.json()['accessToken'])).status_code==200
