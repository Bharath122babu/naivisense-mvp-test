"""Regression tests for reproduced disclosure and session/payment attacks."""
from datetime import datetime, timedelta, timezone
from pathlib import Path
import hashlib
import secrets
import pytest
from fastapi.testclient import TestClient
from app import models
from app.main import app
from app.db import SessionLocal
from app.errors import AppError
from app.security import new_id
from app.services.rate_limits import consume
from test_backend import bootstrap, register_center, auth, _counter, provision_center


@pytest.fixture
def siblings(client):
    a=bootstrap(client,'Visibility')
    # Another family/therapist in the SAME center, not a different tenant.
    n=next(_counter)
    t=client.post('/api/v1/users/therapists',headers=a['H'],json={'name':'Other therapist','phone':f'+91987500{n:04d}','password':'strongpass123'}).json()
    n=next(_counter)
    p=client.post('/api/v1/users/parents',headers=a['H'],json={'name':'Other parent','phone':f'+91987600{n:04d}','password':'strongpass123'}).json()
    c=client.post('/api/v1/children',headers=a['H'],json={'name':'Other child','dob':'2020-01-01T00:00:00Z','gender':'boy','diagnosis':['asd'],'therapy_targets':['speech'],'severity':'mild','parent_id':p['_id'],'therapists':[{'therapist_id':t['_id'],'therapy_type':'speech','schedule':[{'enrollment_mode':'offline','days':[2],'from_time':'10:00','to_time':'11:00'}]}]}).json()
    assert '_id' in c,c
    ids={}
    from app.config import get_settings
    key=new_id()+'.mp4'
    media_path=Path(get_settings().upload_dir)/'videos'/key
    media_path.parent.mkdir(parents=True,exist_ok=True)
    media_path.write_bytes(b'\x00\x00\x00\x18ftypisom'+b'\x00'*32)
    with SessionLocal() as db:
        common={'center_id':a['center']['id'],'child_id':c['_id']}
        rows={
            'alerts':models.Alert(**common,raised_by=p['_id'],type='behavior',description='private',severity='high',source='parent'),
            'concerns':models.Concern(**common,created_by=p['_id'],created_by_role='parent',category='other',description='private'),
            'payments':models.Payment(**common,parent_id=p['_id'],amount_paise=1000,type='session'),
            'attendance':models.Attendance(**common,date=datetime.now(timezone.utc),status='present',marked_by=p['_id']),
            'verification/pending':models.Verification(**common,log_id=new_id(),log_type='attendance'),
            'ai/drafts':models.AiDraft(**common,generated_by=t['_id'],type='home_plan',content='private'),
            'videos':models.Video(**common,uploaded_by=p['_id'],uploaded_by_role='parent',title='Private video',url='/api/v1/media/videos/'+key,storage_key=str(media_path.resolve()),visibility='parent_visible'),
        }
        db.add_all(rows.values()); db.commit()
        ids={key:row.id for key,row in rows.items()}
    return a,c,ids


@pytest.mark.parametrize('endpoint',['alerts','concerns','payments','attendance','verification/pending','ai/drafts','videos'])
def test_collections_do_not_disclose_unassigned_child(client,siblings,endpoint):
    a,c,ids=siblings
    r=client.get('/api/v1/'+endpoint,headers=a['T'])
    if endpoint=='payments':assert r.status_code==403
    else:
        assert r.status_code==200,r.text
        assert ids[endpoint] not in {row['_id'] for row in r.json()}
    head=client.get('/api/v1/'+endpoint,headers=a['H'])
    assert head.status_code==200,head.text
    assert ids[endpoint] in {row['_id'] for row in head.json()}


def test_unassigned_child_mutations_and_media_forbidden(client,siblings):
    a,c,ids=siblings
    for method,path,data in [
        ('PATCH','alerts/'+ids['alerts'],{'status':'resolved'}),
        ('PATCH','concerns/'+ids['concerns'],{'status':'resolved'}),
        ('PATCH','attendance/update-status',{'attendance_id':ids['attendance'],'status':'absent'}),
        ('PATCH','ai/drafts/'+ids['ai/drafts']+'/approve',{}),
        ('POST','ai/plan/'+ids['ai/drafts']+'/approve',{}),
        ('GET','videos/'+ids['videos'],None),
        ('DELETE','videos/'+ids['videos'],None),
    ]:
        r=client.request(method,'/api/v1/'+path,headers=a['T'],json=data)
        assert r.status_code in {403,404},(path,r.text)
    video=client.get('/api/v1/videos/'+ids['videos'],headers=a['H']).json()
    assert 'storage_key' not in video
    assert client.get(video['url'],headers=a['H']).status_code==200
    assert client.get(video['url'],headers=a['T']).status_code==403
    assert client.post('/api/v1/videos/'+ids['videos']+'/assign',headers=a['H'],json={'child_id':a['child']['_id']}).status_code==403


