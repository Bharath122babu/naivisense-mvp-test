from calendar_fixtures import calendar_payload
"""Provider-free regression proof for scoped retrieval and durable integrations."""
from dataclasses import replace
from datetime import datetime, timedelta, timezone
from types import SimpleNamespace

import httpx
import pytest

from app import models
from app.db import SessionLocal
from app.errors import AppError
from app.security import encrypt_secret
from app.services import ai_context, google_calendar, jobs, rag, readiness, storage
from test_backend import bootstrap, home_payload


@pytest.fixture
def family(client):
    return bootstrap(client, 'Integration fixes')


def test_category_limits_candidates_before_similarity_ranking(client, family, monkeypatch):
    dimensions=rag.settings.gemini_embedding_dimensions
    class Embedder:
        def embed(self, text):return [1.0]+[0.0]*(dimensions-1)
    with SessionLocal() as db:
        # Higher-scoring unrelated guidance must not crowd out the requested type.
        for category,content,vector in (
            ('diet_guideline','unrelated highest rank',[1.0]+[0.0]*(dimensions-1)),
            ('home_activity','matching home guidance',[0.8,0.6]+[0.0]*(dimensions-2)),
            ('general','general guidance',[0.7,0.7]+[0.0]*(dimensions-2))):
            lineage={'category':category,'audience':'clinical','approval_status':'published',
                'embedding_model':rag.settings.gemini_embedding_model,'embedding_dimensions':dimensions,'generation':'fixture-'+category}
            doc=models.KnowledgeDocument(center_id=family['center']['id'],uploaded_by=family['center']['id'],title=content,metadata_json=lineage)
            db.add(doc);db.flush()
            chunk=models.KnowledgeChunk(document_id=doc.id,center_id=family['center']['id'],chunk_index=0,
                content=content,embedding_json=vector,metadata_json=lineage)
            db.add(chunk);db.flush()
            if db.bind.dialect.name=='postgresql':
                from sqlalchemy import text
                db.execute(text('UPDATE knowledge_chunks SET embedding=CAST(:value AS vector) WHERE id=:id'),
                    {'value':rag._vector_literal(vector),'id':chunk.id})
        db.commit()
        hits=rag.retrieve(db,center_id=family['center']['id'],query='routine',top_k=1,
            category='home_activity',embedder=Embedder())
        assert [hit['content'] for hit in hits]==['matching home guidance']
        assert rag.retrieve(db,center_id=family['center']['id'],query='routine',category='home_activity',
            audience='parent',embedder=Embedder())==[]
    monkeypatch.setattr(rag.GeminiClient,'embed',lambda self,text:Embedder().embed(text))
    response=client.get('/api/v1/rag/chunks',headers=family['H'],params={'q':'routine','category':'home_activity','limit':1})
    assert response.status_code==200,response.text
    assert response.json()['chunks'][0]['content']=='matching home guidance'


def test_clinical_context_restores_scoped_records_without_parent_disclosure(client,family):
    now=datetime.now(timezone.utc);cid=family['child']['_id'];center=family['center']['id'];tid=family['therapist']['_id']
    with SessionLocal() as db:
        child=db.get(models.Child,cid)
        child.medical={'birth_history':'premature','current_medications':['recorded medicine'],
            'private_contact':'do-not-send'}
        db.add(models.Alert(center_id=center,child_id=cid,raised_by=tid,type='care',description='CLINICAL-ALERT',severity='high',source='staff'))
        db.add(models.Concern(center_id=center,child_id=cid,created_by=tid,created_by_role='therapist',category='care',description='CLINICAL-CONCERN'))
        for status in ('draft','published'):
            db.add(models.Review(center_id=center,child_id=cid,created_by=tid,review_type='monthly',
                period_start=now-timedelta(days=30),period_end=now,text_observations='REVIEW-'+status,status=status))
        db.add(models.Attendance(center_id=center,child_id=cid,date=now,status='late',marked_by=tid,source='manual',notes='CLINICAL-ATTENDANCE'))
        db.commit()
        staff=db.get(models.User,tid);parent=db.get(models.User,family['parent']['_id'])
        context=ai_context.ai_child_context(db,staff,child,'home')
        assert context['medical_history']['birth_history']=='premature'
        assert 'private_contact' not in context['medical_history']
        records=context['care_records']
        assert records['alerts'][0]['description']=='CLINICAL-ALERT'
        assert records['concerns'][0]['description']=='CLINICAL-CONCERN'
        assert [row['text_observations'] for row in records['published_reviews']]==['REVIEW-published']
        assert records['attendance'][0]['status']=='late'
        caregiver=ai_context.chat_child_context(db,parent,child)
        assert 'medical_history' not in caregiver
        assert not {'alerts','concerns','published_reviews','attendance'} & caregiver['care_records'].keys()
        assert 'CLINICAL-' not in str(caregiver) and 'REVIEW-' not in str(caregiver)


