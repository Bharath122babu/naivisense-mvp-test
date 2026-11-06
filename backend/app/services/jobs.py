"""Transactional outbox with recoverable leases and bounded delivery retries."""
import asyncio
import json
import secrets
from datetime import datetime, timedelta, timezone
from pathlib import Path
from sqlalchemy import update, or_, and_, case, delete
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from starlette.concurrency import run_in_threadpool
from .. import models
from ..db import SessionLocal
from ..security import encrypt_secret, decrypt_secret
from ..errors import AppError
from ..config import get_settings
from ..log_keeper import log_event

def enqueue(db,kind,payload,key):
    enqueue_many(db,[(kind,payload,key)])


def enqueue_many(db,entries):
    """Queue distinct outbox keys in bounded batches in the caller's transaction."""
    now=datetime.now(timezone.utc)
    insert=pg_insert if db.bind.dialect.name=='postgresql' else sqlite_insert
    groups={False:[],True:[]}
    for kind,payload,key in entries:
        encoded=encrypt_secret(json.dumps(payload,separators=(',',':')))
        coalesce=kind=='calendar' or (kind=='realtime' and payload.get('event')=='dataChanged')
        groups[coalesce].append(dict(id=models.new_id(),created_at=now,updated_at=now,
            kind=kind,dedupe_key=key,payload_encrypted=encoded,status='pending',attempts=0,available_at=now))
    # Calendar and generic refresh jobs represent the latest desired state. Updating a leased job
    # keeps its lease, so a second worker cannot run the same resource in parallel.
    for coalesce,rows in groups.items():
        rows.sort(key=lambda row:row['dedupe_key'])
        for offset in range(0,len(rows),64):
            statement=insert(models.Job).values(rows[offset:offset+64])
            if coalesce:
                statement=statement.on_conflict_do_update(index_elements=['dedupe_key'],set_={
                    'payload_encrypted':statement.excluded.payload_encrypted,
                    'updated_at':now,'available_at':now,'error_code':None,
                    'status':case((models.Job.status=='processing','processing'),else_='pending'),
                    'attempts':case((models.Job.status=='processing',models.Job.attempts),else_=0),
                })
            else:statement=statement.on_conflict_do_nothing(index_elements=['dedupe_key'])
            db.execute(statement)

def claim(job_id=None,lane=None):
    now=datetime.now(timezone.utc)
    owner=secrets.token_hex(16)
    with SessionLocal() as db:
        eligible=or_(and_(models.Job.status=='pending',models.Job.available_at<=now),and_(models.Job.status=='processing',models.Job.lease_until<now))
        query=db.query(models.Job.id).filter(eligible)
        if lane=='realtime':query=query.filter(models.Job.kind=='realtime')
        elif lane=='knowledge':query=query.filter(models.Job.kind=='knowledge')
        elif lane=='integrations':query=query.filter(models.Job.kind.notin_(['realtime','knowledge']))
        if job_id:query=query.filter(models.Job.id==job_id)
        priority=case((models.Job.kind=='account_email',0),(models.Job.kind=='calendar',1),else_=2)
        ident=query.order_by(priority,models.Job.available_at,models.Job.id).limit(1).scalar()
        if not ident:return None
        won=db.execute(update(models.Job).where(models.Job.id==ident,eligible).values(status='processing',owner=owner,lease_until=now+timedelta(minutes=2),attempts=models.Job.attempts+1)).rowcount
        db.commit()
        if not won:return None
        row=db.get(models.Job,ident)
        return {'id':ident,'owner':owner,'kind':row.kind,'encoded':row.payload_encrypted,'attempts':row.attempts}

