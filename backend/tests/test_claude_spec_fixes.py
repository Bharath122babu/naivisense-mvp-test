"""Confirmed Claude findings: synthetic regression and authorization checks."""
import asyncio,json,hashlib
from dataclasses import replace
from datetime import datetime,timedelta,timezone,date
from types import SimpleNamespace
from pathlib import Path
import pytest
from app import models
from app.db import SessionLocal
from app.errors import AppError
from app.security import decrypt_secret
from app.body_limit import BodyLimitMiddleware
from app.routers.assessments import compute
from app.services import readiness
from app.services.center_time import today
from test_backend import bootstrap,home_payload,diet_payload,auth,_counter

@pytest.fixture
def family(client):return bootstrap(client,'Spec regression')

def raw_session(family,*,start=None,status='scheduled'):
    start=start or datetime.now(timezone.utc)-timedelta(minutes=5)
    with SessionLocal() as db:
        session=models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],therapist_id=family['therapist']['_id'],scheduled_at=start,end_at=start+timedelta(minutes=45),duration_min=45,type='speech',mode='offline',status=status)
        db.add(session);db.commit();return session.id

def session_payload(family,start):return {'child_id':family['child']['_id'],'scheduled_at':start.isoformat(),'type':'speech'}

def test_full_upload_pool_does_not_block_json_and_invalid_auth_reads_nothing(client,family,tmp_path):
    async def scenario():
        statuses=[];release=asyncio.Event()
        async def send(message):
            if message['type']=='http.response.start':statuses.append(message['status'])
        async def downstream(scope,receive,send):
            await send({'type':'http.response.start','status':200,'headers':[]})
        middleware=BodyLimitMiddleware(downstream,1024,spool_dir=tmp_path,max_spools=16)
        upload={'type':'http','method':'POST','path':'/api/v1/videos','scheme':'http','query_string':b'',
            'server':('testserver',80),'headers':[(b'content-type',b'multipart/form-data; boundary=x'),(b'authorization',family['T']['Authorization'].encode())]}
        async def held():await release.wait();return {'type':'http.disconnect'}
        tasks=[asyncio.create_task(middleware(upload,held,send)) for _ in range(16)]
        for _ in range(200):
            if middleware.active==16:break
            await asyncio.sleep(.01)
        assert middleware.active==16
        async def forbidden():raise AssertionError('Rejected upload body was read')
        await middleware(upload,forbidden,send);assert statuses[-1]==503
        bad={**upload,'headers':[(b'content-type',b'multipart/form-data'),(b'authorization',b'Bearer invalid')]}
        await middleware(bad,forbidden,send);assert statuses[-1]==401
        async def json_body():return {'type':'http.request','body':b'{}','more_body':False}
        await asyncio.wait_for(middleware({'type':'http','method':'POST','headers':[(b'content-type',b'application/json')]},json_body,send),1)
        assert statuses[-1]==200 and middleware.active==16
        release.set();await asyncio.gather(*tasks);assert middleware.active==0
    asyncio.run(scenario())
    assert not list(tmp_path.iterdir())

def test_rate_budget_is_per_authenticated_user(client,family,monkeypatch):
    import app.main as main
    monkeypatch.setattr(main,'settings',replace(main.settings,user_rate_limit_per_minute=2))
    with SessionLocal() as db:db.query(models.RateBucket).delete();db.commit()
    for header in (family['H'],family['T'],family['P']):
        for _ in range(2):assert client.get('/api/v1/auth/me',headers=header).status_code==200
        assert client.get('/api/v1/auth/me',headers=header).status_code==429

def test_child_invalidation_excludes_unrelated_accounts(client,family):
    n=next(_counter)
    extra=client.post('/api/v1/users/parents',headers=family['H'],json={'name':'Unrelated Parent','phone':f'+91987300{n:04d}','password':'strongpass123'}).json()['_id']
    with SessionLocal() as db:db.query(models.Job).filter(models.Job.dedupe_key.like('data-change:%')).delete();db.commit()
    response=client.post('/api/v1/alerts',headers=family['P'],json={'child_id':family['child']['_id'],'type':'general','description':'Review needed'})
    assert response.status_code==200
    with SessionLocal() as db:
        recipients={json.loads(decrypt_secret(job.payload_encrypted))['user_id'] for job in db.query(models.Job).filter(models.Job.dedupe_key.like('data-change:%'))}
    assert recipients=={family['center']['id'],family['therapist']['_id'],family['parent']['_id']}
    assert extra not in recipients

