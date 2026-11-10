"""Approval, privacy boundaries and one-time account activation."""
from datetime import datetime,timedelta,timezone
from urllib.parse import urlsplit,parse_qs
import pytest
from app import models
from app.db import SessionLocal
from app.security import hash_password
from test_backend import bootstrap,auth,_counter,provision_center

@pytest.fixture
def admin(client):
    n=next(_counter);phone=f'+91988300{n:04d}'
    with SessionLocal() as db:
        user=models.User(name='Synthetic operations',phone=phone,password_hash=hash_password('operatorpass123'),role='platform_admin',is_verified=True)
        db.add(user);db.commit()
    response=client.post('/api/v1/auth/login',json={'phone':phone,'password':'operatorpass123'})
    assert response.status_code==200
    return auth(response.json()['accessToken'])

def pending_centre(client):
    n=next(_counter)
    response=provision_center(client,{'name':'Applicant','center_name':'Synthetic centre','phone':f'+91988400{n:04d}',
        'password':'strongpass123','city':'Indore','registration_number':'SYNTHETIC-REG'})
    assert response.status_code==201,response.text
    ident=response.json()['user']['_id']
    with SessionLocal() as db:
        profile=db.get(models.CenterProfile,ident);profile.status='pending';profile.centre_code=None
        db.get(models.User,ident).must_change_password=False;db.commit()
    login=client.post('/api/v1/auth/login',json={'phone':f'+91988400{n:04d}','password':'strongpass123'}).json()
    return login,auth(login['accessToken'])

def token_from(link):return parse_qs(urlsplit(link).fragment.split('?',1)[1])['token'][0]


@pytest.mark.parametrize('public_test', [False, True])
def test_head_sets_initial_therapist_password_without_invitation(client, monkeypatch, public_test):
    from dataclasses import replace
    import app.routers.users as users
    from app.config import get_settings
    from app.security import verify_password
    family=bootstrap(client,'Initial therapist password')
    settings=get_settings()
    monkeypatch.setattr(users,'get_settings',lambda:replace(settings,public_test_mode=public_test))
    n=next(_counter);phone=f'+91988700{n:04d}'
    response=client.post('/api/v1/users/therapists',headers=family['H'],json={
        'name':'Synthetic therapist','phone':phone,'password':'synthetic-initial-123',
        'available_days':[1],'session_modes':['offline'],
        'available_slots':[{'day':1,'from_time':'09:00','to_time':'17:00'}]})
    assert response.status_code==201,response.text
    account=response.json()
    assert 'invite_url' not in account and 'password' not in account
    assert account['must_change_password'] is True
    with SessionLocal() as db:
        user=db.get(models.User,account['_id'])
        assert user.center_id==family['center']['id']
        assert user.password_hash!='synthetic-initial-123'
        assert verify_password('synthetic-initial-123',user.password_hash)
        assert db.query(models.Invitation).filter_by(user_id=user.id).count()==0
    login=client.post('/api/v1/auth/login',json={'phone':phone,'password':'synthetic-initial-123'})
    assert login.status_code==200
    assert login.json()['user']['role']=='therapist'
    changed=client.post('/api/v1/auth/change-password',headers=auth(login.json()['accessToken']),
        json={'current_password':'synthetic-initial-123','new_password':'synthetic-chosen-123'})
    assert changed.status_code==200
    assert changed.json()['user']['must_change_password'] is False


def test_public_centre_signup_is_removed_and_creation_requires_operator(client,admin):
    payload={'name':'Private head','center_name':'Private clinic','phone':'+919898001234','email':'private-head@example.com'}
    assert '/api/v1/auth/register' not in client.app.openapi()['paths']
    assert client.post('/api/v1/auth/register',json=payload).status_code==404
    assert client.post('/api/v1/users/center-heads',json=payload).status_code==401
    family=bootstrap(client,'Cannot create centre')
    for header in [family['H'],family['P'],family['T']]:
        assert client.post('/api/v1/users/center-heads',headers=header,json=payload).status_code==403
    created=client.post('/api/v1/users/center-heads',headers=admin,json=payload)
    assert created.status_code==201,created.text
    data=created.json();ident=data['user']['_id']
    assert data['user']['role']=='center_head' and data['user']['centreStatus']=='active'
    assert data['profile']['centre_code'].startswith('NVS-')
    assert 'accessToken' not in data and 'refreshToken' not in data
    assert not created.headers.get('set-cookie')
    assert client.get('/api/v1/auth/me',headers=admin).json()['role']=='platform_admin'
    with SessionLocal() as db:
        assert db.query(models.AuditEvent).filter_by(actor_id=client.get('/api/v1/auth/me',headers=admin).json()['_id'],action='centre.created',target_id=ident).count()==1
    accepted=client.post('/api/v1/auth/accept-invite',json={'token':token_from(data['invite_url']),'password':'chosen centre password'})
    assert accepted.status_code==200 and accepted.json()['user']['_id']==ident
    assert client.post('/api/v1/users/center-heads',headers=admin,json=payload).status_code==409

