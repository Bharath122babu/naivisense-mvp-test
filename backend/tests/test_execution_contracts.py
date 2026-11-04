from dataclasses import replace
from datetime import datetime,timedelta,timezone
import json
from unittest.mock import patch
import pytest
from app import models
from app.db import SessionLocal
from app.config import get_settings,Settings
from app.errors import AppError
from app.services import ai_provider,ai_context
from test_backend import bootstrap,home_payload


@pytest.fixture
def family(client):return bootstrap(client,'Execution contracts')


def body(family):return {'child_id':family['child']['_id'],'therapist_id':family['therapist']['_id'],
    'scheduled_at':'2036-04-01T10:00:00Z','duration_min':45,'type':'speech','mode':'offline'}


def test_booking_and_edit_require_exact_therapy_assignment(client,family):
    invalid=client.post('/api/v1/sessions',headers=family['H'],json=body(family)|{'type':'ot'})
    assert invalid.status_code==422 and invalid.json()['error']['code']=='THERAPY_NOT_ASSIGNED'
    booked=client.post('/api/v1/sessions',headers=family['H'],json=body(family))
    assert booked.status_code==201
    changed=client.patch('/api/v1/sessions/'+booked.json()['_id'],headers=family['H'],json={'type':'ot'})
    assert changed.status_code==422
    with SessionLocal() as db:assert db.get(models.Session,booked.json()['_id']).type=='speech'


def test_unconfigured_availability_requires_audited_head_override(client,family,monkeypatch):
    from app.routers import sessions
    monkeypatch.setattr(sessions,'get_settings',lambda:replace(get_settings(),require_explicit_availability=True),raising=False)
    # _availability imports the shared settings getter; patch that boundary.
    import app.config as config
    current=get_settings()
    monkeypatch.setattr(config,'get_settings',lambda:replace(current,require_explicit_availability=True))
    denied=client.post('/api/v1/sessions',headers=family['T'],json=body(family))
    assert denied.status_code==409 and denied.json()['error']['code']=='AVAILABILITY_NOT_CONFIGURED'
    assert client.post('/api/v1/sessions',headers=family['T'],json=body(family)|{'override_availability':True}).status_code==403
    allowed=client.post('/api/v1/sessions',headers=family['H'],json=body(family)|{'override_availability':True})
    assert allowed.status_code==201,allowed.text
    with SessionLocal() as db:
        assert db.query(models.AuditEvent).filter_by(actor_id=family['center']['id'],action='session.availability_override').count()==1


def test_parent_fields_are_consistent_across_list_detail_progress_and_dashboard(client,family):
    cid=family['child']['_id']
    with SessionLocal() as db:
        db.get(models.Child,cid).medical={'private':'PRIVATE-INTAKE'};db.commit()
    assessment=client.post('/api/v1/assessments',headers=family['T'],json={'child_id':cid,
        'domain_data':{'attention':{'a':{'score':2}}},'general_notes':'PRIVATE-ASSESSMENT'})
    assert assessment.status_code==201
    proposed=client.post('/api/v1/goals',headers=family['T'],json={'child_id':cid,'title':'UNPUBLISHED-GOAL'})
    assert proposed.status_code==200
    paths=['/api/v1/children','/api/v1/children/'+cid,'/api/v1/assessments?childId='+cid,
        '/api/v1/assessments/'+assessment.json()['_id'],'/api/v1/parent/child/'+cid+'/progress',
        '/api/v1/parent/dashboard','/api/v1/goals?childId='+cid]
    for path in paths:
        response=client.get(path,headers=family['P'])
        assert response.status_code==200,(path,response.text)
        assert all(marker not in response.text for marker in ('PRIVATE-INTAKE','PRIVATE-ASSESSMENT','UNPUBLISHED-GOAL'))
    assert 'PRIVATE-INTAKE' in client.get('/api/v1/children/'+cid,headers=family['T']).text


def test_snapshot_token_tracks_aggregate_while_legacy_version_stays_explicit(client,family):
    path='/api/v1/children/'+family['child']['_id']+'/snapshot'
    before=client.get(path,headers=family['H']).json()
    with SessionLocal() as db:
        now=datetime.now(timezone.utc)
        db.add(models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],
            therapist_id=family['therapist']['_id'],scheduled_at=now-timedelta(hours=2),end_at=now-timedelta(hours=1),
            type='speech',mode='offline',status='completed'));db.commit()
    after=client.get(path,headers=family['H']).json()
    assert before['version']==after['version'] and before['snapshot_token']!=after['snapshot_token']
    assert before['metrics']['completed_sessions']+1==after['metrics']['completed_sessions']
    assert after['version_scope']=='legacy_child_row_only'
    assert datetime.fromisoformat(after['valid_until'])>datetime.fromisoformat(after['as_of'])


