from calendar_fixtures import calendar_payload
"""Regression probes for the externally supplied October 19 review."""
from dataclasses import replace
from datetime import datetime, timedelta, timezone
import importlib.util
import json
from pathlib import Path
import sys
import pytest
from app import models
from app.config import Settings, get_settings
from app.db import SessionLocal, engine
from app.errors import AppError
from app.routers import ai_rag
from app.security import encrypt_secret
from app.services import storage, google_calendar, jobs
from app.services.gemini import GeminiClient
from test_backend import bootstrap, home_payload
from test_account_access import admin


def test_settings_reads_environment_after_import(monkeypatch, tmp_path):
    previous=get_settings()
    monkeypatch.setenv('UPLOAD_DIR',str(tmp_path))
    monkeypatch.setenv('DATABASE_URL','postgres://example.invalid/review_test')
    monkeypatch.setenv('UPLOAD_CONCURRENCY','3')
    monkeypatch.setenv('JOBS_ENABLED','true')
    assert Settings().upload_dir==str(tmp_path)
    assert Settings().database_url=='postgresql+psycopg://example.invalid/review_test'
    assert Settings().upload_concurrency==3 and Settings().jobs_enabled
    get_settings.cache_clear()
    try:assert get_settings().upload_dir==str(tmp_path)
    finally:
        # Restore the shared cached test config before monkeypatch teardown.
        monkeypatch.undo();get_settings.cache_clear()
        assert get_settings()==previous


@pytest.mark.parametrize('status,code',[(403,'CSRF_REJECTED'),(413,'REQUEST_TOO_LARGE'),(429,'RATE_LIMITED')])
def test_cors_survives_early_security_errors(client,monkeypatch,status,code):
    import app.main as main
    origin=main.settings.origins[0]
    headers={'Origin':origin}
    if status==403:headers['Cookie']='ns_access=synthetic'
    elif status==413:headers['Content-Length']=str(main.settings.max_request_bytes+1)
    else:
        def reject(*args):raise AppError(429,'RATE_LIMITED','Slow down')
        monkeypatch.setattr(main,'_consume_request',reject)
    result=client.post('/api/v1/auth/login',headers=headers,json={})
    assert result.status_code==status and result.json()['error']['code']==code
    assert result.headers.get('access-control-allow-origin')==origin
    assert result.headers.get('access-control-allow-credentials')=='true'


def test_cors_survives_streamed_body_limit(client):
    import app.main as main
    origin=main.settings.origins[0]
    result=client.post('/api/v1/auth/login',content=(b'x'*17000 for _ in range(1)),headers={'Origin':origin})
    assert result.status_code==413
    assert result.headers.get('access-control-allow-origin')==origin
    denied=client.post('/api/v1/auth/login',json={},headers={'Origin':'https://untrusted.invalid'})
    assert 'access-control-allow-origin' not in denied.headers


def test_centre_document_auth_does_not_depend_on_signed_link(client,monkeypatch,tmp_path,admin):
    family=bootstrap(client,'Document review')
    key='a'*32+'.pdf';path='/api/v1/media/documents/'+key
    monkeypatch.setattr(storage,'settings',replace(storage.settings,upload_dir=str(tmp_path)))
    file=storage.media_path('documents',key);file.parent.mkdir(parents=True,exist_ok=True);file.write_bytes(b'%PDF-review')
    with SessionLocal() as db:
        db.get(models.CenterProfile,family['center']['id']).registration_doc_url=path;db.commit()
    result=client.get(path,headers=family['H'])
    assert result.status_code==200 and result.content==b'%PDF-review'
    assert client.get(path,headers=admin).content==b'%PDF-review'
    assert client.get(path,headers=family['P']).status_code==403
    other=bootstrap(client,'Other document centre')
    assert client.get(path,headers=other['H']).status_code==404
    assert client.get('/api/v1/media/photos/'+key,headers=admin).status_code==403


