"""Regressions for delivery, missing appointments, uploads and stale data."""
import asyncio
import json
from dataclasses import replace
from datetime import datetime,timedelta,timezone
from types import SimpleNamespace
import pytest
from app import models
from app.db import SessionLocal
from app.services import jobs,mail,readiness,google_calendar
from app.security import decrypt_secret
from app.routers import auth
from app.body_limit import BodyLimitMiddleware
from app.errors import AppError
from test_backend import bootstrap


@pytest.fixture
def family(client):return bootstrap(client,'FailureFix')


def _email_setup(monkeypatch):
    monkeypatch.setattr(auth,'settings',replace(auth.settings,public_app_url='https://app.example.com',
        recovery_smtp_host='smtp.example.com',recovery_smtp_user='sender@example.com',
        recovery_smtp_password='synthetic',recovery_smtp_from='sender@example.com'))


def _reset_job(uid):
    with SessionLocal() as db:
        rows=db.query(models.Job).filter_by(kind='account_email').all()
        return next(row.id for row in rows if json.loads(decrypt_secret(row.payload_encrypted))['user_id']==uid)


def test_email_failure_retries_after_restart_without_exposing_link(client,monkeypatch,family):
    _email_setup(monkeypatch)
    uid=family['center']['id']
    with SessionLocal() as db:
        db.get(models.User,uid).email='retry@example.com';db.commit()
    monkeypatch.setattr(mail,'send_account_email',lambda *a:False)
    assert client.post('/api/v1/auth/forgot-password',json={'email':'retry@example.com'}).status_code==202
    ident=_reset_job(uid)
    # Older account mail may already be pending in this session-scoped database.
    # Every claim before our link must still outrank general refresh events.
    with SessionLocal() as db:account_jobs=db.query(models.Job).filter_by(kind='account_email').count()
    original_claim=jobs.claim
    def account_mail_first(*args,**kwargs):
        job=original_claim(*args,**kwargs)
        assert job and job['kind']=='account_email'
        return job
    monkeypatch.setattr(jobs,'claim',account_mail_first)
    for _ in range(account_jobs):
        assert asyncio.run(jobs.run_once())
        with SessionLocal() as db:
            if db.get(models.Job,ident).attempts:break
    with SessionLocal() as db:
        row=db.get(models.Job,ident)
        assert row.status=='pending' and row.attempts==1 and row.error_code=='EMAIL_DELIVERY_FAILED'
        assert 'retry@example.com' not in row.payload_encrypted
        row.available_at=datetime.now(timezone.utc)-timedelta(seconds=1);db.commit()
    sent=[]
    monkeypatch.setattr(mail,'send_account_email',lambda *a:sent.append(a) or True)
    assert asyncio.run(jobs.run_once(ident))
    with SessionLocal() as db:assert db.get(models.Job,ident).status=='done'
    assert len(sent)==1 and 'reset-password?token=' in sent[0][2]


@pytest.mark.parametrize('obsolete',['used','expired','removed','deleted_user'])
def test_obsolete_account_links_are_not_delivered(client,monkeypatch,family,obsolete):
    _email_setup(monkeypatch);uid=family['center']['id']
    with SessionLocal() as db:db.get(models.User,uid).email=f'{uid}@example.com';db.commit()
    client.post('/api/v1/auth/forgot-password',json={'email':f'{uid}@example.com'})
    ident=_reset_job(uid)
    with SessionLocal() as db:
        row=db.query(models.PasswordReset).filter_by(user_id=uid).one()
        if obsolete=='used':row.used_at=datetime.now(timezone.utc)
        elif obsolete=='expired':row.expires_at=datetime.now(timezone.utc)-timedelta(seconds=1)
        elif obsolete=='removed':db.delete(row)
        else:db.get(models.User,uid).deleted_at=datetime.now(timezone.utc)
        db.commit()
    sent=[];monkeypatch.setattr(mail,'send_account_email',lambda *a:sent.append(a) or True)
    assert asyncio.run(jobs.run_once(ident)) and sent==[]


def test_all_upcoming_appointments_can_be_paged(client,family):
    with SessionLocal() as db:
        for i in range(25):
            start=datetime(2037,1,1,tzinfo=timezone.utc)+timedelta(hours=i)
            db.add(models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],
                therapist_id=family['therapist']['_id'],scheduled_at=start,end_at=start+timedelta(minutes=30),
                duration_min=30,type='speech',mode='offline',status='scheduled'))
        db.commit()
    rows=[];offset=0
    while True:
        response=client.get('/api/v1/sessions/upcoming',headers=family['T'],params={'offset':offset,'limit':10})
        assert response.status_code==200
        rows+=response.json()
        if 'x-next-offset' not in response.headers:break
        offset=int(response.headers['x-next-offset'])
    assert len(rows)==25 and len({row['_id'] for row in rows})==25