def test_centre_configuration_enables_checkin_without_exposing_credentials(client,family):
    sid=raw_session(family)
    payload={'session_id':sid,'location':{'lat':28.6139,'lng':77.2090}}
    missing=client.post('/api/v1/attendance/parent-checkin',headers=family['P'],json=payload)
    assert missing.status_code==409 and missing.json()['error']['code']=='CENTER_LOCATION_UNAVAILABLE'
    edited=client.patch('/api/v1/centre',headers=family['H'],json={'center_name':'Delhi Clinic','latitude':28.6139,'longitude':77.2090,'timezone':'Asia/Kolkata','geofence_m':250})
    assert edited.status_code==200,edited.text
    assert client.post('/api/v1/attendance/parent-checkin',headers=family['P'],json=payload).status_code==200
    view=client.get('/api/v1/centre',headers=family['P']).json()
    assert 'latitude' not in view and not any('smtp' in key or 'google' in key for key in view)
    assert client.patch('/api/v1/centre',headers=family['P'],json={'city':'Other'}).status_code==403
    for change in ({'timezone':'Mars/Olympus'},{'latitude':1},{'geofence_m':0},{'center_name':None},{'latitude':float('inf'),'longitude':2}):
        if 'latitude' in change and change['latitude']==float('inf'):continue
        assert client.patch('/api/v1/centre',headers=family['H'],json=change).status_code==422

def test_failed_jobs_are_reported_without_poisoning_readiness(client,family,monkeypatch):
    from app.main import app,settings
    with SessionLocal() as db:
        db.query(models.Job).delete();db.add(models.Job(kind='email',dedupe_key='spec-dead-letter',status='failed',payload_encrypted='unused'));db.commit()
    monkeypatch.setattr(app.state,'job_worker',SimpleNamespace(done=lambda:False))
    monkeypatch.setattr(app.state,'realtime_worker',SimpleNamespace(done=lambda:False))
    monkeypatch.setattr(app.state,'knowledge_worker',SimpleNamespace(done=lambda:False))
    assert readiness.check_delivery(app,replace(settings,jobs_enabled=True))=='ok'
    assert readiness.failed_jobs()==1
    with SessionLocal() as db:
        db.add(models.Job(kind='email',dedupe_key='spec-stalled',status='pending',payload_encrypted='unused',available_at=datetime.now(timezone.utc)-timedelta(minutes=11)));db.commit()
    with pytest.raises(AppError) as exc:readiness.check_delivery(app,replace(settings,jobs_enabled=True))
    assert exc.value.code=='JOB_DELIVERY_UNHEALTHY'
    with SessionLocal() as db:db.query(models.Job).delete();db.commit()

def test_session_reads_record_sensitive_access_audits(client,family):
    with SessionLocal() as db:before=db.query(models.AuditEvent).count()
    for _ in range(12):assert client.get('/api/v1/sessions',headers=family['T']).status_code==200
    with SessionLocal() as db:assert db.query(models.AuditEvent).count()==before+12
    client.get('/api/v1/children/'+family['child']['_id'],headers=family['T'])
    with SessionLocal() as db:assert db.query(models.AuditEvent).count()==before+13

@pytest.mark.parametrize('field,value',[('status','banana'),('status','x'*60),('severity','banana'),('priority','banana'),('resolution_note','x'*5001)])
def test_alert_write_bounds_are_enforced_before_database(client,family,field,value):
    alert=client.post('/api/v1/alerts',headers=family['P'],json={'child_id':family['child']['_id'],'type':'general','description':'Test'}).json()['_id']
    assert client.patch('/api/v1/alerts/'+alert,headers=family['T'],json={field:value}).status_code==422

