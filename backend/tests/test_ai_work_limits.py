"""No live provider calls: exercise quotas, leases, validation and durable jobs."""
import json,uuid
import os
from dataclasses import replace
from datetime import datetime,timedelta,timezone
import pytest
import httpx
from redis import RedisError
from app import models
from app.db import SessionLocal
from app.errors import AppError
from app.config import get_settings
from app.services import ai_limits,rate_limits,jobs,gemini
from app.services.ai_draft_validation import validate
from app.services.ai_context import ai_child_context
from test_backend import bootstrap


def test_provider_allows_slow_inference_with_bounded_connection_timeout(monkeypatch):
    from app.services import provider_http
    client=httpx.Client
    def upstream(request):
        timeouts=request.extensions['timeout']
        assert timeouts['read']==45
        assert timeouts['connect']==5 and timeouts['pool']==2
        return httpx.Response(200,json={'answer':'generated'})
    monkeypatch.setattr(provider_http.httpx,'Client',lambda **options:client(
        transport=httpx.MockTransport(upstream),**options))
    assert provider_http.request_json('https://provider.invalid',{},{})==(200,{'answer':'generated'})

def test_provider_concurrency_has_bounded_shared_slots(monkeypatch,client):
    monkeypatch.setattr(ai_limits,'get_settings',lambda:replace(get_settings(),ai_provider_concurrency=1))
    with ai_limits.provider_slot():
        with pytest.raises(AppError) as error:
            with ai_limits.provider_slot():pass
        assert error.value.code=='AI_BUSY'
    with ai_limits.provider_slot():pass

def test_daily_budget_survives_counter_cleanup(monkeypatch,client):
    key='daily-test:'+uuid.uuid4().hex
    with SessionLocal() as db:
        rate_limits.consume(db,key,1,86400)
    jobs.cleanup()
    with SessionLocal() as db,pytest.raises(AppError) as error:
        rate_limits.consume(db,key,1,86400)
    assert error.value.status_code==429

def test_redis_failure_does_not_reset_limits(monkeypatch):
    monkeypatch.setattr(rate_limits,'get_settings',lambda:replace(get_settings(),redis_url='redis://unused'))
    monkeypatch.setattr(rate_limits,'_redis',lambda url:(_ for _ in ()).throw(RedisError('offline')))
    with SessionLocal() as db,pytest.raises(AppError) as error:rate_limits.consume(db,'failure',10)
    assert error.value.status_code==503

@pytest.mark.skipif(not os.environ.get('NAIVISENSE_TEST_REDIS_URL'),reason='Requires disposable Redis')
def test_real_redis_counters_are_shared_and_expire(monkeypatch,client):
    url=os.environ['NAIVISENSE_TEST_REDIS_URL']
    monkeypatch.setattr(rate_limits,'get_settings',lambda:replace(get_settings(),redis_url=url))
    key='rate-test:'+uuid.uuid4().hex
    with SessionLocal() as db:rate_limits.consume(db,key,1)
    with SessionLocal() as other,pytest.raises(AppError):rate_limits.consume(other,key,1)
    connection=rate_limits._redis(url)
    keys=list(connection.scan_iter('ns:rate:*'))
    assert keys and all(0<connection.ttl(k)<=62 for k in keys)

def test_summary_draft_is_validated_before_it_can_be_approved():
    with pytest.raises(AppError):validate('therapy_plan',{'goals':['Only goals']})
    result=validate('therapy_plan',{'goals':['Practice'],'interventions':['Review'],'review_criteria':['Recorded observation'],'safety_notes':['Clinician review required'],'uncertainties':['Insufficient history']})
    assert result['uncertainties']

@pytest.mark.parametrize('status,code',[(401,'AI_AUTH_ERROR'),(403,'AI_AUTH_ERROR'),(429,'AI_PROVIDER_QUOTA'),(404,'AI_MODEL_UNAVAILABLE'),(500,'AI_UPSTREAM_ERROR')])
def test_provider_error_types_are_actionable(status,code):
    with pytest.raises(AppError) as error:gemini._check_status(status)
    assert error.value.code==code

def test_live_child_requires_consent_even_on_public_test(monkeypatch,client):
    family=bootstrap(client,'AI consent')
    from app.services import ai_context
    monkeypatch.setattr(ai_context,'get_settings',lambda:replace(get_settings(),public_test_mode=True))
    with SessionLocal() as db:
        child=db.get(models.Child,family['child']['_id']);user=db.get(models.User,family['parent']['_id'])
        with pytest.raises(AppError) as error:ai_child_context(db,user,child,'diet')
        assert error.value.code=='AI_CONSENT_REQUIRED'
        child.consent_record={'allow_external_ai':True}
        assert 'age' in ai_child_context(db,user,child,'diet')

def test_knowledge_job_replay_status_and_centre_boundary(monkeypatch,client):
    family=bootstrap(client,'Reference queue')
    from app.routers import knowledge_jobs
    monkeypatch.setattr(knowledge_jobs,'get_settings',lambda:replace(get_settings(),jobs_enabled=True))
    body={'title':'Approved care reference','content':'Only trusted reviewed reference text.','audience':'parent'}
    first=client.post('/api/v1/rag/jobs',headers=family['H'],json=body)
    assert first.status_code==202,first.text
    ident=first.json()['_id']
    assert client.post('/api/v1/rag/jobs',headers=family['H'],json=body).json()['_id']==ident
    assert client.get('/api/v1/rag/jobs/'+ident,headers=family['P']).status_code==403
    other=bootstrap(client,'Other reference centre')
    assert client.get('/api/v1/rag/jobs/'+ident,headers=other['H']).status_code==404
    with SessionLocal() as db:
        row=db.get(models.Job,ident)
        assert 'reference text' not in row.payload_encrypted
        payload=json.loads(knowledge_jobs.decrypt_secret(row.payload_encrypted))
    calls=[]
    def fake_ingest(db,**kwargs):
        calls.append(kwargs)
        db.add(models.KnowledgeDocument(id=kwargs['document_id'],center_id=kwargs['center_id'],uploaded_by=kwargs['uploaded_by'],title=kwargs['title'],visibility='center',metadata_json=kwargs['metadata']))
        db.commit()
    monkeypatch.setattr(knowledge_jobs,'ingest',fake_ingest)
    knowledge_jobs.process(payload);knowledge_jobs.process(payload)
    assert len(calls)==1



def test_reference_retry_cannot_bypass_pending_job_cap(monkeypatch,client):
    family=bootstrap(client,'Retry capacity')
    from app.routers import knowledge_jobs
    from app.security import encrypt_secret
    monkeypatch.setattr(knowledge_jobs,'get_settings',lambda:replace(get_settings(),jobs_enabled=True))
    cid=family['center']['id']
    with SessionLocal() as db:
        for n in range(11):
            row=models.Job(kind='knowledge',dedupe_key=f'knowledge:{cid}:capacity{n}',payload_encrypted=encrypt_secret(json.dumps({'title':'Synthetic reference','document_id':models.new_id()})),status='pending' if n<10 else 'failed')
            db.add(row);db.flush()
            if n==10:ident=row.id
        db.commit()
    response=client.post('/api/v1/rag/jobs/'+ident+'/retry',headers=family['H'])
    assert response.status_code==503 and response.json()['error']['code']=='AI_QUEUE_FULL'
    with SessionLocal() as db:assert db.get(models.Job,ident).status=='failed'
