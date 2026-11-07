"""Reproduce the audit failures through real routes and isolated storage/providers."""
from dataclasses import replace
from datetime import datetime, timedelta, timezone
import json
from concurrent.futures import ThreadPoolExecutor
import time
import subprocess
import sys
import pytest
from app import models
from app.db import SessionLocal, engine
from app.security import decrypt_secret
from app.services import jobs, rate_limits
from app.services.gemini import GeminiClient
from app.errors import AppError
from test_backend import bootstrap


def test_stale_goal_is_rejected_and_encrypted_history_is_atomic(client):
    family=bootstrap(client,'Concurrent edits')
    goal=client.post('/api/v1/goals',headers=family['T'],json={
        'child_id':family['child']['_id'],'title':'Private original goal'}).json()
    path='/api/v1/goals/'+goal['_id']
    assert goal['version']==1
    assert client.patch(path,headers=family['T'],json={'title':'No baseline'}).status_code==428
    saved=client.patch(path,headers=family['T'],json={'title':'Private new goal','expected_version':1})
    assert saved.status_code==200 and saved.json()['version']==2
    stale=client.patch(path,headers=family['T'],json={'title':'Stale overwrite','expected_version':1})
    assert stale.status_code==409 and stale.json()['error']['code']=='EDIT_CONFLICT'
    with SessionLocal() as db:
        rows=db.query(models.ClinicalRevision).filter_by(resource_id=goal['_id']).order_by(models.ClinicalRevision.created_at,models.ClinicalRevision.id).all()
        assert len(rows)==2
        encoded=rows[-1].snapshot_encrypted
        assert 'Private' not in encoded
        content=json.loads(decrypt_secret(encoded))
        assert content['record']['version']==2
        assert content['changes']['title']=={'before':'Private original goal','after':'Private new goal'}
        assert rows[-1].actor_id==family['therapist']['_id']
        db.get(models.Goal,goal['_id']).title='Rolled back'
        db.flush();db.rollback()
        assert db.query(models.ClinicalRevision).filter_by(resource_id=goal['_id']).count()==2


def test_ai_releases_database_and_rejects_access_revoked_during_generation(client,monkeypatch):
    family=bootstrap(client,'Provider boundary')
    counts=[]
    def generate(self,*args,**kwargs):
        counts.append(engine.pool.checkedout())
        with SessionLocal() as db:
            db.query(models.ChildTherapist).filter_by(child_id=family['child']['_id'],therapist_id=family['therapist']['_id']).delete()
            db.commit()
        return 'This answer must not be published'
    monkeypatch.setattr(GeminiClient,'generate_text',generate)
    result=client.post('/api/v1/ai/chat',headers=family['T'],json={
        'child_id':family['child']['_id'],'message':'Review progress'})
    assert counts==[0]
    assert result.status_code==403,result.text
    assert 'This answer' not in result.text
    with SessionLocal() as db:
        assert db.query(models.AiCall).filter_by(child_id=family['child']['_id']).count()==0


def test_daily_budget_does_not_use_redis(client,monkeypatch):
    calls=[]
    monkeypatch.setattr(rate_limits,'_redis_count',lambda *args:calls.append(args) or 1)
    with SessionLocal() as db:
        rate_limits.consume(db,'architecture:daily',1,86400,durable=True)
        with pytest.raises(AppError) as error:
            rate_limits.consume(db,'architecture:daily',1,86400,durable=True)
        assert error.value.status_code==429
    assert calls==[]


def test_fast_job_lane_is_independent_and_lease_renewal_checks_owner(client):
    with SessionLocal() as db:
        jobs.enqueue(db,'account_email',{'purpose':'notice','user_id':'architecture-audit-user'},'architecture-email')
        jobs.enqueue(db,'realtime',{'event':'dataChanged','user_id':'audit','data':{}},'architecture-fast')
        db.commit()
        ident=db.query(models.Job.id).filter_by(dedupe_key='architecture-fast').scalar()
    claimed=jobs.claim(ident,lane='realtime')
    assert claimed['kind']=='realtime' and jobs.renew(claimed)
    assert not jobs.renew({**claimed,'owner':'wrong-owner'})
    with SessionLocal() as db:
        email=db.query(models.Job.id).filter_by(dedupe_key='architecture-email').scalar()
    assert jobs.claim(email,lane='realtime') is None
    jobs.finish(claimed)
    with SessionLocal() as db:
        db.query(models.Job).filter(models.Job.id.in_([ident,email])).delete(synchronize_session=False)
        db.commit()