def test_evidence_download_checks_child_assignment(client,monkeypatch,tmp_path):
    family=bootstrap(client,'Evidence review');other=bootstrap(client,'Evidence other')
    plan=client.post('/api/v1/home-plans',headers=family['T'],json=home_payload(family['child']['_id']))
    assert plan.status_code==200,plan.text
    key='b'*32+'.jpg';path='/api/v1/media/evidence/'+key
    monkeypatch.setattr(storage,'settings',replace(storage.settings,upload_dir=str(tmp_path)))
    file=storage.media_path('evidence',key);file.parent.mkdir(parents=True,exist_ok=True);file.write_bytes(b'private evidence')
    with SessionLocal() as db:
        db.add(models.HomeTaskLog(center_id=family['center']['id'],home_plan_id=plan.json()['_id'],
            child_id=family['child']['_id'],task_id='t1',logged_by=family['parent']['_id'],evidence_url=path))
        db.commit()
    for headers in (family['H'],family['T'],family['P']):
        result=client.get(path,headers=headers)
        assert result.status_code==200 and result.content==b'private evidence',result.text
    assert client.get(path,headers=other['P']).status_code==404
    assert client.get(path).status_code==401
    with SessionLocal() as db:
        db.query(models.ChildTherapist).filter_by(child_id=family['child']['_id']).delete();db.commit()
    assert client.get(path,headers=family['T']).status_code==403


def test_chat_keeps_selected_child_when_question_mentions_hidden_name(client,monkeypatch):
    family=bootstrap(client,'Name review')
    with SessionLocal() as db:
        selected=db.get(models.Child,family['child']['_id'])
        hidden=models.Child(center_id=selected.center_id,parent_id=selected.parent_id,name='Hidden Patient',
            dob=selected.dob,gender='boy')
        db.add(hidden);db.commit()
    prompts=[]
    def generate(self,system,prompt,**kwargs):
        prompts.append(json.loads(prompt))
        return 'Open the other child profile to review their care.'
    monkeypatch.setattr(GeminiClient,'generate_text',generate)
    response=client.post('/api/v1/ai/chat',headers=family['T'],json={
        'child_id':family['child']['_id'],'message':'Compare this child and Hidden Patient'})
    assert response.status_code==200,response.text
    assert response.json()['child_id']==family['child']['_id']
    assert prompts[-1]['selected_child_name']==family['child']['name']


def test_legacy_insights_logs_usage_without_clinical_payload(client,monkeypatch):
    family=bootstrap(client,'Insights review');counts=[]
    monkeypatch.setattr(ai_rag,'retrieve',lambda *a,**k:[])
    def generate(self,*a,**k):
        counts.append(engine.pool.checkedout());self.usage={'promptTokenCount':12,'candidatesTokenCount':8}
        return {'observations':['Private child observation'],'review_questions':['Review progress'],
            'safety_notes':['Clinician review'],'uncertainties':[]}
    monkeypatch.setattr(GeminiClient,'generate_json',generate)
    result=client.post('/api/v1/ai/insights',headers=family['T'],json={'child_id':family['child']['_id']})
    assert result.status_code==200,result.text
    assert counts==[0]
    with SessionLocal() as db:
        row=db.query(models.AiCall).filter_by(child_id=family['child']['_id'],endpoint='/ai/insights').one()
        assert (row.input_tokens,row.output_tokens)==(12,8)
        assert 'Private child observation' not in str(row.redacted_request)+row.response_summary


def test_settings_null_rejected_but_json_types_preserved(client):
    family=bootstrap(client,'Settings review')
    path='/api/v1/settings/review.value'
    for value in ({'enabled':True},['a'],False,42,'value'):
        response=client.put(path,headers=family['H'],json={'value':value})
        assert response.status_code==200 and response.json()['value']==value,response.text
    assert client.put(path,headers=family['H'],json={'value':None}).status_code==422
    assert client.get(path,headers=family['H']).json()['value']=='value'


def test_payment_filter_rejects_other_centre_parent(client):
    family=bootstrap(client,'Payment review');other=bootstrap(client,'Payment other')
    result=client.get('/api/v1/payments',headers=family['H'],params={'parentId':other['parent']['_id']})
    assert result.status_code==403


