from dataclasses import replace
import asyncio
from datetime import datetime,timezone
import hashlib
import json
from types import SimpleNamespace
import pytest
from app import models
from app.db import SessionLocal
from app.config import get_settings
from app.errors import AppError
from app.security import encrypt_secret
from app.services import rag,media_scan,jobs,ai_context,provider_http
from app.services.delivery_access import realtime_data
from app.services.provider_boundary import ProviderGuard,release_read
from test_backend import bootstrap,home_payload,admin_headers,_counter


@pytest.fixture
def family(client):return bootstrap(client,'Foundation proof')


def test_realtime_and_notification_reads_deny_revoked_child_access(client,family):
    cid=family['child']['_id'];uid=family['parent']['_id']
    with SessionLocal() as db:
        db.add(models.Notification(center_id=family['center']['id'],user_id=uid,type='care',
            title='PRIVATE-CARE-NOTICE',body='private',data={'child_id':cid}));db.commit()
    assert 'PRIVATE-CARE-NOTICE' in client.get('/api/v1/notifications',headers=family['P']).text
    assert realtime_data(uid,'sessionUpdated',{'childId':cid}) is not None
    with SessionLocal() as db:
        child=db.get(models.Child,cid);child.deleted_at=datetime.now(timezone.utc);db.commit()
    assert realtime_data(uid,'sessionUpdated',{'childId':cid}) is None
    assert realtime_data(uid,'dataChanged',{'childId':cid,'resource':'access'})=={'resource':'access','resync_required':True}
    assert 'PRIVATE-CARE-NOTICE' not in client.get('/api/v1/notifications',headers=family['P']).text


def test_withdrawn_or_wrong_generation_knowledge_cannot_enter_context(client,family):
    dimensions=rag.settings.gemini_embedding_dimensions
    class Embedder:
        def embed(self,*args):return [1.0]+[0.0]*(dimensions-1)
    with SessionLocal() as db:
        doc=rag.ingest(db,center_id=family['center']['id'],uploaded_by=family['center']['id'],
            title='Approved guidance',content='Synthetic caregiver routine guidance.',
            metadata={'audience':'parent','category':'general'},embedder=Embedder())
        assert rag.retrieve(db,center_id=family['center']['id'],query='routine',embedder=Embedder(),audience='parent')
        guard=ProviderGuard.capture(db,db.get(models.User,family['therapist']['_id']),db.get(models.Child,family['child']['_id']))
        ident=doc.id;release_read(db)
        with SessionLocal() as writer:
            row=writer.get(models.KnowledgeDocument,ident);row.metadata_json={**row.metadata_json,'approval_status':'withdrawn'};writer.commit()
        with pytest.raises(AppError) as error:guard.revalidate(db)
        assert error.value.code=='AI_CONTEXT_CHANGED'
        db.rollback()
        assert rag.retrieve(db,center_id=family['center']['id'],query='routine',embedder=Embedder(),audience='parent')==[]


@pytest.mark.parametrize('component',[float('nan'),float('inf'),True,'1'])
def test_invalid_embedding_components_are_rejected(component):
    vector=[0.0]*rag.settings.gemini_embedding_dimensions;vector[0]=component
    with pytest.raises(AppError) as error:rag._validate_embedding(vector)
    assert error.value.code=='EMBEDDING_INVALID'


def test_media_registry_records_exact_bytes_and_linked_actor(client,family):
    content=b'\xff\xd8\xff'+b'synthetic photo bytes'
    response=client.post('/api/v1/users/me/photo',headers=family['T'],
        files={'photo':('photo.jpg',content,'image/jpeg')})
    assert response.status_code==200,response.text
    with SessionLocal() as db:
        asset=db.query(models.MediaAsset).filter_by(url=response.json()['photo_url']).one()
        assert asset.sha256==hashlib.sha256(content).hexdigest() and asset.size_bytes==len(content)
        assert asset.state=='linked' and asset.owner_id==family['therapist']['_id']
        assert asset.scan_state=='not_scanned'


@pytest.mark.parametrize('reply,code',[(b'stream: OK\0',None),(b'stream: Synthetic FOUND\0','UNSAFE_MEDIA'),
    (b'INSTREAM size limit exceeded ERROR\0','SCANNER_UNAVAILABLE'),(b'unknown\0','SCANNER_UNAVAILABLE')])
def test_scan_protocol_only_accepts_explicit_clean_verdict(tmp_path,monkeypatch,reply,code):
    path=tmp_path/'file';path.write_bytes(b'synthetic bytes')
    settings=replace(get_settings(),environment='production',clamav_host='scanner.internal')
    monkeypatch.setattr(media_scan,'get_settings',lambda:settings)
    sent=[]
    class Connection:
        def __enter__(self):return self
        def __exit__(self,*args):pass
        def settimeout(self,value):pass
        def sendall(self,value):sent.append(value)
        def recv(self,size):return reply
    monkeypatch.setattr(media_scan,'_connection',lambda settings:Connection())
    if code:
        with pytest.raises(AppError) as error:media_scan.scan(path)
        assert error.value.code==code
    else:assert media_scan.scan(path)=='clean'
    assert sent[0]==b'zINSTREAM\0' and sent[-1]==b'\0\0\0\0'