def _scheduled(family):
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        db.get(models.CenterProfile,family['center']['id']).google_refresh_token_encrypted=encrypt_secret('synthetic')
        db.get(models.User,family['therapist']['_id']).email=family['therapist']['_id']+'@integration.example.test'
        row=models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],
            therapist_id=family['therapist']['_id'],type='speech',mode='online',status='scheduled',
            scheduled_at=now+timedelta(days=1),end_at=now+timedelta(days=1,minutes=45),
            calendar_version=1,calendar_sync_status='pending')
        db.add(row);db.commit();return row.id


def test_calendar_worker_resolves_live_attendees_without_holding_read_transaction(client,family,monkeypatch,calendar_remote):
    sid=_scheduled(family);calls=[]
    def create(db,*args,**kwargs):
        assert not db.in_transaction()
        calls.append(kwargs['attendees']);return {'id':kwargs['event_id']}
    def update(db,cid,event_id,body,**kwargs):
        assert not db.in_transaction()
        calls.append([row['email'] for row in body['attendees']])
        return {'hangoutLink':'https://meet.google.com/synthetic-test-link'}
    monkeypatch.setattr(google_calendar,'create_event',create)
    monkeypatch.setattr(google_calendar,'update_event',update)
    jobs._calendar(calendar_payload(sid,1))
    expected=sorted([family['parent']['email'],family['therapist']['_id']+'@integration.example.test'])
    assert calls==[expected,expected]
    with SessionLocal() as db:
        db.query(models.ChildTherapist).filter_by(child_id=family['child']['_id']).delete()
        row=db.get(models.Session,sid);row.calendar_version=2;row.calendar_sync_status='pending';db.commit()
    calls.clear();jobs._calendar(calendar_payload(sid,2))
    assert calls==[[family['parent']['email']]]


def test_google_mutations_request_attendee_notifications(client,family,monkeypatch):
    calls=[]
    class Provider:
        def __enter__(self):return self
        def __exit__(self,*args):pass
        def request(self,method,url,**kwargs):
            calls.append((method.lower(),kwargs));return httpx.Response(204) if method=='DELETE' else httpx.Response(200,json={'id':'synthetic'})
        def post(self,url,**kwargs):calls.append(('post',kwargs));return httpx.Response(200,json={'id':'synthetic'})
        def patch(self,url,**kwargs):calls.append(('patch',kwargs));return httpx.Response(200,json={'id':'synthetic'})
        def delete(self,url,**kwargs):calls.append(('delete',kwargs));return httpx.Response(204)
    monkeypatch.setattr(google_calendar.httpx,'Client',lambda **kwargs:Provider())
    def access(profile,connection=None):
        from sqlalchemy.orm import object_session
        from app.services.provider_boundary import release_read
        release_read(object_session(profile));return 'synthetic-access'
    monkeypatch.setattr(google_calendar,'_access_token',access)
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        db.get(models.CenterProfile,family['center']['id']).google_refresh_token_encrypted=encrypt_secret('synthetic-refresh');db.commit()
        google_calendar.create_event(db,family['center']['id'],summary='Therapy',start=now,end=now+timedelta(minutes=45),attendees=['parent@example.test'])
        google_calendar.update_event(db,family['center']['id'],'synthetic',{'summary':'Updated'})
        google_calendar.delete_event(db,family['center']['id'],'synthetic')
    assert [call[0] for call in calls]==['post','patch','delete']
    assert all(call[1]['params']['sendUpdates']=='all' for call in calls)


