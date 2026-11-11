from calendar_fixtures import calendar_payload
"""Failure/replay/restart contracts for the code reliability release."""
import asyncio
import json
from datetime import datetime, timedelta, timezone
from pathlib import Path
import pytest
from sqlalchemy import event
from app import models
from app.db import SessionLocal, engine
from app.services import jobs
from app.errors import AppError
from app.security import decrypt_secret, encrypt_secret
from test_backend import bootstrap

@pytest.fixture
def family(client):return bootstrap(client,'Reliability')

def session_body(family,mode='offline'):
    return {'child_id':family['child']['_id'],'scheduled_at':'2036-04-01T10:00:00Z','duration_min':45,'type':'speech','mode':mode}

def test_actor_scoped_replay_and_changed_body_conflict(client,family):
    headers=family['P']|{'Idempotency-Key':'payment-repeat-123'}
    body={'child_id':family['child']['_id'],'amount_paise':500}
    first=client.post('/api/v1/payments',headers=headers,json=body)
    repeat=client.post('/api/v1/payments',headers=headers,json=body)
    assert first.status_code==repeat.status_code==200,(first.text,repeat.text)
    assert first.json()==repeat.json() and repeat.headers['Idempotency-Replayed']=='true'
    changed=client.post('/api/v1/payments',headers=headers,json=body|{'amount_paise':600})
    assert changed.status_code==409 and changed.json()['error']['code']=='IDEMPOTENCY_CONFLICT'
    other=client.post('/api/v1/payments',headers=family['H']|{'Idempotency-Key':'payment-repeat-123'},json=body|{'parent_id':family['parent']['_id']})
    assert other.status_code==200 and other.json()['_id']!=first.json()['_id']
    with SessionLocal() as db:
        assert db.query(models.Payment).filter_by(child_id=family['child']['_id']).count()==2
        saved=db.query(models.Operation).filter_by(actor_id=family['parent']['_id']).one()
        assert 'amount_paise' not in saved.response_encrypted
        assert 'amount_paise' in decrypt_secret(saved.response_encrypted)

def test_rejected_submission_can_be_corrected_with_same_key(client,family):
    h=family['P']|{'Idempotency-Key':'corrected-payment'}
    body={'amount_paise':-1}
    assert client.post('/api/v1/payments',headers=h,json=body).status_code==422
    assert client.post('/api/v1/payments',headers=h,json={'amount_paise':100}).status_code==200

def test_session_replay_does_not_create_extra_session_or_notifications(client,family):
    h=family['T']|{'Idempotency-Key':'repeat-session-123'}
    a=client.post('/api/v1/sessions',headers=h,json=session_body(family))
    b=client.post('/api/v1/sessions',headers=h,json=session_body(family))
    assert a.status_code==b.status_code==201 and a.json()==b.json(),(a.text,b.text)
    with SessionLocal() as db:
        assert db.query(models.Session).filter_by(child_id=family['child']['_id']).count()==1
        assert db.query(models.Job).filter(models.Job.dedupe_key.like('session:'+a.json()['_id']+':%')).count()==2

def test_video_link_is_saved_replay_safe_and_scoped(client,family):
    concern=client.post('/api/v1/concerns',headers=family['P'],json={'child_id':family['child']['_id'],'category':'behavior','description':'For review'}).json()
    h=family['P']|{'Idempotency-Key':'repeat-video-123'}
    data={'title':'Evidence','child_id':family['child']['_id'],'linked_concern_id':concern['_id']}
    files={'video':('evidence.mp4',b'\x00\x00\x00\x18ftypisom'+b'\x00'*40,'video/mp4')}
    first=client.post('/api/v1/videos',headers=h,data=data,files=files)
    second=client.post('/api/v1/videos',headers=h,data=data,files=files)
    assert first.status_code==second.status_code==200,(first.text,second.text)
    assert first.json()==second.json() and first.json()['linked_concern_id']==concern['_id']
    before=client.get('/api/v1/videos',headers=family['H']).json()
    wrong=client.post('/api/v1/videos',headers=family['P'],data=data|{'linked_concern_id':'a'*24},files=files)
    assert wrong.status_code==404
    assert client.get('/api/v1/videos',headers=family['H']).json()==before
    with SessionLocal() as db:
        row=db.get(models.Video,first.json()['_id']);path=Path(row.storage_key)
        assert path.is_file()
    assert client.delete('/api/v1/videos/'+first.json()['_id'],headers=family['P']).status_code==200
    assert path.exists() # DB intent committed before deleting bytes.
    with SessionLocal() as db:job_id=db.query(models.Job.id).filter_by(dedupe_key='video-delete:'+first.json()['_id']).scalar()
    assert asyncio.run(jobs.run_once(job_id)) and not path.exists()