def test_seed_demo_completes_real_onboarding_routes(client,monkeypatch,tmp_path):
    path=Path(__file__).resolve().parents[2]/'tools'/'seed_demo.py'
    spec=importlib.util.spec_from_file_location('review_seed_demo',path)
    seed=importlib.util.module_from_spec(spec);spec.loader.exec_module(seed)
    monkeypatch.setattr(seed,'OUTPUT',tmp_path/'logins.json')
    monkeypatch.setattr(sys,'argv',['seed_demo.py'])
    def call(base,method,path,body=None,token=None):
        response=client.request(method,path,json=body,headers={'Authorization':'Bearer '+token} if token else {})
        assert response.is_success,response.text
        return response.status_code,response.json() if response.content else None
    monkeypatch.setattr(seed,'call',call)
    from test_backend import admin_headers
    monkeypatch.setenv('NAIVISENSE_OPERATOR_TOKEN',admin_headers(client)['Authorization'].removeprefix('Bearer '))
    seed.main()
    result=json.loads(seed.OUTPUT.read_text())
    assert len(result['accounts'])==6
    for role,credentials in result['accounts'].items():
        login=client.post('/api/v1/auth/login',json=credentials)
        assert login.status_code==200 and login.json()['user']['role']==role
        assert not login.json()['user']['must_change_password']


def test_calendar_meet_retry_and_delete_reconcile_session(client,monkeypatch,calendar_remote):
    import app.routers.google as router
    family=bootstrap(client,'Meet review')
    with SessionLocal() as db:
        db.get(models.CenterProfile,family['center']['id']).google_refresh_token_encrypted=encrypt_secret('synthetic')
        row=models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],
            therapist_id=family['therapist']['_id'],type='speech',mode='online',status='scheduled',
            scheduled_at=datetime.now(timezone.utc)+timedelta(days=10),duration_min=45,calendar_version=1,calendar_sync_status='pending')
        row.end_at=row.scheduled_at+timedelta(minutes=45)
        db.add(row);db.commit();sid=row.id
    creates=[];deletes=[]
    def create(db,*a,**k):
        assert engine.pool.checkedout()==0
        creates.append(k.get('event_id'));return {'id':k.get('event_id') or 'random-event','hangoutLink':'https://meet.example.test/review'}
    def delete(db,cid,eid,**kwargs):
        assert engine.pool.checkedout()==0
        deletes.append(eid)
    monkeypatch.setattr(router,'create_event',create)
    monkeypatch.setattr(google_calendar,'delete_event',delete)
    monkeypatch.setattr(google_calendar,'create_event',create)
    monkeypatch.setattr(google_calendar,'update_event',lambda *a,**k:{'hangoutLink':'https://meet.example.test/review'})
    result=client.post('/api/v1/google/meet',headers=family['T'],json={'session_id':sid})
    assert result.status_code==200 and result.json()['calendar_sync_status']=='pending' and result.json()['meeting_link'] is None,result.text
    with SessionLocal() as db:version=db.get(models.Session,sid).calendar_version
    jobs._calendar(calendar_payload(sid,version))
    result=client.post('/api/v1/google/meet',headers=family['T'],json={'session_id':sid})
    assert result.status_code==200 and result.json()['meeting_link'],result.text
    assert creates==['ns'+sid]
    with SessionLocal() as db:
        row=db.get(models.Session,sid);event_id=row.calendar_event_id
        assert row.calendar_sync_status=='synced' and row.calendar_synced_at
    assert client.delete('/api/v1/sessions/'+sid,headers=family['T']).status_code==200
    with SessionLocal() as db:version=db.get(models.Session,sid).calendar_version
    jobs._calendar(calendar_payload(sid,version))
    assert deletes==[event_id]
    with SessionLocal() as db:
        row=db.get(models.Session,sid)
        assert row.calendar_event_id is None and row.meeting_link is None
        assert row.calendar_sync_status=='disabled' and row.calendar_provider is None
        version=row.calendar_version
    jobs._calendar(calendar_payload(sid,version))
    assert len(creates)==1
    recreated=client.post('/api/v1/google/meet',headers=family['T'],json={'session_id':sid})
    assert recreated.status_code==409,recreated.text
    assert creates==['ns'+sid]
