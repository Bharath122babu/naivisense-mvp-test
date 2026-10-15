"""Anonymous applications, centre-scoped decisions and single-use activation."""
from concurrent.futures import ThreadPoolExecutor
from dataclasses import replace
from datetime import datetime, timedelta, timezone
from urllib.parse import urlsplit, parse_qs
import pytest
from app import models
from app.db import SessionLocal
from test_backend import bootstrap, auth, _counter

@pytest.fixture
def family(client):
    with SessionLocal() as db:
        db.query(models.RateBucket).delete();db.commit()
    return bootstrap(client,'Membership')

def payload(client,family,role='parent'):
    n=next(_counter)
    code=client.get('/api/v1/centre',headers=family['H']).json()['centre_code']
    return {'centre_code':code.lower(),'name':'New Member','phone':f'+91988100{n:04d}','requested_role':role}

def submit(client,family,role='parent'):
    data=payload(client,family,role)
    response=client.post('/api/v1/auth/join-requests',json=data)
    assert response.status_code==202,response.text
    receipt=response.json()['receipt']
    rows=client.get('/api/v1/centre/join-requests',headers=family['H']).json()
    ident=next(r['_id'] for r in rows if r['phone']==data['phone'])
    return data,receipt,ident

def decide(client,family,ident,**extra):
    return client.post(f'/api/v1/centre/join-requests/{ident}/decision',headers=family['H'],
        json={'decision':'approve','identity_confirmed':True,**extra})

def test_request_is_not_an_account_and_receipt_is_not_auth(client,family):
    data,receipt,ident=submit(client,family)
    with SessionLocal() as db:
        assert not db.query(models.User).filter_by(phone=data['phone']).first()
        row=db.get(models.CentreJoinRequest,ident)
        assert receipt!=row.receipt_hash and len(row.receipt_hash)==64
    assert client.post('/api/v1/auth/login',json={'phone':data['phone'],'password':'strongpass123'}).status_code==401
    assert client.get('/api/v1/children',headers=auth(receipt)).status_code==401
    status=client.post('/api/v1/auth/join-status',json={'receipt':receipt})
    assert status.status_code==200 and status.json()['status']=='pending'
    assert set(status.json())=={'status','message'}
    assert status.headers['cache-control']=='no-store'
    assert client.post('/api/v1/auth/join-status',json={'receipt':'x'*43}).status_code==404

@pytest.mark.parametrize('role,approved',[('parent','parent'),('clinician','therapist'),('clinician','dietician'),('clinician','clinical_psychologist'),('clinician','lead_therapist')])
def test_approval_requires_private_invitation_then_member_password(client,family,role,approved):
    data,receipt,ident=submit(client,family,role)
    response=decide(client,family,ident,role=approved)
    assert response.status_code==200,response.text
    assert client.post('/api/v1/auth/join-status',json={'receipt':receipt}).json()['status']=='approved'
    with SessionLocal() as db:
        user=db.get(models.User,response.json()['user_id'])
        assert user.role==approved and user.center_id==family['center']['id'] and user.password_hash=='!invite'
    assert client.post('/api/v1/auth/login',json={'phone':data['phone'],'password':'strongpass123'}).status_code==401
    token=parse_qs(urlsplit(response.json()['invite_url']).fragment.split('?',1)[1])['token'][0]
    accepted=client.post('/api/v1/auth/accept-invite',json={'token':token,'password':'chosenbyrecipient123'})
    assert accepted.status_code==200,accepted.text
    assert accepted.json()['user']['role']==approved
    assert client.post('/api/v1/auth/accept-invite',json={'token':token,'password':'newchosenpassword'}).status_code==400
    assert decide(client,family,ident).status_code==409

def test_centre_and_role_boundaries_and_identity_confirmation(client,family):
    data,_,ident=submit(client,family)
    other=bootstrap(client,'OtherMembership')
    assert client.get('/api/v1/centre/join-requests',headers=other['H']).json()==[]
    assert client.post(f'/api/v1/centre/join-requests/{ident}/decision',headers=other['H'],json={'decision':'reject'}).status_code==404
    for header in (family['P'],family['T']):
        assert client.get('/api/v1/centre/join-requests',headers=header).status_code==403
        assert client.post(f'/api/v1/centre/join-requests/{ident}/decision',headers=header,json={'decision':'reject'}).status_code==403
        assert client.post('/api/v1/users/parents',headers=header,json={'name':'Bad Member','phone':data['phone']}).status_code==403
        assert client.post('/api/v1/children',headers=header,json={}).status_code==403
    assert decide(client,family,ident,identity_confirmed=False).status_code==422
    assert decide(client,family,ident,role='therapist').status_code==422
    assert decide(client,family,ident,role='center_head').status_code==422
    for role in ('center_head','platform_admin','child','lead_therapist'):
        assert client.post('/api/v1/auth/join-requests',json={**payload(client,family),'requested_role':role}).status_code==422
    assert client.post('/api/v1/auth/join-requests',json={**payload(client,family),'center_id':other['center']['id']}).status_code==422