def test_upload_commit_failure_removes_bytes_and_rolls_back_row(client,family,monkeypatch):
    import app.operations as operations
    with SessionLocal() as db:before=db.query(models.Video).count()
    from app.config import get_settings
    folder=Path(get_settings().upload_dir)/'videos'
    files_before=set(folder.glob('*'))
    def fail(*args,**kwargs):raise AppError(503,'DATABASE_UNAVAILABLE','Try again',retryable=True)
    monkeypatch.setattr(operations,'commit_result',fail)
    r=client.post('/api/v1/videos',headers=family['T'],data={'title':'Failure','child_id':family['child']['_id']},files={'video':('fail.mp4',b'\x00\x00\x00\x18ftypisom'+b'\x00'*40,'video/mp4')})
    assert r.status_code==503
    with SessionLocal() as db:assert db.query(models.Video).count()==before
    assert set(folder.glob('*'))==files_before

def test_job_claim_lease_recovery_and_transaction_rollback(client):
    with SessionLocal() as db:
        jobs.enqueue(db,'email',{'center_id':'fake'},'rolled-back-intent');db.rollback()
        assert db.query(models.Job).filter_by(dedupe_key='rolled-back-intent').count()==0
        jobs.enqueue(db,'email',{'center_id':'fake'},'leased-intent');db.commit()
        ident=db.query(models.Job.id).filter_by(dedupe_key='leased-intent').scalar()
    first=jobs.claim(ident); assert first and jobs.claim(ident) is None
    with SessionLocal() as db:
        row=db.get(models.Job,ident);row.lease_until=datetime.now(timezone.utc)-timedelta(seconds=1);db.commit()
    recovered=jobs.claim(ident); assert recovered and recovered['owner']!=first['owner']
    jobs.finish(first)
    with SessionLocal() as db:assert db.get(models.Job,ident).status=='processing'
    jobs.finish(recovered)
    with SessionLocal() as db:assert db.get(models.Job,ident).status=='done'

def test_false_email_delivery_is_retried_and_exhaustion_is_visible(client,family,monkeypatch):
    from app.services import mail
    monkeypatch.setattr(mail,'send_center_email',lambda *args:False)
    session=client.post('/api/v1/sessions',headers=family['T'],json=session_body(family))
    assert session.status_code==201,session.text
    with SessionLocal() as db:
        notice=db.query(models.Job).filter_by(kind='email').filter(models.Job.dedupe_key.like('scheduled:'+session.json()['_id']+':%')).one()
        jobs.enqueue(db,'email',json.loads(decrypt_secret(notice.payload_encrypted)),'mail-failure-'+family['center']['id']);db.commit()
        row=db.query(models.Job).filter_by(dedupe_key='mail-failure-'+family['center']['id']).one();ident=row.id
    asyncio.run(jobs.run_once(ident))
    with SessionLocal() as db:
        row=db.get(models.Job,ident);assert row.status=='pending' and row.error_code=='EMAIL_DELIVERY_FAILED'
        row.attempts=4;row.available_at=datetime.now(timezone.utc)-timedelta(seconds=1);db.commit()
    asyncio.run(jobs.run_once(ident))
    with SessionLocal() as db:assert db.get(models.Job,ident).status=='failed'