def test_current_guardian_can_grant_and_revoke_provider_specific_consent(client,family):
    cid=family['child']['_id'];path='/api/v1/children/'+cid+'/ai-consent'
    granted=client.put(path,headers=family['P'],json={'granted':True,'providers':['gemini','deepseek']})
    assert granted.status_code==200 and granted.json()['granted'] is True,granted.text
    revoked=client.put(path,headers=family['P'],json={'granted':False})
    assert revoked.status_code==200 and revoked.json()['providers']==[]
    with SessionLocal() as db:
        rows=db.query(models.ConsentEvent).filter_by(child_id=cid).order_by(models.ConsentEvent.recorded_at).all()
        assert [row.decision for row in rows]==['granted','revoked']
        assert all(row.recorded_by==family['parent']['_id'] for row in rows)
        rows[0].decision='revoked'
        with pytest.raises(AppError):db.commit()
        db.rollback()
    assert client.put(path,headers=family['T'],json={'granted':True,'providers':['gemini']}).status_code==403


@pytest.mark.parametrize('provider',['deepseek','mimo'])
def test_explicit_provider_adapter_validates_output_usage_and_never_falls_back(monkeypatch,provider):
    configured=replace(get_settings(),ai_generation_provider=provider,ai_approved_providers=provider,
        **{provider+'_api_key':'synthetic-key',provider+'_model':'explicit-test-model'})
    monkeypatch.setattr(ai_provider,'get_settings',lambda:configured)
    calls=[]
    def remote(url,headers,payload,timeout):
        calls.append((url,headers,payload))
        return 200,{'choices':[{'finish_reason':'stop','message':{'content':'{"ok":true}'}}],
                    'usage':{'prompt_tokens':7,'completion_tokens':3}}
    monkeypatch.setattr(ai_provider,'request_json',remote)
    client=ai_provider.GenerationClient()
    assert client.generate_json('Output JSON','Synthetic input')=={'ok':True}
    assert client.usage['promptTokenCount']==7 and len(calls)==1
    assert calls[0][2]['model']=='explicit-test-model'
    monkeypatch.setattr(ai_provider,'request_json',lambda *a:(429,None))
    with pytest.raises(AppError) as error:client.generate_json('JSON','Synthetic')
    assert error.value.code=='AI_PROVIDER_QUOTA'
    monkeypatch.setattr(ai_provider,'get_settings',lambda:replace(configured,ai_approved_providers=''))
    with pytest.raises(AppError) as error:ai_provider.GenerationClient()
    assert error.value.code=='AI_PROVIDER_NOT_APPROVED'


def test_new_provider_requires_child_specific_permission(client,family,monkeypatch):
    monkeypatch.setattr(ai_context,'get_settings',lambda:replace(get_settings(),ai_generation_provider='deepseek'))
    with SessionLocal() as db:
        child=db.get(models.Child,family['child']['_id']);actor=db.get(models.User,family['therapist']['_id'])
        with pytest.raises(AppError) as error:ai_context.ai_child_context(db,actor,child,'diet')
        assert error.value.code=='AI_CONSENT_REQUIRED'


def test_explicit_consent_provider_list_also_restricts_legacy_gemini(client,family):
    cid=family['child']['_id']
    response=client.put('/api/v1/children/'+cid+'/ai-consent',headers=family['P'],json={'granted':True,'providers':['deepseek']})
    assert response.status_code==200
    with SessionLocal() as db:
        with pytest.raises(AppError) as error:
            ai_context.ai_child_context(db,db.get(models.User,family['therapist']['_id']),db.get(models.Child,cid),'diet')
        assert error.value.code=='AI_PROVIDER_CONSENT_REQUIRED'
    for providers in (None,'gemini',['unknown'],[{}]):
        response=client.patch('/api/v1/children/'+cid,headers=family['H'],json={'consent_record':{'allow_external_ai':True,'external_ai_providers':providers}})
        assert response.status_code==422


def test_staff_profile_uses_actual_booking_availability(client,family):
    tid=family['therapist']['_id']
    with SessionLocal() as db:
        db.get(models.TherapistProfile,tid).available_slots=[{'day':0,'from_time':'01:00','to_time':'02:00'}]
        db.add(models.SessionTiming(center_id=family['center']['id'],therapist_id=tid,day=2,
            from_time='09:00',to_time='12:00',mode='offline',capacity=1));db.commit()
    response=client.get('/api/v1/users/'+tid,headers=family['H'])
    assert response.status_code==200
    assert response.json()['profile']['booking_availability']==[{'day':2,'from_time':'09:00','to_time':'12:00','mode':'offline','capacity':1}]
    assert response.json()['profile']['available_slots']==[{'day':2,'from_time':'09:00','to_time':'12:00'}]
    assert response.json()['profile']['availability_state']=='configured'