def test_calendar_create_emits_timezone_for_sqlite_datetime(client,family,monkeypatch):
    captured=[]
    class Provider:
        def __enter__(self):return self
        def __exit__(self,*a):pass
        def request(self,method,url,**kw):
            captured.append(kw['json'])
            return SimpleNamespace(status_code=200,json=lambda:{'id':'synthetic'})
    monkeypatch.setattr(google_calendar,'_access_token',lambda p,connection=None:'synthetic')
    monkeypatch.setattr(google_calendar.httpx,'Client',lambda **kw:Provider())
    from app.security import encrypt_secret
    with SessionLocal() as db:
        db.get(models.CenterProfile,family['center']['id']).google_refresh_token_encrypted=encrypt_secret('synthetic-refresh');db.commit()
        google_calendar.create_event(db,family['center']['id'],summary='test',start=datetime(2037,1,1,9),end=datetime(2037,1,1,10))
    assert captured[0]['start']['dateTime'].endswith('+00:00')
    assert captured[0]['end']['dateTime'].endswith('+00:00')


def test_change_events_are_transactional_and_tenant_scoped(client,family):
    other=bootstrap(client,'OtherCenter')
    marker='Synthetic confidential observation'
    with SessionLocal() as db:
        before={row.id:row.payload_encrypted for row in db.query(models.Job).filter(models.Job.dedupe_key.like('data-change:%'))}
        db.add(models.Concern(center_id=family['center']['id'],child_id=family['child']['_id'],
            created_by=family['parent']['_id'],created_by_role='parent',category='behavior',description=marker))
        db.flush();db.rollback()
        assert {row.id:row.payload_encrypted for row in db.query(models.Job).filter(models.Job.dedupe_key.like('data-change:%'))}==before
        db.add(models.Concern(center_id=family['center']['id'],child_id=family['child']['_id'],
            created_by=family['parent']['_id'],created_by_role='parent',category='behavior',description=marker))
        db.commit()
        payloads=[json.loads(decrypt_secret(row.payload_encrypted)) for row in db.query(models.Job).filter(models.Job.dedupe_key.like('data-change:%')) if row.payload_encrypted!=before.get(row.id)]
        assert payloads and all(p['event']=='dataChanged' and set(p['data'])=={'centerId','childId','resource','revision'} for p in payloads)
        allowed={row.id for row in db.query(models.User).filter_by(center_id=family['center']['id'])}|{family['center']['id']}
        assert {p['user_id'] for p in payloads}<=allowed
        assert other['parent']['_id'] not in {p['user_id'] for p in payloads}
        assert marker not in json.dumps(payloads)


def test_body_spool_replays_in_small_chunks_and_cleans_up(tmp_path):
    chunks=[b'a'*70000,b'b'*70000];received=[]
    async def scenario():
        incoming=iter([{'type':'http.request','body':c,'more_body':i==0} for i,c in enumerate(chunks)])
        async def receive():return next(incoming)
        async def send(message):pass
        async def downstream(scope,receive,send):
            while True:
                item=await receive();received.append(item['body'])
                if not item['more_body']:break
        middleware=BodyLimitMiddleware(downstream,200000,spool_dir=tmp_path)
        await middleware({'type':'http','method':'POST'},receive,send)
        assert middleware.active==0
    asyncio.run(scenario())
    assert b''.join(received)==b''.join(chunks) and max(map(len,received))<=65536
    assert list(tmp_path.iterdir())==[]


def test_upload_admission_does_not_wait_or_read_body(monkeypatch):
    from app import security
    monkeypatch.setattr(security,'decode_token',lambda _: {'type':'access','sub':'test'})
    async def scenario():
        async def forbidden(*a):raise AssertionError('admission must reject before reading')
        sent=[]
        async def send(item):sent.append(item)
        middleware=BodyLimitMiddleware(forbidden,10,max_spools=1);middleware.active=1
        await middleware({'type':'http','method':'POST','headers':[(b'content-type',b'multipart/form-data'),(b'authorization',b'Bearer test')]},forbidden,send)
        assert sent[0]['status']==503
    asyncio.run(scenario())


def test_json_cannot_use_the_larger_multipart_upload_budget(tmp_path):
    async def scenario():
        async def downstream(*a):raise AssertionError('Oversized JSON must be rejected before parsing')
        async def receive():return {'type':'http.request','body':b'x'*(1024*1024+1),'more_body':False}
        sent=[]
        async def send(item):sent.append(item)
        middleware=BodyLimitMiddleware(downstream,32*1024*1024,spool_dir=tmp_path)
        await middleware({'type':'http','method':'POST','headers':[(b'content-type',b'application/json')]},receive,send)
        assert sent[0]['status']==413 and middleware.active==0
    asyncio.run(scenario())
    assert list(tmp_path.iterdir())==[]


def test_readiness_detects_dead_worker_and_low_disk(client,monkeypatch):
    from app.main import app,settings
    with pytest.raises(AppError,match='Background delivery'):
        readiness.check_delivery(app,replace(settings,jobs_enabled=True))
    monkeypatch.setattr(readiness.shutil,'disk_usage',lambda _:SimpleNamespace(free=0))
    with pytest.raises(AppError,match='Upload storage'):
        readiness.check_storage(settings)