@pytest.mark.parametrize('kind',['file_orphan','file_delete'])
def test_cleanup_preserves_attached_evidence_and_removes_unreferenced_file(client,family,kind):
    plan=client.post('/api/v1/home-plans',headers=family['T'],json=home_payload(family['child']['_id'])).json()
    key=models.new_id()+'.png';path=storage.media_path('evidence',key)
    path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(b'\x89PNG\r\n\x1a\nprivate-care-evidence')
    url='/api/v1/media/evidence/'+key
    with SessionLocal() as db:
        log=models.HomeTaskLog(center_id=family['center']['id'],child_id=family['child']['_id'],home_plan_id=plan['_id'],
            task_id='t1',logged_by=family['parent']['_id'],evidence_url=url)
        db.add(log);db.commit();lid=log.id
    payload={'path':str(path),'url':url}
    jobs._sync_dispatch(kind,payload)
    assert path.is_file()
    with SessionLocal() as db:
        db.get(models.HomeTaskLog,lid).evidence_url=None;db.commit()
    jobs._sync_dispatch(kind,payload)
    assert not path.exists()


@pytest.mark.parametrize('dead',['job_worker','realtime_worker','knowledge_worker'])
def test_readiness_rejects_either_dead_worker(dead):
    state=SimpleNamespace(job_worker=SimpleNamespace(done=lambda:False),realtime_worker=SimpleNamespace(done=lambda:False),knowledge_worker=SimpleNamespace(done=lambda:False))
    setattr(state,dead,SimpleNamespace(done=lambda:True))
    with pytest.raises(AppError) as error:
        readiness.check_delivery(SimpleNamespace(state=state),SimpleNamespace(jobs_enabled=True))
    assert error.value.code=='JOB_WORKER_UNAVAILABLE'


@pytest.mark.parametrize(('mime','head'),[
    ('image/webp',b'RIFF'+bytes(4)+b'WEBPVP8 '+bytes(8)),
    ('video/x-msvideo',b'RIFF'+bytes(4)+b'AVI '+bytes(8))])
def test_legacy_media_types_require_their_own_magic_bytes(mime,head):
    assert storage._signature_matches(mime,head)
    assert not storage._signature_matches(mime,b'not-an-image-or-video')
    other='image/webp' if mime=='video/x-msvideo' else 'video/x-msvideo'
    assert not storage._signature_matches(other,head)


def test_calendar_requeues_changed_audience_instead_of_marking_stale_guests_synced(client,family,monkeypatch,calendar_remote):
    sid=_scheduled(family);calls=[]
    def create(db,*args,**kwargs):return {'id':kwargs['event_id']}
    def update(db,cid,event_id,body,**kwargs):
        calls.append(body['attendees'])
        if len(calls)==1:
            with SessionLocal() as other:
                other.get(models.User,family['parent']['_id']).email=family['parent']['_id']+'@current-family.example.test'
                other.commit()
        return {'hangoutLink':'https://meet.google.com/synthetic-test-link'}
    monkeypatch.setattr(google_calendar,'create_event',create)
    monkeypatch.setattr(google_calendar,'update_event',update)
    jobs._calendar(calendar_payload(sid,1))
    with SessionLocal() as db:
        session=db.get(models.Session,sid)
        assert session.calendar_version==2 and session.calendar_sync_status=='pending'
        queued=db.query(models.Job).filter_by(dedupe_key='calendar:'+sid).one()
        from app.security import decrypt_secret
        import json
        assert json.loads(decrypt_secret(queued.payload_encrypted))==calendar_payload(sid,2)
    jobs._calendar(calendar_payload(sid,2))
    assert {'email':family['parent']['_id']+'@current-family.example.test'} in calls[-1]
    assert {'email':family['parent']['email']} not in calls[-1]
    with SessionLocal() as db:assert db.get(models.Session,sid).calendar_sync_status=='synced'


def test_member_address_and_parent_access_changes_revise_calendar_intent(client,family):
    sid=_scheduled(family)
    parent=family['parent']['_id']
    response=client.patch('/api/v1/users/'+parent,headers=family['H'],
        json={'email':parent+'@changed.example.test'})
    assert response.status_code==200,response.text
    with SessionLocal() as db:
        assert db.get(models.Session,sid).calendar_version==2
    response=client.delete('/api/v1/users/'+parent,headers=family['H'])
    assert response.status_code==200,response.text
    with SessionLocal() as db:
        assert db.get(models.Session,sid).calendar_version==3
        assert parent+'@changed.example.test' not in jobs._calendar_audience(db,db.get(models.Session,sid))[2]
    response=client.post('/api/v1/users/'+parent+'/restore',headers=family['H'])
    assert response.status_code==200,response.text
    with SessionLocal() as db:
        assert db.get(models.Session,sid).calendar_version==4
        assert parent+'@changed.example.test' in jobs._calendar_audience(db,db.get(models.Session,sid))[2]