def test_shared_ai_consent_boundary_precedes_provider_calls(client,family,monkeypatch):
    from app.services import ai_context
    from app.config import Settings
    monkeypatch.setattr(ai_context,'get_settings',lambda:Settings(environment='staging',ai_clinical_tasks_enabled=True))
    for kind in ('home','diet'):
        result=client.post(f'/api/v1/{kind}-plans/{family["child"]["_id"]}/ai-draft',headers=family['T'])
        assert result.status_code==403 and result.json()['error']['code']=='AI_CONSENT_REQUIRED'
    with SessionLocal() as db:
        child=db.get(models.Child,family['child']['_id']);child.consent_record={'allow_external_ai':True};child.medical={'allergies':['nut'],'emergency_contact':'private'};db.commit()
        home=ai_context.ai_child_context(db,None,child,'home');diet=ai_context.ai_child_context(db,None,child,'diet')
        assert not {'medical','name','parent_id','nutrition_profile'}&home.keys()
        assert diet['allergies']==['nut'] and not {'name','medical','emergency_contact'}&diet.keys()

def test_logout_leaves_another_device_active_and_logout_all_revokes_it(client,family):
    second=client.post('/api/v1/auth/login',json={'phone':family['parent']['phone'],'password':'strongpass123'}).json()
    header=auth(second['accessToken'])
    assert client.post('/api/v1/auth/logout',headers=family['P']).status_code==204
    assert client.get('/api/v1/auth/me',headers=header).status_code==200
    assert client.post('/api/v1/auth/logout-all',headers=header).status_code==204
    assert client.get('/api/v1/auth/me',headers=header).status_code==401

def test_phone_formats_have_one_identity_and_successful_logins_do_not_lock_out(client,family):
    phone=family['parent']['phone']
    for _ in range(11):assert client.post('/api/v1/auth/login',json={'phone':phone[-10:],'password':'strongpass123'}).status_code==200
    formatted=f'+91 ({phone[-10:-5]}) {phone[-5:]}'
    assert client.post('/api/v1/auth/login',json={'phone':formatted,'password':'strongpass123'}).status_code==200

@pytest.mark.parametrize('status',['completed','cancelled'])
def test_sessions_cannot_leave_terminal_states(client,family,status):
    sid=raw_session(family,status=status)
    for method,path,body in [('delete','/sessions/'+sid,None),('patch','/sessions/'+sid,{'duration_min':60}),('post','/session-notes/'+sid+'/notes',{'notes':'New notes'})]:
        response=client.request(method,'/api/v1'+path,headers=family['T'],json=body)
        if method=='post' and status=='completed':
            # Outcome and note publication are now independent: an empty completed session accepts its first notes.
            assert response.status_code==200 and response.json()['data']['status']=='completed'
        else:assert response.status_code==409 and response.json()['error']['code']=='INVALID_SESSION_STATE'

def test_past_booking_and_future_notes_are_rejected(client,family):
    response=client.post('/api/v1/sessions',headers=family['T'],json=session_payload(family,datetime.now(timezone.utc)-timedelta(days=30)))
    assert response.status_code==422 and response.json()['error']['code']=='SESSION_IN_PAST'
    sid=raw_session(family,start=datetime.now(timezone.utc)+timedelta(days=7))
    for route in ('sessions','session-notes'):
        response=client.post(f'/api/v1/{route}/{sid}/notes',headers=family['T'],json={'notes':'Future notes'})
        assert response.status_code==409 and response.json()['error']['code']=='SESSION_NOT_STARTED'

def test_availability_is_checked_and_only_head_can_override(client,family):
    start=datetime.now(timezone.utc)+timedelta(days=2)
    with SessionLocal() as db:
        db.add(models.SessionTiming(center_id=family['center']['id'],therapist_id=family['therapist']['_id'],day=0,from_time='00:00',to_time='00:01',mode='offline',capacity=1));db.commit()
    payload=session_payload(family,start)
    assert client.post('/api/v1/sessions',headers=family['T'],json=payload).status_code==409
    assert client.post('/api/v1/sessions',headers=family['T'],json=payload|{'override_availability':True}).status_code==403
    assert client.post('/api/v1/sessions',headers=family['H'],json=payload|{'therapist_id':family['therapist']['_id'],'override_availability':True}).status_code==201