def test_media_misses_combine_and_capacity_skips_pinned_readers(client,monkeypatch,tmp_path):
    from app.services import media_cache,storage,blob_storage
    from app.config import get_settings
    config=replace(get_settings(),upload_dir=str(tmp_path),media_cache_max_bytes=16)
    monkeypatch.setattr(media_cache,'get_settings',lambda:config)
    monkeypatch.setattr(storage,'settings',config)
    monkeypatch.setattr(blob_storage,'enabled',lambda:True)
    calls=[]
    def fetch(category,key,target):
        calls.append(key);time.sleep(0.05)
        target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(b'12345678')
    monkeypatch.setattr(blob_storage,'fetch',fetch)
    with ThreadPoolExecutor(max_workers=2) as pool:
        paths=list(pool.map(lambda _:storage.resolve_media('videos','audit.mp4'),range(2)))
    assert calls==['audit.mp4'] and paths[0].read_bytes()==b'12345678'
    with media_cache.pinned('videos','audit.mp4'):
        with pytest.raises(AppError) as error:
            with media_cache.reserve(tmp_path/'videos'/'other.mp4',16):pass
        assert error.value.code=='MEDIA_CACHE_FULL'
        assert paths[0].is_file()
    with media_cache.reserve(tmp_path/'videos'/'other.mp4',16):pass
    assert not paths[0].exists()


def test_parent_private_reads_are_audited_without_payloads(client):
    family=bootstrap(client,'Access audit coverage')
    path='/api/v1/reviews'
    result=client.get(path,headers=family['P'],params={'childId':family['child']['_id']})
    assert result.status_code==200
    with SessionLocal() as db:
        events=db.query(models.AuditEvent).filter_by(actor_id=family['parent']['_id'],action='api.get').all()
        assert any(event.details.get('path')==path for event in events)
        assert all('payload' not in event.details and 'body' not in event.details for event in events)


def test_revision_history_is_clinician_only_and_audit_failure_hides_read_payload(client,monkeypatch):
    family=bootstrap(client,'Revision privacy')
    goal=client.post('/api/v1/goals',headers=family['T'],json={
        'child_id':family['child']['_id'],'title':'Protected clinical goal'}).json()
    path='/api/v1/goals/'+goal['_id']+'/history'
    assert client.get(path,headers=family['P']).status_code==403
    result=client.get(path,headers=family['T'])
    assert result.status_code==200 and result.json()[0]['content']['record']['title']=='Protected clinical goal'
    from app import main
    def unavailable(*args):raise RuntimeError('synthetic audit outage')
    monkeypatch.setattr(main,'_audit_request',unavailable)
    denied=client.get(path,headers=family['T'])
    assert denied.status_code==503 and 'Protected clinical goal' not in denied.text


def test_calendar_http_calls_do_not_keep_database_connections(client,monkeypatch):
    import httpx
    from app.security import encrypt_secret
    from app.services import google_calendar as calendar
    family=bootstrap(client,'Calendar phase')
    with SessionLocal() as db:
        profile=db.get(models.CenterProfile,family['center']['id'])
        profile.google_refresh_token_encrypted=encrypt_secret('synthetic-refresh')
        db.commit()
    counts=[]
    class Provider:
        def __enter__(self):return self
        def __exit__(self,*args):pass
        def post(self,url,**kwargs):
            counts.append(engine.pool.checkedout())
            return httpx.Response(200,json={'access_token':'synthetic-access'} if url==calendar.TOKEN else {'id':'event'})
    monkeypatch.setattr(calendar.httpx,'Client',lambda **kwargs:Provider())
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        assert calendar.create_event(db,family['center']['id'],summary='Synthetic event',start=now,end=now+timedelta(hours=1))['id']=='event'
    assert counts==[0,0]


def test_media_lock_is_shared_with_other_processes(tmp_path):
    from app.services.media_cache import _lock
    script = """
import sys
from app.services.media_cache import _lock
from app.errors import AppError
try:
    with _lock(sys.argv[1], 'same-media', wait=0): print('unexpected lock')
except AppError as error:
    print(error.code)
"""
    with _lock(tmp_path,'same-media'):
        result=subprocess.run([sys.executable,'-c',script,str(tmp_path)],capture_output=True,text=True,timeout=15)
    assert result.returncode==0 and result.stdout.strip()=='MEDIA_CACHE_BUSY',result.stderr


def test_mutation_audit_outage_does_not_return_false_503(client,monkeypatch):
    from app import main
    family=bootstrap(client,'Mutation audit resiliency')
    def unavailable(*args):raise RuntimeError('synthetic audit outage')
    monkeypatch.setattr(main,'_audit_request',unavailable)
    response=client.post('/api/v1/goals',headers=family['T'],json={
        'child_id':family['child']['_id'],'title':'Committed resilient goal'})
    assert response.status_code in {200,201}
    assert response.json().get('title')=='Committed resilient goal'
    goal_id = response.json()['_id']
    read_resp=client.get('/api/v1/goals/' + goal_id + '/history',headers=family['T'])
    assert read_resp.status_code==503