def test_production_ai_and_media_are_disabled_until_acceptance(client,family,monkeypatch):
    settings=replace(get_settings(),environment='production',ai_clinical_tasks_enabled=False)
    monkeypatch.setattr(ai_context,'get_settings',lambda:settings)
    monkeypatch.setattr(media_scan,'get_settings',lambda:settings)
    with SessionLocal() as db:
        with pytest.raises(AppError) as error:
            ai_context.ai_child_context(db,db.get(models.User,family['therapist']['_id']),db.get(models.Child,family['child']['_id']),'diet')
        assert error.value.code=='AI_CLINICAL_ACCEPTANCE_REQUIRED'
    with pytest.raises(AppError) as error:media_scan.require_clean('photos','a'*32+'.jpg')
    assert error.value.code=='MEDIA_NOT_SCANNED'


def test_knowledge_has_an_independent_worker_lane(client,family):
    with SessionLocal() as db:
        jobs.enqueue(db,'knowledge',{'synthetic':True},'lane-isolation-proof');db.commit()
        ident=db.query(models.Job.id).filter_by(dedupe_key='lane-isolation-proof').scalar()
    assert jobs.claim(ident,lane='integrations') is None
    assert jobs.claim(ident,lane='realtime') is None
    claimed=jobs.claim(ident,lane='knowledge');assert claimed
    jobs.finish(claimed)


def test_operator_can_dispose_failure_without_reading_private_payload(client,family):
    with SessionLocal() as db:
        row=models.Job(kind='email',dedupe_key='operator-disposition-proof',status='failed',
            payload_encrypted=encrypt_secret('{"body":"PRIVATE-JOB-PAYLOAD"}'),error_code='EMAIL_DELIVERY_FAILED')
        db.add(row);db.commit();ident=row.id
    path='/api/v1/admin/jobs/'+ident+'/disposition'
    assert client.post(path,headers=family['H'],json={'action':'discard','reason':'Reviewed duplicate'}).status_code==403
    admin=admin_headers(client)
    listing=client.get('/api/v1/admin/jobs',headers=admin)
    assert listing.status_code==200 and 'PRIVATE-JOB-PAYLOAD' not in listing.text
    assert client.post(path,headers=admin,json={'action':'retry','reason':'Retry after review'}).status_code==409
    discarded=client.post(path,headers=admin,json={'action':'discard','reason':'Confirmed obsolete notice'})
    assert discarded.status_code==200 and discarded.json()['status']=='discarded'
    with SessionLocal() as db:
        assert db.query(models.AuditEvent).filter_by(target_id=ident,action='job.discard').count()==1


def test_used_invitation_is_never_returned_from_operation_replay(client,family):
    n=next(_counter);body={'name':'Invited guardian','phone':f'+91986500{n:04d}','email':f'invite{n}@example.test'}
    headers=family['H']|{'Idempotency-Key':'invite-replay-proof'}
    first=client.post('/api/v1/users/parents',headers=headers,json=body)
    assert first.status_code==201 and first.json()['invite_url']
    assert client.post('/api/v1/users/parents',headers=headers,json=body).status_code==201
    with SessionLocal() as db:
        invitation=db.query(models.Invitation).filter_by(user_id=first.json()['_id']).one()
        invitation.used_at=datetime.now(timezone.utc)
        notice=db.query(models.Job.id).filter_by(dedupe_key='invite-email:'+invitation.token_hash).scalar()
        db.commit()
    # Finish this obsolete synthetic notice so later priority tests do not
    # inherit an unrelated account-mail candidate from this fixture.
    assert asyncio.run(jobs.run_once(notice))
    denied=client.post('/api/v1/users/parents',headers=headers,json=body)
    assert denied.status_code==403 and 'invite_url' not in denied.text


@pytest.mark.parametrize('kind',['child','registration'])
def test_slow_profile_upload_releases_pool_and_rechecks_session(client,family,monkeypatch,kind):
    from app.services import storage
    from app.db import engine
    original=storage.save_upload_sync
    def upload(*args,**kwargs):
        assert engine.pool.checkedout()==0
        result=original(*args,**kwargs)
        with SessionLocal() as db:
            for row in db.query(models.RefreshSession).filter_by(user_id=family['center']['id']):row.revoked_at=datetime.now(timezone.utc)
            db.commit()
        return result
    monkeypatch.setattr(storage,'save_upload_sync',upload)
    if kind=='child':
        path='/api/v1/children/'+family['child']['_id']+'/photo';field='photo'
    else:path='/api/v1/centre/registration-doc';field='document'
    response=client.post(path,headers=family['H'],files={field:('proof.jpg',b'\xff\xd8\xffsynthetic','image/jpeg')})
    assert response.status_code==401,response.text