def finish(job,error=None):
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        row=db.query(models.Job).filter_by(id=job['id'],owner=job['owner'],status='processing').with_for_update().first()
        if not row:return
        row.owner=None;row.lease_until=None
        if row.payload_encrypted!=job['encoded']:
            row.status='pending';row.attempts=0;row.available_at=now;row.error_code=None
        elif error:
            row.error_code=error.code if isinstance(error,AppError) else type(error).__name__
            row.status='failed' if row.attempts>=5 or isinstance(error,AppError) and not error.retryable else 'pending'
            backoff=min(3600,30*2**(row.attempts-1))
            provider_wait=(error.details or {}).get('retry_after') if isinstance(error,AppError) and isinstance(error.details,dict) else None
            if isinstance(provider_wait,int):backoff=max(backoff,min(3600,max(0,provider_wait)))
            row.available_at=now+timedelta(seconds=min(3600,backoff+secrets.randbelow(max(1,backoff//5))))
            log_event('JOB_DELIVERY_RETRY' if row.status=='pending' else 'JOB_DELIVERY_EXHAUSTED',error=error,component='jobs',job_kind=row.kind,attempt=row.attempts)
            if row.status=='failed':
                log_event('JOB_FAILED',error=error,component='jobs',job_kind=row.kind,attempt=row.attempts)
            if row.kind=='calendar' and row.status=='failed':
                payload=json.loads(decrypt_secret(row.payload_encrypted))
                db.execute(update(models.Session).where(models.Session.id==payload['session_id'],models.Session.calendar_version==payload['version']).values(calendar_sync_status='failed'))
        else:row.status='done';row.error_code=None
        db.commit()

def _calendar_audience(db, session):
    """Snapshot the current family and assigned clinician, not queued addresses."""
    child=db.get(models.Child,session.child_id)
    attendees=[];parent_id=None;assigned=False
    if child and child.deleted_at is None and child.center_id==session.center_id:
        parent_id=child.parent_id
        parent=db.get(models.User,parent_id)
        therapist=db.get(models.User,session.therapist_id)
        assigned=bool(db.query(models.ChildTherapist.id).filter_by(child_id=child.id,therapist_id=session.therapist_id).first())
        for actor,permitted in ((parent,parent is not None and parent.role=='parent'),
                                (therapist,assigned and therapist is not None and therapist.role in {'therapist','lead_therapist','dietician','clinical_psychologist'})):
            if permitted and actor.deleted_at is None and actor.center_id==session.center_id and actor.email:
                attendees.append(actor.email)
    return parent_id,assigned,tuple(sorted(set(attendees)))


def _calendar(payload, *, guard=None):
    from .google_calendar import create_event,update_event,delete_event
    from ..serializers import iso
    with SessionLocal() as db:
        session=db.get(models.Session,payload['session_id'])
        if not session or session.calendar_version!=payload['version']:return
        # A direct user deletion disables synchronization until a new intent.
        if session.calendar_sync_status=='disabled' and not session.calendar_event_id:return
        profile=db.get(models.CenterProfile,session.center_id)
        connection=profile.google_refresh_token_encrypted if profile else None
        version=session.calendar_version
        event_id=session.calendar_event_id or 'ns'+session.id
        audience=_calendar_audience(db,session)
        attendees=list(audience[2])
        from .provider_boundary import release_read
        release_read(db)
        if session.mode!='online' or session.status=='cancelled':
            if session.calendar_event_id:delete_event(db,session.center_id,event_id)
            values={'calendar_event_id':None,'meeting_link':None,'calendar_provider':None,'calendar_sync_status':'disabled'}
        else:
            event=create_event(db,session.center_id,event_id=event_id,summary=f'{session.type.replace("_"," ").title()} therapy',start=session.scheduled_at,end=session.end_at,description=f'NaiviSense session {session.id}',attendees=attendees,with_meet=True)
            # Deterministic insert can recover an existing event after a crash.
            # Patch always reconciles it to the current desired time/type.
            event=update_event(db,session.center_id,event_id,{'start':{'dateTime':iso(session.scheduled_at)},'end':{'dateTime':iso(session.end_at)},'summary':f'{session.type.replace("_"," ").title()} therapy','attendees':[{'email':email} for email in attendees]})
            link=event.get('hangoutLink') or next((x.get('uri') for x in event.get('conferenceData',{}).get('entryPoints',[]) if x.get('entryPointType')=='video'),None)
            if not link:raise AppError(502,'MEETING_LINK_PENDING','The meeting provider has not created the link yet',retryable=True)
            values={'calendar_event_id':event_id,'meeting_link':link,'calendar_provider':'google','calendar_sync_status':'synced'}
            values['calendar_synced_at']=datetime.now(timezone.utc)
        db.expire_all()
        if guard:guard.revalidate(db)
        current=db.get(models.CenterProfile,session.center_id)
        if session.mode=='online' and (not current or current.google_refresh_token_encrypted!=connection):
            raise AppError(409,'GOOGLE_CONNECTION_CHANGED','Calendar connection changed during synchronization',retryable=True)
        latest=db.get(models.Session,session.id,populate_existing=True)
        if latest and _calendar_audience(db,latest)!=audience:
            # Access may change during remote I/O even without a session edit.
            # Reconcile attendees again; never stamp that stale audience synced.
            latest=db.query(models.Session).filter_by(id=session.id).populate_existing().with_for_update().one_or_none()
            if not latest or latest.calendar_sync_status=='disabled' and not latest.calendar_event_id:return
            if latest.calendar_version==version:latest.calendar_version+=1
            latest.calendar_sync_status='pending'
            enqueue(db,'calendar',{'session_id':latest.id,'version':latest.calendar_version},'calendar:'+latest.id)
            db.commit()
            return
        changed=db.execute(update(models.Session).where(models.Session.id==session.id,models.Session.calendar_version==version).values(**values)).rowcount
        if not changed:
            # Reconcile again if an edit committed during the provider call,
            # including when another worker already finished the newer intent.
            latest=db.get(models.Session,session.id)
            if not latest:return
            if latest.calendar_sync_status=='disabled' and not latest.calendar_event_id:return
            enqueue(db,'calendar',{'session_id':latest.id,'version':latest.calendar_version},'calendar:'+latest.id)
            latest.calendar_sync_status='pending'
            db.commit()
            return
        child=db.get(models.Child,session.child_id)
        for uid in {session.therapist_id,child.parent_id if child else None} - {None}:
            enqueue(db,'realtime',{'user_id':uid,'event':'sessionUpdated','data':{'sessionId':session.id,'childId':session.child_id,'calendar_sync_status':values['calendar_sync_status']}},f'calendar-notify:{session.id}:{version}:{uid}')
        db.commit()

def _sync_dispatch(kind,payload):
    if kind=='knowledge':
        from ..routers.knowledge_jobs import process
        return process(payload)
    if kind=='session_notice':
        from .session_reminders import deliver
        with SessionLocal() as db:deliver(db,payload)
        return
    if kind=='calendar':return _calendar(payload)
    if kind=='account_email':
        from .mail import send_account_email
        with SessionLocal() as db:
            purpose=payload['purpose']
            user=db.get(models.User,payload['user_id'])
            if not user or user.deleted_at is not None or user.email!=payload['to']:return
            if purpose!='notice':
                model={'reset':models.PasswordReset,'verify':models.EmailVerification,'invite':models.Invitation}.get(purpose)
                if model is None:raise AppError(500,'UNKNOWN_EMAIL_PURPOSE','Unsupported account email')
                token=db.query(model).filter_by(token_hash=payload['token_hash'],user_id=user.id).first()
                if not token or token.used_at is not None:return
                expires=token.expires_at if token.expires_at.tzinfo else token.expires_at.replace(tzinfo=timezone.utc)
                if expires<=datetime.now(timezone.utc):return
                if purpose=='verify' and user.is_verified:return
                if purpose=='invite' and user.password_hash!='!invite':return
            from .provider_boundary import release_read
            release_read(db)
            if not send_account_email(payload['to'],payload['subject'],payload['body']):
                raise AppError(503,'EMAIL_DELIVERY_FAILED','Email delivery is unavailable',retryable=True)
        return
    if kind=='email':
        from .mail import send_center_email
        with SessionLocal() as db:
            # Legacy copied bodies have no trustworthy resource/audience grant.
            # Suppress them rather than disclose patient facts after revocation.
            if payload.get('version')!=2 or payload.get('purpose')!='session_update':return
            from ..serializers import iso
            from .centre_access import require_active_centre
            from .delivery_access import session_notice_version
            from .center_time import aware,center_zone
            session=db.get(models.Session,payload.get('session_id'))
            child=db.get(models.Child,payload.get('child_id'))
            parent=db.get(models.User,payload.get('recipient_id'))
            if (not session or not child or not parent or child.deleted_at is not None
                    or parent.deleted_at is not None or parent.role!='parent'
                    or child.parent_id!=parent.id or session.child_id!=child.id
                    or session.center_id!=payload.get('center_id') or child.center_id!=session.center_id
                    or parent.center_id!=session.center_id or parent.email!=payload.get('to')
                    or (session_notice_version(session)!=payload['session_fingerprint'] if 'session_fingerprint' in payload else iso(session.updated_at)!=payload.get('session_updated_at'))):return
            require_active_centre(db,parent)
            action=payload.get('action')
            if action not in {'scheduled','rescheduled','cancelled','updated'}:
                raise AppError(422,'INVALID_EMAIL_INTENT','Unsupported session notice intent')
            if (action=='cancelled')!=(session.status=='cancelled'):return
            therapist=db.get(models.User,session.therapist_id)
            centre=db.get(models.CenterProfile,session.center_id)
            local=aware(session.scheduled_at).astimezone(center_zone(db,session.center_id)).strftime('%a %d %b %Y, %I:%M %p %Z')
            body=f"{child.name.split()[0]}'s {session.type.replace('_',' ')} session with {therapist.name if therapist else 'your therapist'} at {centre.center_name if centre else 'your centre'} has been {action} for {local}."
            if not send_center_email(db,session.center_id,parent.email,'Therapy session '+action,body):
                raise AppError(503,'EMAIL_DELIVERY_FAILED','Email delivery is unavailable',retryable=True)
        return
    if kind in {'file_delete','file_orphan'}:
        from .storage import media_path,delete_media_file
        url=payload.get('url') or ''
        parts=url.split('/')
        path=media_path(parts[-2],parts[-1]) if url.startswith('/api/v1/media/') and len(parts)==6 else Path(payload['path']).resolve()
        root=Path(get_settings().upload_dir).resolve()
        if root not in path.parents:raise AppError(400,'INVALID_STORAGE_PATH','File cleanup target is invalid')
        # Recheck every cleanup intent: delayed explicit deletions can race a retry
        # that linked the same upload. Never delete still-referenced care evidence.
        canonical_url='/api/v1/media/'+path.parent.name+'/'+path.name
        with SessionLocal() as db:
            if db.query(models.Video.id).filter((models.Video.storage_key==str(path))|(models.Video.url==canonical_url)).first():return
            if db.query(models.User.id).filter_by(photo_url=canonical_url).first():return
            if db.query(models.Child.id).filter_by(photo_url=canonical_url).first():return
            if db.query(models.CenterProfile.user_id).filter_by(registration_doc_url=canonical_url).first():return
            if db.query(models.TherapistProfile.user_id).filter(or_(models.TherapistProfile.degree_certificate_url==canonical_url,models.TherapistProfile.identity_proof_url==canonical_url)).first():return
            if db.query(models.HomeTaskLog.id).filter_by(evidence_url=canonical_url).first():return
            from .asset_references import structured_reference_exists
            if structured_reference_exists(db,canonical_url):return
        delete_media_file(path)
        return
    raise AppError(500,'UNKNOWN_JOB','Unsupported job type')

def renew(job):
    with SessionLocal() as db:
        changed=db.execute(update(models.Job).where(models.Job.id==job['id'],models.Job.owner==job['owner'],
            models.Job.status=='processing').values(lease_until=datetime.now(timezone.utc)+timedelta(minutes=2))).rowcount
        db.commit()
        return bool(changed)

async def _heartbeat(job):
    while True:
        await asyncio.sleep(30)
        try:
            if not await run_in_threadpool(renew,job):return
        except Exception as error:
            log_event('JOB_LEASE_RENEW_FAILED',error=error,component='jobs',job_kind=job['kind'])

async def run_once(job_id=None,lane=None):
    job=await run_in_threadpool(claim,job_id,lane)
    if not job:return False
    heartbeat=asyncio.create_task(_heartbeat(job))
    try:
        payload=json.loads(decrypt_secret(job['encoded']))
        if job['kind']=='realtime':
            from ..realtime import emit_user
            await emit_user(payload['user_id'],payload['event'],payload['data'])
        else:await run_in_threadpool(_sync_dispatch,job['kind'],payload)
    except asyncio.CancelledError:
        # Leave the lease intact. Another worker recovers it after expiry.
        raise
    except Exception as error:
        await run_in_threadpool(finish,job,error)
    else:await run_in_threadpool(finish,job)
    finally:
        heartbeat.cancel()
        await asyncio.gather(heartbeat,return_exceptions=True)
    return True

async def worker(stop,lane="integrations"):
    cleaned_at=None
    reminded_at=None
    while not stop.is_set():
        try:
            now=datetime.now(timezone.utc)
            if lane=="integrations" and (reminded_at is None or now-reminded_at>timedelta(minutes=1)):
                def reminders():
                    from .session_reminders import sweep
                    with SessionLocal() as db:sweep(db)
                await run_in_threadpool(reminders)
                reminded_at=now
            if lane=="integrations" and (cleaned_at is None or now-cleaned_at>timedelta(hours=1)):
                await run_in_threadpool(cleanup)
                cleaned_at=now
            if await run_once(lane=lane):continue
        except Exception as error:
            log_event('JOB_WORKER_FAILED',error=error,component='jobs')
        try:await asyncio.wait_for(stop.wait(),timeout=1)
        except asyncio.TimeoutError:pass

def cleanup():
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        db.execute(delete(models.CentreJoinRequest).where(models.CentreJoinRequest.expires_at<now))
        db.execute(delete(models.SessionNoteDraft).where(models.SessionNoteDraft.updated_at<now-timedelta(days=7)))
        db.execute(delete(models.Operation).where(models.Operation.expires_at<now,or_(models.Operation.status=='done',models.Operation.lease_until<now)))
        db.execute(delete(models.Job).where(models.Job.status=='done',models.Job.updated_at<now-timedelta(days=7)))
        # Unresolved failures remain actionable; age is not a resolution policy.
        # All application counters use one-minute windows; keep five minutes.
        db.execute(delete(models.RateBucket).where(models.RateBucket.window<int(now.timestamp())//60-2880))
        db.commit()