def test_parent_cannot_self_settle_payment_and_manual_settlement_is_audited(client):
    a=bootstrap(client,'Settlement')
    base={'child_id':a['child']['_id'],'amount_paise':1000,'type':'session'}
    for attack in [{'status':'paid'},{'status':'refunded'},{'razorpay_payment_id':'pay_forged'},{'paid_at':'2030-01-01'}]:
        r=client.post('/api/v1/payments',headers=a['P'],json=base|attack)
        assert r.status_code==403,r.text
    payment=client.post('/api/v1/payments',headers=a['P'],json=base)
    assert payment.status_code==200 and payment.json()['status']=='pending'
    pid=payment.json()['_id']
    assert client.patch(f'/api/v1/payments/{pid}/status',headers=a['P'],json={'status':'paid'}).status_code==403
    paid=client.patch(f'/api/v1/payments/{pid}/status',headers=a['H'],json={'status':'paid','razorpay_payment_id':'pay_'+pid})
    assert paid.status_code==200 and paid.json()['paid_at']
    with SessionLocal() as db:
        event=db.query(models.AuditEvent).filter_by(target_id=pid,action='payment.reconciled').one()
        assert event.actor_id==a['center']['id'] and event.details['source']=='manual_center_head'
    second=client.post('/api/v1/payments',headers=a['P'],json=base).json()['_id']
    assert client.patch(f'/api/v1/payments/{second}/status',headers=a['H'],json={'status':'paid','razorpay_payment_id':'pay_'+pid}).status_code==409


def test_parent_reviews_hide_admin_notes_and_profile_hides_credentials(client):
    a=bootstrap(client,'PrivateFields')
    r=client.post('/api/v1/reviews',headers=a['H'],json={'child_id':a['child']['_id'],'period_start':'2030-01-01T00:00:00Z','period_end':'2030-02-01T00:00:00Z','text_observations':'public','admin_notes':'private','status':'published'})
    assert r.status_code==200,r.text
    rows=client.get('/api/v1/reviews',params={'childId':a['child']['_id']},headers=a['P']).json()
    assert 'admin_notes' not in rows[0]
    with SessionLocal() as db:
        profile=db.get(models.TherapistProfile,a['therapist']['_id']);profile.mail_password_encrypted='private ciphertext';db.commit()
    me=client.get('/api/v1/users/me',headers=a['T']).json()
    assert 'mail_password_encrypted' not in me['profile']


def test_logout_immediately_revokes_access_and_refresh(client):
    center=register_center(client,'Revocation')
    h=auth(center['token'])
    assert client.post('/api/v1/auth/logout',headers=h).status_code==204
    assert client.get('/api/v1/auth/me',headers=h).status_code==401
    assert client.post('/api/v1/auth/refresh',json={'refreshToken':center['refresh']}).status_code==401


def test_web_cookies_do_not_expose_tokens_and_require_csrf_origin():
    with TestClient(app) as web:
        n=next(_counter)
        headers={'X-Naivisense-Client':'web','Origin':'http://testserver'}
        created=provision_center(web,{'name':'Web Cookies','center_name':'Web Cookies Clinic','phone':f'+91987700{n:04d}','password':'strongpass123'})
        assert created.status_code==201,created.text
        r=web.post('/api/v1/auth/login',headers=headers,json={'phone':f'+91987700{n:04d}','password':'strongpass123'})
        assert r.status_code==200,r.text
        assert r.json()['cookieSession'] is True and 'accessToken' not in r.json() and 'refreshToken' not in r.json()
        assert all('HttpOnly' in v and 'SameSite=strict' in v for v in r.headers.get_list('set-cookie'))
        assert web.get('/api/v1/auth/me').status_code==200
        assert web.post('/api/v1/auth/refresh',json={}).status_code==403
        assert web.post('/api/v1/auth/refresh',headers=headers|{'Origin':'https://attacker.example'},json={}).status_code==403
        assert web.post('/api/v1/auth/refresh',headers=headers,json={}).status_code==200
        token=web.cookies.get('ns_access')
        assert web.post('/api/v1/auth/logout',headers=headers,json={}).status_code==204
        assert 'ns_access' not in web.cookies and 'ns_refresh' not in web.cookies
        assert web.get('/api/v1/auth/me',headers=auth(token)).status_code==401


def test_database_limiter_is_shared_between_sessions():
    key='regression:'+secrets.token_hex(12)
    with SessionLocal() as a: consume(a,key,2)
    with SessionLocal() as b: consume(b,key,2)
    with SessionLocal() as c,pytest.raises(AppError) as error: consume(c,key,2)
    assert error.value.status_code==429