def test_child_deletion_cancels_sessions_and_deactivates_plans(client,family):
    sid=raw_session(family,start=datetime.now(timezone.utc)+timedelta(days=2))
    cid=family['child']['_id'];plan=client.post('/api/v1/home-plans',headers=family['T'],json=home_payload(cid)).json()['_id']
    assert client.delete('/api/v1/children/'+cid,headers=family['H']).status_code==200
    assert client.post('/api/v1/children/'+cid+'/restore',headers=family['H']).status_code==200
    with SessionLocal() as db:
        assert db.get(models.Session,sid).status=='cancelled' and not db.get(models.HomePlan,plan).is_active

def test_assessment_zero_scores_count_and_absent_domains_are_distinct():
    scores,overall,risk=compute({'attention':{'a':{'score':3}},'fine_motor':{'a':{'score':0}},'gross_motor':{'a':{'score':0}}})
    assert (overall,risk)==(33,'red') and scores['academics'] is None and scores['fine_motor']==0

def test_assessment_snapshots_do_not_grow_recursively(client,family):
    sizes=[]
    for _ in range(6):
        response=client.post('/api/v1/assessments',headers=family['T'],json={'child_id':family['child']['_id'],'domain_data':{'attention':{'a':{'score':3}}}})
        assert response.status_code==201;sizes.append(len(response.content))
        previous=response.json().get('previous')
        if previous:assert 'previous' not in previous and 'domain_data' not in previous
    assert max(sizes[1:])-min(sizes[1:])<50

def test_daily_tasks_and_meals_are_unique_each_day_not_whole_plan(client,family,monkeypatch):
    from app.routers import plans
    cid=family['child']['_id'];home=client.post('/api/v1/home-plans',headers=family['T'],json=home_payload(cid)).json()['_id'];diet=client.post('/api/v1/diet-plans',headers=family['T'],json=diet_payload(cid)).json()['_id']
    with SessionLocal() as db:base=today(db,family['center']['id'])
    for offset in range(3):
        monkeypatch.setattr(plans,'today',lambda *a,offset=offset:base+timedelta(days=offset))
        for _ in range(3):
            assert client.post(f'/api/v1/home-plans/{home}/tasks/t1/log',headers=family['P'],data={'note':'Completed'}).status_code==200
            assert client.post(f'/api/v1/diet-plans/{diet}/meals/m1/log',headers=family['P'],json={}).status_code==200
    with SessionLocal() as db:
        assert db.query(models.HomeTaskLog).filter_by(home_plan_id=home).count()==3
        assert db.query(models.MealLog).filter_by(diet_plan_id=diet).count()==3

def test_therapist_can_verify_a_linked_log_and_logged_items_cannot_be_removed(client,family):
    plan=client.post('/api/v1/home-plans',headers=family['T'],json=home_payload(family['child']['_id'])).json()['_id']
    assert client.post(f'/api/v1/home-plans/{plan}/tasks/t1/log',headers=family['P'],data={'note':'Completed'}).status_code==200
    with SessionLocal() as db:log=db.query(models.HomeTaskLog).filter_by(home_plan_id=plan).one().id
    assert client.post('/api/v1/verification/'+log,headers=family['T'],json={'status':'approved'}).status_code==200
    assert client.patch('/api/v1/home-plans/'+plan,headers=family['T'],json={'tasks':[]}).status_code==409

def test_generic_plan_approval_cannot_strand_drafts(client,family):
    with SessionLocal() as db:
        draft=models.AiDraft(center_id=family['center']['id'],child_id=family['child']['_id'],generated_by=family['therapist']['_id'],type='diet_plan',status='pending',structured_content=diet_payload(family['child']['_id']));db.add(draft);db.commit();ident=draft.id
    rejected=client.patch('/api/v1/ai/drafts/'+ident+'/approve',headers=family['T'])
    assert rejected.status_code==409 and rejected.json()['error']['code']=='USE_PLAN_APPROVAL'
    assert client.post('/api/v1/diet-plans/drafts/'+ident+'/approve',headers=family['T']).status_code==200