def test_calendar_saved_intent_latest_state_and_failed_sync(client,family,monkeypatch,calendar_remote):
    from app.services import google_calendar as google
    with SessionLocal() as db:
        p=db.get(models.CenterProfile,family['center']['id']);p.google_refresh_token_encrypted=encrypt_secret('synthetic');db.commit()
    created=client.post('/api/v1/sessions',headers=family['T'],json=session_body(family,'online'))
    assert created.status_code==201 and created.json()['calendar_sync_status']=='pending'
    sid=created.json()['_id']
    updated=client.patch('/api/v1/sessions/'+sid,headers=family['T'],json={'scheduled_at':'2036-04-01T12:00:00Z'})
    assert updated.status_code==200
    calls=[]
    monkeypatch.setattr(google,'create_event',lambda *args,**kwargs:calls.append(kwargs) or {'id':kwargs['event_id']})
    monkeypatch.setattr(google,'update_event',lambda *args,**kwargs:{'hangoutLink':'https://meet.google.com/synthetic'})
    with SessionLocal() as db:ident=db.query(models.Job.id).filter_by(dedupe_key='calendar:'+sid).scalar()
    asyncio.run(jobs.run_once(ident))
    assert len(calls)==1 and calls[0]['event_id']=='ns'+sid and calls[0]['start'].hour==12
    with SessionLocal() as db:
        s=db.get(models.Session,sid);assert s.calendar_sync_status=='synced' and s.meeting_link
    client.patch('/api/v1/sessions/'+sid,headers=family['T'],json={'scheduled_at':'2036-04-01T13:00:00Z'})
    def failure(*a,**kw):raise AppError(502,'GOOGLE_UNAVAILABLE','Retry',retryable=True)
    monkeypatch.setattr(google,'get_event',failure)
    with SessionLocal() as db:
        row=db.get(models.Job,ident);row.attempts=4;db.commit()
    asyncio.run(jobs.run_once(ident))
    with SessionLocal() as db:assert db.get(models.Session,sid).calendar_sync_status=='failed'

def test_notes_contract_preserves_nested_object_and_rejects_unknown_fields(client,family):
    made=client.post('/api/v1/sessions',headers=family['T'],json=session_body(family)).json();sid=made['_id']
    with SessionLocal() as db:
        session=db.get(models.Session,sid);session.scheduled_at=datetime.now(timezone.utc)-timedelta(minutes=5);db.commit()
    url='/api/v1/session-notes/'+sid+'/notes'
    for body in [{'attention_score':11},{'behavior_score':True},{'private_admin_field':'bad'},{'activities':['x'*1001]}]:
        assert client.post(url,headers=family['T'],json=body).status_code==422
    written=client.post(url,headers=family['T'],json={'notes':'Summary','attention_score':7})
    assert written.status_code==200 and written.json()['data']['notes']['notes']=='Summary'
    edited=client.patch(url,headers=family['T'],json={'homework':'Practice'})
    assert edited.json()['data']['notes']['notes']=='Summary'

def test_list_pages_have_no_gaps_and_invalid_limits_rejected(client,family):
    with SessionLocal() as db:
        now=datetime.now(timezone.utc)
        db.add_all([models.Notification(center_id=family['center']['id'],user_id=family['parent']['_id'],type='general',title=str(i),body='Synthetic',created_at=now) for i in range(205)]);db.commit()
    ids=[];offset=0
    while True:
        r=client.get('/api/v1/notifications',headers=family['P'],params={'limit':100,'offset':offset})
        assert r.status_code==200 and len(r.json())<=100
        ids.extend(x['_id'] for x in r.json())
        if 'x-next-offset' not in r.headers:break
        offset=int(r.headers['x-next-offset'])
    assert len(ids)==len(set(ids))==205
    assert client.get('/api/v1/notifications',headers=family['P'],params={'limit':201}).status_code==422

def test_child_serialization_query_count_is_bounded(client,family):
    from app.serializers import children_dict
    with SessionLocal() as db:
        original=db.get(models.Child,family['child']['_id'])
        for i in range(8):
            c=models.Child(center_id=original.center_id,parent_id=original.parent_id,name='Batch'+str(i),dob=original.dob,gender='boy');db.add(c);db.flush()
            db.add(models.ChildTherapist(child_id=c.id,therapist_id=family['therapist']['_id'],therapy_type='speech'))
        db.commit();children=db.query(models.Child).filter_by(center_id=original.center_id).all()
        queries=[]
        def capture(*args):queries.append(args[2])
        event.listen(engine,'before_cursor_execute',capture)
        try:result=children_dict(db,children)
        finally:event.remove(engine,'before_cursor_execute',capture)
        assert len(result)==9 and len(queries)<=3