def test_pending_centre_waits_for_admin_and_receives_unique_code(client,admin):
    data,head=pending_centre(client);ident=data['user']['_id']
    assert data['centreStatus']=='pending'
    assert client.get('/api/v1/users/me',headers=head).status_code==200
    denied=client.get('/api/v1/children',headers=head)
    assert denied.status_code==403 and denied.json()['error']['code']=='CENTRE_NOT_ACTIVE'
    assert client.post('/api/v1/users/parents',headers=head,json={'name':'Parent','phone':'+919898000001'}).status_code==403
    assert client.patch('/api/v1/centre',headers=head,json={'city':'Indore'}).status_code==200
    listed=client.get('/api/v1/admin/centres',headers=admin,params={'status':'pending'}).json()
    assert any(row['_id']==ident for row in listed)
    approved=client.post(f'/api/v1/admin/centres/{ident}/approve',headers=admin)
    assert approved.status_code==200 and approved.json()['centre_code'].startswith('NVS-IND-')
    assert client.get('/api/v1/children',headers=head).status_code==200
    assert client.get('/api/v1/users/me',headers=head).json()['centreCode']==approved.json()['centre_code']
    assert client.post(f'/api/v1/admin/centres/{ident}/approve',headers=admin).status_code==409
    other,_=pending_centre(client)
    approved2=client.post(f"/api/v1/admin/centres/{other['user']['_id']}/approve",headers=admin).json()
    assert approved2['centre_code']!=approved.json()['centre_code']

def test_admin_cannot_read_clinical_data_and_head_cannot_approve(client,admin):
    family=bootstrap(client,'Admin privacy')
    for endpoint in ['/api/v1/children','/api/v1/children/'+family['child']['_id'],'/api/v1/centre','/api/v1/users/staff']:
        assert client.get(endpoint,headers=admin).status_code==403
    assert client.post('/api/v1/admin/centres/'+family['center']['id']+'/approve',headers=family['H']).status_code==403
    assert client.post('/api/v1/auth/register',json={'role':'platform_admin','name':'Attacker','phone':'+919898000002','password':'strongpass123'}).status_code==404

def test_suspension_revokes_every_device_and_reactivation_keeps_code(client,admin):
    family=bootstrap(client,'Suspension');ident=family['center']['id']
    code=client.get('/api/v1/centre',headers=family['H']).json()['centre_code']
    assert client.post(f'/api/v1/admin/centres/{ident}/suspend',headers=admin,json={'reason':'Synthetic review hold'}).status_code==200
    for header in [family['H'],family['T'],family['P']]:assert client.get('/api/v1/auth/me',headers=header).status_code==401
    login=client.post('/api/v1/auth/login',json={'phone':family['center']['phone'],'password':'strongpass123'}).json()
    assert login['user']['centreStatus']=='suspended'
    assert client.get('/api/v1/children',headers=auth(login['accessToken'])).status_code==403
    reactivated=client.post(f'/api/v1/admin/centres/{ident}/reactivate',headers=admin)
    assert reactivated.status_code==200 and reactivated.json()['centre_code']==code
    assert client.get('/api/v1/children',headers=auth(login['accessToken'])).status_code==200

def test_invitation_sets_own_password_is_single_use_and_centre_scoped(client):
    family=bootstrap(client,'Invitation');n=next(_counter)
    invited=client.post('/api/v1/users/parents',headers=family['H'],json={'name':'Invited parent','phone':f'+91988500{n:04d}','email':f'invite{n}@example.com'})
    assert invited.status_code==201,invited.text
    data=invited.json();assert data['is_verified'] is False and data['must_change_password'] is False
    assert 'invite_url' not in client.get('/api/v1/users/staff',headers=family['H'],params={'role':'parent'}).text
    with SessionLocal() as db:assert db.get(models.User,data['_id']).password_hash=='!invite'
    assert client.post('/api/v1/auth/login',json={'phone':data['phone'],'password':'strongpass123'}).status_code==401
    token=token_from(data['invite_url'])
    accepted=client.post('/api/v1/auth/accept-invite',json={'token':token,'password':'mychosenpass123'})
    assert accepted.status_code==200,accepted.text
    assert accepted.json()['user']['is_verified'] is True
    assert client.get('/api/v1/auth/me',headers=auth(accepted.json()['accessToken'])).status_code==200
    assert client.post('/api/v1/auth/accept-invite',json={'token':token,'password':'changedagain123'}).status_code==400
    assert client.post('/api/v1/users/'+data['_id']+'/resend-invite',headers=family['H']).status_code==409
    other=bootstrap(client,'Other invitation')
    assert client.post('/api/v1/users/'+data['_id']+'/resend-invite',headers=other['H']).status_code==403