def test_expiration_rejection_duplicates_and_suspended_centre(client,family):
    data,receipt,ident=submit(client,family)
    assert client.post('/api/v1/auth/join-requests',json=data).status_code==409
    assert decide(client,family,ident,decision='reject').json()['status']=='rejected'
    assert client.post('/api/v1/auth/join-status',json={'receipt':receipt}).json()['status']=='rejected'
    _,receipt,ident=submit(client,family)
    with SessionLocal() as db:
        db.get(models.CentreJoinRequest,ident).expires_at=datetime.now(timezone.utc)-timedelta(seconds=1);db.commit()
    assert decide(client,family,ident).status_code==409
    assert client.post('/api/v1/auth/join-status',json={'receipt':receipt}).status_code==404
    data=payload(client,family)
    with SessionLocal() as db:
        db.get(models.CenterProfile,family['center']['id']).status='suspended';db.commit()
    assert client.post('/api/v1/auth/join-requests',json=data).status_code==404

@pytest.mark.parametrize('public',[False,True])
def test_concurrent_decisions_create_one_account(client,family,monkeypatch,public):
    if public:
        import app.routers.users as users
        current=users.get_settings()
        monkeypatch.setattr(users,'get_settings',lambda:replace(current,public_test_mode=True))
    data,_,ident=submit(client,family)
    with ThreadPoolExecutor(max_workers=2) as executor:
        responses=list(executor.map(lambda _:decide(client,family,ident),range(2)))
    assert sorted(r.status_code for r in responses)==[200,409],[r.text for r in responses]
    with SessionLocal() as db:assert db.query(models.User).filter_by(phone=data['phone']).count()==1

def test_same_phone_cannot_create_duplicate_pending_requests(client,family):
    data=payload(client,family)
    with ThreadPoolExecutor(max_workers=2) as executor:
        responses=list(executor.map(lambda _:client.post('/api/v1/auth/join-requests',json=data),range(2)))
    assert sorted(r.status_code for r in responses)==[202,409],[r.text for r in responses]

def test_phone_abuse_limit_and_cleanup(client,family):
    data=payload(client,family)
    for _ in range(3):assert client.post('/api/v1/auth/join-requests',json={**data,'centre_code':'NVS-BAD-0000'}).status_code==404
    limited=client.post('/api/v1/auth/join-requests',json=data)
    assert limited.status_code==429
    assert 1<=int(limited.headers['retry-after'])<=86400
    assert int(limited.headers['retry-after'])==limited.json()['error']['details']['retry_after']
    _,_,ident=submit(client,family)
    with SessionLocal() as db:
        db.get(models.CentreJoinRequest,ident).expires_at=datetime.now(timezone.utc)-timedelta(days=1);db.commit()
    from app.services.jobs import cleanup
    cleanup()
    with SessionLocal() as db:assert db.get(models.CentreJoinRequest,ident) is None

def test_public_enrollment_rejects_centre_chosen_password(client,family,monkeypatch):
    import app.routers.users as users
    monkeypatch.setattr(users,'get_settings',lambda:replace(users_settings,public_test_mode=True))
    from app.config import get_settings
    users_settings=get_settings()
    response=client.post('/api/v1/users/parents',headers=family['H'],json={'name':'Safe Invite','phone':payload(client,family)['phone'],'password':'headchosenpassword'})
    assert response.status_code==422 and response.json()['error']['code']=='INVITATION_REQUIRED'

def test_web_microphone_is_same_origin_only(client):
    assert 'microphone=(self)' in client.get('/health').headers['permissions-policy']

def test_auth_body_bound_applies_without_declared_length(client):
    response=client.post('/api/v1/auth/join-status',content=iter([b'{"receipt":"',b'x'*17000,b'"}']),headers={'content-type':'application/json'})
    assert response.status_code==413

def test_centre_queue_capacity_and_ip_budget(client,family):
    data=payload(client,family)
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        for index in range(100):
            db.add(models.CentreJoinRequest(center_id=family['center']['id'],name='Pending Applicant',
                phone=f'+91888900{index:04d}',requested_role='parent',receipt_hash=f'{index:064x}',expires_at=now+timedelta(days=1)))
        db.commit()
    response=client.post('/api/v1/auth/join-requests',json=data)
    assert response.status_code==429 and response.json()['error']['code']=='JOIN_QUEUE_FULL'
    with SessionLocal() as db:db.query(models.RateBucket).delete();db.commit()
    for index in range(10):
        assert client.post('/api/v1/auth/join-requests',json={**data,'phone':f'+91888700{index:04d}','centre_code':'NVS-BAD-0000'}).status_code==404
    assert client.post('/api/v1/auth/join-requests',json={**data,'phone':'+918887000100'}).status_code==429
