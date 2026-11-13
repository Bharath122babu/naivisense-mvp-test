from dataclasses import replace
from urllib.parse import parse_qs, urlsplit

from app.routers import auth
from app.services import jobs, mail
from app.db import SessionLocal
from app import models
import asyncio
from test_backend import provision_center


def test_recovery_requires_delivery_configuration(client):
    response=client.post('/api/v1/auth/forgot-password',json={'email':'nobody@example.com'})
    assert response.status_code==503
    assert response.json()['error']['code']=='RECOVERY_UNAVAILABLE'


def test_recovery_is_single_use_and_revokes_sessions(client,monkeypatch):
    sent=[]
    monkeypatch.setattr(auth,'settings',replace(auth.settings,public_app_url='https://app.example.com',recovery_smtp_host='smtp.example.com',recovery_smtp_user='sender@example.com',recovery_smtp_password='secret',recovery_smtp_from='sender@example.com'))
    monkeypatch.setattr(mail,'send_account_email',lambda email,subject,body: sent.append((email,body.split('\n')[-1])) or True)
    phone='+919876548761'
    email='recovery-test@example.com'
    registration=provision_center(client,{'name':'Recovery Head','center_name':'Recovery Clinic','phone':phone,'email':email,'password':'old password'})
    assert registration.status_code==201,registration.text
    login=client.post('/api/v1/auth/login',json={'phone':phone,'password':'old password'}).json()
    old_access=login['accessToken']
    old_refresh=login['refreshToken']
    unknown=client.post('/api/v1/auth/forgot-password',json={'email':'unknown@example.com'})
    assert unknown.status_code==202
    assert sent==[]
    requested=client.post('/api/v1/auth/forgot-password',json={'email':email})
    assert requested.status_code==202
    with SessionLocal() as db:
        ident=db.query(models.Job.id).filter(models.Job.kind=='account_email',models.Job.dedupe_key.like('reset-email:%')).order_by(models.Job.created_at.desc()).first()[0]
    assert asyncio.run(jobs.run_once(ident))
    assert len(sent)==1
    assert sent[0][0]==email
    assert sent[0][1].startswith('https://app.example.com/#/reset-password?token=') or sent[0][1].startswith('https://app.example.com/reset-password?token=')
    _split = urlsplit(sent[0][1])
    _raw_query = _split.fragment.partition('?')[2] if (_split.fragment and '?' in _split.fragment) else _split.query
    token = parse_qs(_raw_query)['token'][0]
    changed=client.post('/api/v1/auth/reset-password',json={'token':token,'password':'new password'})
    assert changed.status_code==200,changed.text
    assert client.post('/api/v1/auth/reset-password',json={'token':token,'password':'another password'}).status_code==400
    assert client.get('/api/v1/auth/me',headers={'Authorization':f'Bearer {old_access}'}).status_code==401
    assert client.post('/api/v1/auth/refresh',json={'refreshToken':old_refresh}).status_code==401
    assert client.post('/api/v1/auth/login',json={'phone':phone,'password':'old password'}).status_code==401
    assert client.post('/api/v1/auth/login',json={'phone':phone,'password':'new password'}).status_code==200