def test_email_verification_is_single_use_and_production_cannot_bypass(client,monkeypatch):
    from app.routers import auth as auth_module,users
    from app.config import Settings
    settings=Settings(environment='production',public_app_url='https://app.example.com',recovery_smtp_host='smtp.example.com')
    monkeypatch.setattr(auth_module,'settings',settings)
    monkeypatch.setattr(users,'get_settings',lambda:settings)
    sent=[]
    from app.services import mail,jobs
    import asyncio
    monkeypatch.setattr(mail,'send_account_email',lambda email,subject,body: sent.append(body) or True)
    n=next(_counter);phone=f'+91987800{n:04d}'
    payload={'name':'Verified Center','phone':phone,'email':f'verify{n}@example.com','password':'strongpass123'}
    assert client.post('/api/v1/users/center-heads',json=payload|{'center_name':'Clinic'}).status_code==401
    r=provision_center(client,payload|{'center_name':'Verified Clinic'})
    assert r.status_code==201 and r.json()['verificationRequired'] and 'accessToken' not in r.json()
    assert client.post('/api/v1/auth/login',json=payload).status_code==403
    with SessionLocal() as db:
        ident=db.query(models.Job.id).filter(models.Job.kind=='account_email',models.Job.dedupe_key.like('verify-email:%')).order_by(models.Job.created_at.desc()).first()[0]
    assert asyncio.run(jobs.run_once(ident))
    token=sent[0].split('token=')[1].strip()
    assert client.post('/api/v1/auth/verify-email',json={'token':token}).status_code==200
    assert client.post('/api/v1/auth/verify-email',json={'token':token}).status_code==400
    assert client.post('/api/v1/auth/login',json=payload).status_code==200


def test_restored_user_cannot_reuse_session_from_before_deletion(client):
    a=bootstrap(client,'RestoreSession')
    uid=a['therapist']['_id']
    assert client.delete('/api/v1/users/'+uid,headers=a['H']).status_code==200
    assert client.post('/api/v1/users/'+uid+'/restore',headers=a['H'],json={}).status_code==200
    assert client.get('/api/v1/auth/me',headers=a['T']).status_code==401


def test_therapist_cannot_modify_unrelated_google_calendar_event(client):
    a=bootstrap(client,'CalendarPermission')
    assert client.put('/api/v1/google/calendar',headers=a['T'],json={'eventId':'unrelated','summary':'attack'}).status_code==409
    assert client.delete('/api/v1/google/calendar/unrelated',headers=a['T']).status_code==409


def test_production_consent_is_required_for_enrollment_and_external_ai(client,monkeypatch):
    from app.routers import children,ai_rag
    from app.services import ai_context
    from app.config import Settings
    a=bootstrap(client,'Consent')
    monkeypatch.setattr(children,'get_settings',lambda:Settings(environment='production'))
    monkeypatch.setattr(ai_rag,'get_settings',lambda:Settings(environment='production'))
    monkeypatch.setattr(ai_context,'get_settings',lambda:Settings(environment='production',ai_clinical_tasks_enabled=True))
    payload={'name':'No Consent','dob':'2020-01-01T00:00:00Z','gender':'boy','diagnosis':['asd'],'therapy_targets':['speech'],'severity':'mild','parent_id':a['parent']['_id'],'therapists':[{'therapist_id':a['therapist']['_id'],'therapy_type':'speech','schedule':[{'enrollment_mode':'offline','days':[2],'from_time':'10:00','to_time':'11:00'}]}]}
    denied=client.post('/api/v1/children',headers=a['H'],json=payload)
    assert denied.status_code==422 and denied.json()['error']['code']=='CONSENT_REQUIRED'
    accepted=client.post('/api/v1/children',headers=a['H'],json=payload|{'consent_record':{'confirmed':True,'given_by':'Guardian','given_at':datetime.now(timezone.utc).isoformat()}})
    assert accepted.status_code==201,accepted.text
    assert accepted.json()['consent_record']['recorded_by']==a['center']['id']
    blocked=client.post('/api/v1/ai/home-plan',headers=a['T'],json={'child_id':a['child']['_id']})
    assert blocked.status_code==403 and blocked.json()['error']['code']=='AI_CONSENT_REQUIRED',blocked.text


def test_streamed_body_limit_does_not_depend_on_content_length():
    import asyncio
    from app.body_limit import BodyLimitMiddleware
    invoked=[];responses=[]
    async def downstream(scope,receive,send):invoked.append(True)
    messages=iter([{'type':'http.request','body':b'1234','more_body':True},{'type':'http.request','body':b'5678','more_body':False}])
    async def receive():return next(messages)
    async def send(message):responses.append(message)
    asyncio.run(BodyLimitMiddleware(downstream,6)({'type':'http','method':'POST'},receive,send))
    assert not invoked and responses[0]['status']==413