def test_resend_revokes_prior_link_and_expired_invite_is_rejected(client):
    family=bootstrap(client,'Resend');n=next(_counter)
    invited=client.post('/api/v1/users/parents',headers=family['H'],json={'name':'Invited parent','phone':f'+91988500{n:04d}'}).json()
    new=client.post('/api/v1/users/'+invited['_id']+'/resend-invite',headers=family['H']).json()
    assert client.post('/api/v1/auth/accept-invite',json={'token':token_from(invited['invite_url']),'password':'mychosenpass123'}).status_code==400
    with SessionLocal() as db:
        row=db.query(models.Invitation).filter_by(user_id=invited['_id'],used_at=None).one();row.expires_at=datetime.now(timezone.utc)-timedelta(seconds=1);db.commit()
    assert client.post('/api/v1/auth/accept-invite',json={'token':token_from(new['invite_url']),'password':'mychosenpass123'}).status_code==400

def test_temporary_password_gate_and_change_retains_only_this_device(client):
    family=bootstrap(client,'Password change');n=next(_counter)
    created=client.post('/api/v1/users/parents',headers=family['H'],json={'name':'Temporary parent','phone':f'+91988500{n:04d}','password':'temporarypass123'}).json()
    sessions=[client.post('/api/v1/auth/login',json={'phone':created['phone'],'password':'temporarypass123'}).json() for _ in range(2)]
    assert sessions[0]['user']['must_change_password'] is True
    blocked=client.get('/api/v1/children',headers=auth(sessions[0]['accessToken']))
    assert blocked.status_code==403 and blocked.json()['error']['code']=='PASSWORD_CHANGE_REQUIRED'
    assert client.post('/api/v1/auth/change-password',headers=auth(sessions[0]['accessToken']),json={'current_password':'wrongpassword','new_password':'mychosenpass123'}).status_code==403
    changed=client.post('/api/v1/auth/change-password',headers=auth(sessions[0]['accessToken']),json={'current_password':'temporarypass123','new_password':'mychosenpass123'})
    assert changed.status_code==200 and changed.json()['user']['must_change_password'] is False
    assert client.get('/api/v1/auth/me',headers=auth(changed.json()['accessToken'])).status_code==200
    for old in sessions:
        assert client.get('/api/v1/auth/me',headers=auth(old['accessToken'])).status_code==401
        assert client.post('/api/v1/auth/refresh',json={'refreshToken':old['refreshToken']}).status_code==401
    assert client.post('/api/v1/auth/login',json={'phone':created['phone'],'password':'temporarypass123'}).status_code==401
    assert client.post('/api/v1/auth/login',json={'phone':created['phone'],'password':'mychosenpass123'}).status_code==200

def test_registration_document_is_available_to_review_without_clinical_access(client,admin):
    data,head=pending_centre(client)
    uploaded=client.post('/api/v1/centre/registration-doc',headers=head,files={'document':('certificate.pdf',b'%PDF-1.4\nsynthetic','application/pdf')})
    assert uploaded.status_code==200,uploaded.text
    signed=uploaded.json()['registration_doc_url_signed']
    assert client.get(signed).status_code==200
    assert client.get(uploaded.json()['registration_doc_url'],headers=head).status_code==200
    assert client.get(uploaded.json()['registration_doc_url'],headers=admin).status_code==200
    listing=client.get('/api/v1/admin/centres',headers=admin,params={'status':'pending'}).json()
    row=next(x for x in listing if x['_id']==data['user']['_id'])
    assert row['registration_doc_url_signed']

def test_invitation_uses_configured_browser_origin_and_never_untrusted_origin(client):
    family=bootstrap(client,'Invite origin')
    for origin,expected in [('http://localhost:8080','http://localhost:8080/'),('https://untrusted.example','http://testserver/')]:
        n=next(_counter)
        result=client.post('/api/v1/users/parents',headers=family['H']|{'Origin':origin},json={'name':'Invited','phone':f'+91988500{n:04d}'})
        assert result.status_code==201,result.text
        assert result.json()['invite_url'].startswith(expected)

def test_video_above_old_limit_and_range_playback_stay_scoped(client,admin):
    family=bootstrap(client,'Large video');other=bootstrap(client,'Other video centre')
    payload=b'\x00\x00\x00\x18ftypisom'+b'\x00'*(26*1024*1024)
    upload=client.post('/api/v1/videos',headers=family['P'],data={'child_id':family['child']['_id'],'title':'Synthetic large video'},files={'video':('large.mp4',payload,'video/mp4')})
    assert upload.status_code==200,upload.text
    data=upload.json();url=data['url']
    assert 'url_signed' not in data
    assert client.get(url,headers=family['P']|{'Range':'bytes=0-11'}).status_code==206
    assert client.get(url,headers=other['P']).status_code==404
    assert client.get(url,headers=admin).status_code==403
    assert client.post('/api/v1/centre/registration-doc',headers=family['H'],files={'document':('large.pdf',b'%PDF-'+payload,'application/pdf')}).status_code==413
    assert client.post('/api/v1/admin/centres/'+family['center']['id']+'/suspend',headers=admin,json={'reason':'Synthetic suspension'}).status_code==200
    assert client.get(url,headers=family['P']).status_code==401