def test_full_therapist_wizard_contract_remains_compatible(client,family):
    from test_backend import _counter
    n=next(_counter)
    payload={'name':'Wizard therapist','phone':f'+91987900{n:04d}','password':'strongpass123','dob':'1990-01-01T00:00:00Z','gender':'male','qualification':'MOT','years_experience':4,'certifications':['MOT'],'workplace_type':'clinic','organization_name':'Clinic','conditions_handled':['asd'],'therapy_methods':['play'],'age_groups':['children'],'available_days':[1,3],'session_modes':['offline'],'session_duration':45,'identity_proof_type':'aadhar','available_slots':[{'day':1,'from_time':'09:00','to_time':'10:00'}]}
    r=client.post('/api/v1/users/therapists',headers=family['H'],json=payload)
    assert r.status_code==201,r.text
    assert r.json()['profile']['available_slots']==payload['available_slots']
    r=client.post('/api/v1/users/therapists',headers=family['H'],json=payload|{'available_slots':[{'day':1,'from_time':'10:00','to_time':'09:00'}],'phone':f'+91987800{n:04d}'})
    assert r.status_code==422

def test_orphan_file_is_recovered_and_referenced_upload_is_preserved(client,family):
    from app.services.storage import save_upload, SAFE_VIDEO
    from starlette.datastructures import UploadFile, Headers
    from io import BytesIO
    file=UploadFile(BytesIO(b'\x00\x00\x00\x18ftypisom'+b'\x00'*40),filename='synthetic.mp4',headers=Headers({'content-type':'video/mp4'}))
    path,url=asyncio.run(save_upload(file,category='videos',allowed=SAFE_VIDEO))
    with SessionLocal() as db:
        row=db.query(models.Job).filter_by(dedupe_key='orphan:'+Path(path).name).one();ident=row.id
        row.available_at=datetime.now(timezone.utc)-timedelta(seconds=1);db.commit()
    # Simulates a crash after the bytes were written, before any video commit.
    assert asyncio.run(jobs.run_once(ident)) and not Path(path).exists()
    Path(path).write_bytes(b'synthetic')
    with SessionLocal() as db:
        v=models.Video(center_id=family['center']['id'],child_id=family['child']['_id'],uploaded_by=family['therapist']['_id'],uploaded_by_role='therapist',title='Committed reference',url=url,storage_key=path)
        db.add(v);db.commit()
    jobs._sync_dispatch('file_orphan',{'path':path,'url':url})
    assert Path(path).exists()

def test_stale_calendar_side_effect_forces_reconciliation(client,family,monkeypatch,calendar_remote):
    from app.services import google_calendar as google
    import json
    with SessionLocal() as db:
        p=db.get(models.CenterProfile,family['center']['id']);p.google_refresh_token_encrypted=encrypt_secret('synthetic');db.commit()
    r=client.post('/api/v1/sessions',headers=family['T'],json=session_body(family,'online'));sid=r.json()['_id']
    monkeypatch.setattr(google,'create_event',lambda *a,**kw:{'id':kw['event_id']})
    def new_edit_during_call(*a,**kw):
        with SessionLocal() as db:
            s=db.get(models.Session,sid);s.calendar_version=2;s.scheduled_at=s.scheduled_at+timedelta(hours=1)
            row=db.query(models.Job).filter_by(dedupe_key='calendar:'+sid).one()
            # Another worker finished a newer edit while this provider call ran.
            row.status='done';row.owner=None;row.lease_until=None
            row.payload_encrypted=encrypt_secret(json.dumps({'session_id':sid,'version':2}));db.commit()
        return {'hangoutLink':'https://meet.google.com/synthetic'}
    monkeypatch.setattr(google,'update_event',new_edit_during_call)
    jobs._calendar(calendar_payload(sid,1))
    with SessionLocal() as db:
        row=db.query(models.Job).filter_by(dedupe_key='calendar:'+sid).one();ident=row.id
        assert row.status=='pending' and json.loads(decrypt_secret(row.payload_encrypted))['version']==db.get(models.Session,sid).calendar_version==3
        assert db.get(models.Session,sid).calendar_sync_status=='pending'
    monkeypatch.setattr(google,'update_event',lambda *a,**kw:{'hangoutLink':'https://meet.google.com/current'})
    asyncio.run(jobs.run_once(ident))
    with SessionLocal() as db:assert db.get(models.Session,sid).calendar_sync_status=='synced'