def _child_photo(family):
    key=models.new_id()+'.png';path=storage.media_path('photos',key)
    path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(b'\x89PNG\r\n\x1a\nprivate-photo')
    url='/api/v1/media/photos/'+key
    with SessionLocal() as db:
        db.get(models.Child,family['child']['_id']).photo_url=url;db.commit()
    return url


def test_signed_photo_rechecks_assignment_and_rejects_actor_tampering(client,family):
    _child_photo(family)
    response=client.get('/api/v1/children/'+family['child']['_id'],headers=family['T'])
    link=response.json()['photo_url_signed']
    assert 'actor=' in link and 'sid=' in link and 'Bearer' not in link
    assert client.get(link).status_code==200
    assert client.get(link.replace('actor='+family['therapist']['_id'],'actor='+family['parent']['_id'])).status_code==401
    with SessionLocal() as db:
        db.query(models.ChildTherapist).filter_by(child_id=family['child']['_id'],therapist_id=family['therapist']['_id']).delete()
        db.commit()
    assert client.get(link).status_code==403


def test_signed_photo_survives_refresh_rotation_then_revokes_on_logout(client,family):
    _child_photo(family)
    link=client.get('/api/v1/children/'+family['child']['_id'],headers=family['H']).json()['photo_url_signed']
    assert client.get(link).status_code==200
    refreshed=client.post('/api/v1/auth/refresh',json={'refreshToken':family['center']['refresh']})
    assert refreshed.status_code==200,refreshed.text
    assert client.get(link).status_code==200
    logout=client.post('/api/v1/auth/logout',headers={'Authorization':'Bearer '+refreshed.json()['accessToken']})
    assert logout.status_code==204,logout.text
    assert client.get(link).status_code==401


def test_signed_photo_rejects_password_change_and_old_unbound_capabilities(client,family):
    path=_child_photo(family)
    link=client.get('/api/v1/children/'+family['child']['_id'],headers=family['P']).json()['photo_url_signed']
    assert client.get(link).status_code==200
    with SessionLocal() as db:
        db.get(models.User,family['parent']['_id']).password_hash='changed-password-fingerprint';db.commit()
    assert client.get(link).status_code==401
    import hashlib,hmac,time
    from app.config import get_settings
    expires=int(time.time())+3600
    key=hashlib.sha256((get_settings().jwt_access_secret+'|media-capability-v1').encode()).digest()
    signature=hmac.new(key,f'{path}\n{expires}'.encode(),hashlib.sha256).hexdigest()
    assert client.get(f'{path}?expires={expires}&signature={signature}').status_code==401


def test_media_session_chain_rejects_cycles_and_allows_pending_head_own_proof(client,family):
    from app.services.media_links import signed_url,signed_actor,is_media_path
    from app.security import decode_token
    from urllib.parse import urlsplit,parse_qs
    sid=decode_token(family['H']['Authorization'].split()[1])['sid']
    path='/api/v1/media/documents/'+models.new_id()+'.pdf'
    assert is_media_path(path) and not is_media_path('/api/v1/media/photos/../credentials')
    assert signed_url(path) is None
    with SessionLocal() as db:
        db.info.update(actor_id=family['center']['id'],access_session_id=sid)
        profile=db.get(models.CenterProfile,family['center']['id']);profile.registration_doc_url=path;profile.status='pending';db.commit()
        link=signed_url(path,db=db);query=parse_qs(urlsplit(link).query)
        def resolve():return signed_actor(db,path,int(query['expires'][0]),query['signature'][0],query['actor'][0],query['sid'][0])
        assert resolve().id==family['center']['id']
        row=db.get(models.RefreshSession,sid);row.revoked_at=datetime.now(timezone.utc);row.replaced_by=sid;db.commit()
        with pytest.raises(AppError) as error:resolve()
        assert error.value.code=='MEDIA_SESSION_EXPIRED'
