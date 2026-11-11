import json
from dataclasses import replace
from urllib.parse import urlsplit,parse_qs
from datetime import datetime,timedelta,timezone
import pytest
import httpx
from app import models
from app.db import SessionLocal
from app.security import decrypt_secret,encrypt_secret
from app.services import google_calendar as google
from test_backend import bootstrap


@pytest.fixture
def connection(client,monkeypatch):
    family=bootstrap(client,'Calendar connection')
    monkeypatch.setattr(google,'settings',replace(google.settings,google_client_id='synthetic-web-client',
        google_client_secret='synthetic-private-client-secret',google_redirect_uri='https://example.test/api/v1/google/callback'))
    return family


def state(client,family,platform='android'):
    response=client.get('/api/v1/google/auth',headers=family['H'],params={'platform':platform})
    assert response.status_code==200,response.text
    query=parse_qs(urlsplit(response.json()['url']).query)
    assert google.CALENDAR_SCOPE in query['scope'][0]
    assert query['access_type']==['offline']
    return query['state'][0]


def provider(monkeypatch,scope=google.CALENDAR_SCOPE):
    calls=[]
    class Provider:
        def __enter__(self):return self
        def __exit__(self,*args):pass
        def post(self,url,**kwargs):
            calls.append((url,kwargs))
            if url==google.TOKEN:return httpx.Response(200,json={'access_token':'synthetic-access','refresh_token':'synthetic-refresh','scope':scope})
            return httpx.Response(200,json={'id':'synthetic-event'})
        def get(self,url,**kwargs):
            return httpx.Response(200,json={'sub':'synthetic-google-subject','email':'calendar@example.test','email_verified':True})
    monkeypatch.setattr(google.httpx,'Client',lambda **kwargs:Provider())
    return calls


def test_calendar_connection_permission_encryption_and_one_use_state(client,connection,monkeypatch):
    attempt=state(client,connection)
    calls=provider(monkeypatch)
    response=client.get('/api/v1/google/callback',params={'code':'synthetic-code','state':attempt})
    assert response.status_code==200 and 'Google Calendar connected' in response.text
    assert 'synthetic-refresh' not in response.text
    status=client.get('/api/v1/google/status',headers=connection['H']).json()
    assert status['connected'] and status['email']=='calendar@example.test'
    assert 'token' not in json.dumps(status)
    with SessionLocal() as db:
        saved=db.get(models.CenterProfile,connection['center']['id']).google_refresh_token_encrypted
        assert saved!='synthetic-refresh' and decrypt_secret(saved)=='synthetic-refresh'
    before=len(calls)
    replay=client.get('/api/v1/google/callback',params={'code':'another-code','state':attempt})
    assert 'could not connect' in replay.text and len(calls)==before
    assert client.get('/api/v1/google/status',headers=connection['P']).status_code==403


def test_partial_google_permission_does_not_replace_previous_connection(client,connection,monkeypatch):
    with SessionLocal() as db:
        db.get(models.CenterProfile,connection['center']['id']).google_refresh_token_encrypted=encrypt_secret('previous-connection');db.commit()
    attempt=state(client,connection)
    provider(monkeypatch,scope='openid email')
    response=client.get('/api/v1/google/callback',params={'code':'synthetic-code','state':attempt})
    assert 'permission was not granted' in response.text
    with SessionLocal() as db:
        assert decrypt_secret(db.get(models.CenterProfile,connection['center']['id']).google_refresh_token_encrypted)=='previous-connection'


def test_cancelled_and_superseded_oauth_attempts_do_not_connect(client,connection,monkeypatch):
    old=state(client,connection);latest=state(client,connection)
    calls=provider(monkeypatch)
    client.get('/api/v1/google/callback',params={'code':'synthetic-code','state':old})
    assert not calls
    response=client.get('/api/v1/google/callback',params={'error':'access_denied','state':latest})
    assert 'Connection cancelled' in response.text
    assert client.get('/api/v1/google/status',headers=connection['H']).json()['connected'] is False


def test_disconnect_and_sync_are_centre_owned(client,connection,monkeypatch):
    with SessionLocal() as db:
        profile=db.get(models.CenterProfile,connection['center']['id']);profile.google_refresh_token_encrypted=encrypt_secret('synthetic-refresh')
        now=datetime.now(timezone.utc)
        db.add(models.Session(center_id=connection['center']['id'],child_id=connection['child']['_id'],therapist_id=connection['therapist']['_id'],
            scheduled_at=now+timedelta(days=1),end_at=now+timedelta(days=1,minutes=45),type='speech',mode='online',status='scheduled'))
        db.commit()
    calls=provider(monkeypatch)
    assert client.post('/api/v1/google/sync-upcoming',headers=connection['H']).json()['queued']==1
    assert not calls  # Sync queues durable jobs; no browser request waits on Calendar.
    assert client.delete('/api/v1/google/connection',headers=connection['T']).status_code==403
    result=client.delete('/api/v1/google/connection',headers=connection['H'])
    assert result.status_code==200 and result.json()['revocation_confirmed'] is True
    assert client.get('/api/v1/google/status',headers=connection['H']).json()['connected'] is False
    assert client.post('/api/v1/google/sync-upcoming',headers=connection['H']).status_code==409