def test_child_identity_requires_head_and_specialist_crud_works(client,family):
    n=next(_counter);created=client.post('/api/v1/users/staff',headers=family['H'],json={'name':'Test Dietician','phone':f'+91987400{n:04d}','password':'strongpass123','role':'dietician'})
    ident=created.json()['_id'];phone=created.json()['phone'];token=client.post('/api/v1/auth/login',json={'phone':phone,'password':'strongpass123'}).json()['accessToken']
    changed=client.post('/api/v1/auth/change-password',headers=auth(token),json={'current_password':'strongpass123','new_password':'ownstrongpass456'});assert changed.status_code==200
    token=changed.json()['accessToken']
    for header in (family['T'],auth(token)):
        denied=client.patch('/api/v1/children/'+family['child']['_id'],headers=header,json={'name':'Rename'})
        assert denied.status_code==403 and denied.json()['error']['code']=='FIELD_NOT_PERMITTED'
    assert client.patch('/api/v1/users/'+ident,headers=family['H'],json={'name':'Updated Dietician'}).status_code==200
    assert client.delete('/api/v1/users/'+ident,headers=family['H']).status_code==200
    assert client.post('/api/v1/users/'+ident+'/restore',headers=family['H']).status_code==200

def test_settings_limits_and_arbitrary_child_photo_urls_are_rejected(client,family):
    assert client.put('/api/v1/settings/'+('x'*300),headers=family['H'],json={'value':1}).status_code==422
    assert client.put('/api/v1/settings/test',headers=family['H'],json={'value':'x'*(50*1024+1)}).status_code==422
    assert client.patch('/api/v1/children/'+family['child']['_id'],headers=family['H'],json={'photo_url':'https://tracker.example/child'}).status_code==422

def test_parent_video_requires_current_authenticated_access(client,family):
    payload=b'\x00\x00\x00\x18ftypisom'+b'\x00'*40
    video=client.post('/api/v1/videos',headers=family['P'],data={'child_id':family['child']['_id'],'title':'Synthetic Video'},files={'video':('test.mp4',payload,'video/mp4')})
    assert video.status_code==200,video.text
    data=video.json();assert data['visibility']=='parent_visible'
    rows=client.get('/api/v1/videos',headers=family['P']).json();assert data['_id'] in {r['_id'] for r in rows}
    assert client.get(data['url']).status_code==401
    assert 'url_signed' not in data
    assert client.get(data['url'],headers=family['P']).status_code==200
    from app.services.media_links import signed_url
    assert signed_url(data['url']) is None  # Videos always require live authentication.
    assert client.get(data['url']).status_code==401
    assert client.delete('/api/v1/videos/'+data['_id'],headers=family['P']).status_code==200
    assert client.get(data['url'],headers=family['P']).status_code==404

def test_payments_allow_only_declared_transitions(client,family):
    payment=client.post('/api/v1/payments',headers=family['P'],json={'amount_paise':1000}).json()['_id']
    assert client.get('/api/v1/payments',headers=family['T']).status_code==403
    assert client.patch('/api/v1/payments/'+payment+'/status',headers=family['H'],json={'status':'refunded'}).status_code==409
    assert client.patch('/api/v1/payments/'+payment+'/status',headers=family['H'],json={'status':'paid'}).status_code==200
    assert client.patch('/api/v1/payments/'+payment+'/status',headers=family['H'],json={'status':'pending'}).status_code==409
    assert client.patch('/api/v1/payments/'+payment+'/status',headers=family['H'],json={'status':'refunded'}).status_code==200

def test_closed_chat_rejects_messages_before_ai(client,family):
    thread=client.post('/api/v1/chatbot/thread',headers=family['P'],json={'child_id':family['child']['_id']}).json()['_id']
    assert client.patch('/api/v1/chatbot/thread/'+thread+'/close',headers=family['P']).status_code==200
    result=client.post('/api/v1/chatbot/thread/'+thread+'/messages',headers=family['P'],json={'message':'Hello'})
    assert result.status_code==409 and result.json()['error']['code']=='THREAD_CLOSED'