def test_legacy_backfill_is_explicit_bounded_and_does_not_invent_consent(client,family):
    from scripts.backfill_foundation import run_batch
    cid=family['child']['_id']
    with SessionLocal() as db:
        child=db.get(models.Child,cid);child.birth_date=None;child.intake_schema_versions={};db.commit()
        before=db.query(models.ConsentEvent).filter_by(child_id=cid).count()
        preview=run_batch(db,batch_size=500,derive_utc_birth_date=True)
        assert preview['applied'] is False and db.get(models.Child,cid).birth_date is None
        run_batch(db,batch_size=500,derive_utc_birth_date=True,apply=True)
        assert db.get(models.Child,cid).birth_date is not None
        assert db.get(models.Child,cid).intake_schema_versions=={}
        assert db.query(models.ConsentEvent).filter_by(child_id=cid).count()==before


def test_revoked_token_cannot_reserve_or_feed_upload_spool(client,family):
    from app.body_limit import BodyLimitMiddleware
    with SessionLocal() as db:
        for row in db.query(models.RefreshSession).filter_by(user_id=family['parent']['_id']):row.revoked_at=datetime.now(timezone.utc)
        db.commit()
    messages=[]
    async def downstream(*args):raise AssertionError('Revoked upload must not enter handler')
    async def receive():raise AssertionError('Revoked upload body must not be read')
    async def send(message):messages.append(message)
    limiter=BodyLimitMiddleware(downstream,1024)
    scope={'type':'http','method':'POST','path':'/api/v1/videos','scheme':'http','query_string':b'',
           'server':('testserver',80),'headers':[(b'content-type',b'multipart/form-data; boundary=synthetic'),
            (b'authorization',family['P']['Authorization'].encode())]}
    asyncio.run(limiter(scope,receive,send))
    assert messages[0]['status']==401 and limiter.active==0


def test_reconciliation_reports_corruption_without_repairing_it(client,family):
    from scripts.audit_invariants import audit
    from sqlalchemy import insert,delete
    other=bootstrap(client,'Invariant foreign centre')
    ident=models.new_id()
    with SessionLocal() as db:
        db.execute(insert(models.Alert).values(id=ident,center_id=other['center']['id'],child_id=family['child']['_id'],
            raised_by=other['therapist']['_id'],type='care',description='Synthetic mismatch',severity='low',source='staff'))
        db.commit()
        report=audit(db)
        assert report['checks']['alerts.child_centre_mismatch']>=1 and report['read_only'] is True
        assert db.get(models.Alert,ident).center_id==other['center']['id']
        db.execute(delete(models.Alert).where(models.Alert.id==ident));db.commit()


def test_unconfigured_production_scanning_disables_uploads_without_poisoning_core_health(client,family,monkeypatch,tmp_path):
    import app.config as config
    from app.body_limit import BodyLimitMiddleware
    settings=replace(get_settings(),environment='production',clamav_host='')
    assert media_scan.check_ready(settings)=='disabled_unconfigured'
    monkeypatch.setattr(config,'get_settings',lambda:settings)
    messages=[]
    async def forbidden(*args):raise AssertionError('Disabled upload must not read or dispatch a body')
    async def send(message):messages.append(message)
    scope={'type':'http','method':'POST','path':'/api/v1/videos','scheme':'http','query_string':b'',
           'server':('testserver',80),'headers':[(b'content-type',b'multipart/form-data; boundary=synthetic'),
            (b'authorization',family['P']['Authorization'].encode())]}
    limiter=BodyLimitMiddleware(forbidden,1024)
    asyncio.run(limiter(scope,forbidden,send))
    assert messages[0]['status']==503 and limiter.active==0


def test_guardian_change_revokes_grants_before_history_snapshot(client,family):
    from app.security import decrypt_secret
    cid=family['child']['_id']
    assert client.put('/api/v1/children/'+cid+'/ai-consent',headers=family['P'],json={'granted':True,'providers':['gemini']}).status_code==200
    n=next(_counter)
    replacement=client.post('/api/v1/users/parents',headers=family['H'],json={'name':'New guardian',
        'phone':f'+91986400{n:04d}','password':'strongpass123'})
    assert replacement.status_code==201
    changed=client.patch('/api/v1/children/'+cid,headers=family['H'],json={'parent_id':replacement.json()['_id']})
    assert changed.status_code==200
    assert changed.json()['consent_record']['allow_external_ai'] is False
    with SessionLocal() as db:
        revision=db.query(models.ClinicalRevision).filter_by(resource='children',resource_id=cid).order_by(models.ClinicalRevision.created_at.desc()).first()
        snapshot=json.loads(decrypt_secret(revision.snapshot_encrypted))
        assert snapshot['record']['consent_record']['allow_external_ai'] is False
        event=db.query(models.ConsentEvent).filter_by(child_id=cid).order_by(models.ConsentEvent.recorded_at.desc()).first()
        assert event.decision=='revoked' and event.authority=='guardian_change_revocation' and event.effective_at is not None
    assert client.put('/api/v1/children/'+cid+'/ai-consent',headers=family['P'],json={'granted':True,'providers':['gemini']}).status_code==403