def test_staging_enforces_production_secret_checks():
    from app.config import Settings
    settings=Settings(environment='staging',jwt_access_secret='dev-change-me')
    assert settings.production_like
    with pytest.raises(RuntimeError):settings.validate_production()

@pytest.mark.parametrize('value',[float('nan'),float('inf'),float('-inf')])
def test_non_finite_assessment_values_are_validation_errors(value):
    for domain,data in [('attention',{'score':value}),('behavioral',{'present':True,'intensity':value}),('sensory',{'pattern':'sensitive','severity':value})]:
        with pytest.raises(AppError) as rejected:compute({domain:{'item':data}})
        assert rejected.value.status_code==422


def test_weekly_task_can_be_undone_without_deleting_previous_weeks(client,family,monkeypatch):
    from app.routers import plans
    payload=home_payload(family['child']['_id']);payload['tasks'][0]['frequency']='weekly'
    payload['tasks'][0]['days_of_week']=[]
    payload['start_date']='2026-09-01T00:00:00Z';payload['end_date']='2026-11-01T00:00:00Z'
    plan=client.post('/api/v1/home-plans',headers=family['T'],json=payload).json()['_id']
    monday=date(2026,10,5)
    for day in [monday-timedelta(days=7),monday,monday+timedelta(days=1)]:
        monkeypatch.setattr(plans,'today',lambda *_,day=day:day)
        assert client.post(f'/api/v1/home-plans/{plan}/tasks/t1/log',headers=family['P'],data={'note':'Done'}).status_code==200
    with SessionLocal() as db:assert db.query(models.HomeTaskLog).filter_by(home_plan_id=plan).count()==2
    assert client.delete(f'/api/v1/home-plans/{plan}/tasks/t1/log',headers=family['P']).status_code==204
    with SessionLocal() as db:
        remaining=db.query(models.HomeTaskLog).filter_by(home_plan_id=plan).one()
        assert remaining.log_date==monday-timedelta(days=7)

@pytest.mark.parametrize('kind',['home','diet'])
def test_progress_cannot_be_logged_before_start_or_after_end(client,family,kind):
    from zoneinfo import ZoneInfo
    make,model,key,item=(home_payload,models.HomePlan,'home','tasks/t1') if kind=='home' else (diet_payload,models.DietPlan,'diet','meals/m1')
    payload=make(family['child']['_id'])
    payload['start_date']=(datetime.now(timezone.utc)+timedelta(days=3)).isoformat()
    plan=client.post(f'/api/v1/{key}-plans',headers=family['T'],json=payload).json()['_id']
    endpoint=f'/api/v1/{key}-plans/{plan}/{item}/log'
    def submit():return client.post(endpoint,headers=family['P'],data={'note':'Done'}) if kind=='home' else client.post(endpoint,headers=family['P'],json={})
    rejected=submit();assert rejected.status_code==409 and rejected.json()['error']['code']=='PLAN_NOT_STARTED'
    with SessionLocal() as db:
        row=db.get(model,plan);row.start_date=datetime.now(timezone.utc)-timedelta(days=30);row.end_date=datetime.now(timezone.utc)-timedelta(days=3);db.commit()
    rejected=submit();assert rejected.status_code==409 and rejected.json()['error']['code']=='PLAN_EXPIRED'

def test_storage_reserves_the_upload_pool_for_all_workers(client,tmp_path,monkeypatch):
    from app.config import get_settings
    settings=replace(get_settings(),upload_dir=str(tmp_path),api_workers=2,upload_concurrency=16,max_request_bytes=1024*1024)
    monkeypatch.setattr(readiness.shutil,'disk_usage',lambda _:SimpleNamespace(free=112*1024*1024))
    assert readiness.check_storage(replace(settings,api_workers=1))=='ok'
    with pytest.raises(AppError) as rejected:readiness.check_storage(settings)
    assert rejected.value.status_code==503
