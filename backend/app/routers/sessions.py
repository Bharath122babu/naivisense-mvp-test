from __future__ import annotations
from datetime import datetime, timezone, timedelta, time, date
from fastapi import APIRouter, Body, Depends, Query,Header
from sqlalchemy.orm import Session
from sqlalchemy import or_
from ..pagination import Page
from ..db import get_db
from ..write_contracts import TimingWrite
from .. import models
from ..security import get_current_user, require_roles
from ..tenancy import get_child, center_id_for, ensure_same_center_user, child_scope
from ..serializers import iso, session_dict, session_notes, sessions_dict
from ..validation import parse_dt, bounded_num, ensure_time, THERAPY_TYPES
from ..errors import AppError
from ..contracts import SessionCreate, SessionUpdate, SessionNotes
from ..operations import OperationRoute, commit_result
from ..services.jobs import enqueue
from ..services.center_time import aware,center_zone,booking_start
from ..services.edit_versions import require_edit_version

router=APIRouter(prefix="/sessions",tags=["sessions"],route_class=OperationRoute)
notes_router=APIRouter(prefix="/session-notes",tags=["session-notes"])
timing_router=APIRouter(prefix="/session-timings",tags=["session-timings"])

def _visible_query(db,user):
    q=db.query(models.Session).filter(models.Session.center_id==center_id_for(user)).filter(child_scope(db,user,models.Session.child_id))
    if user.role=="parent":
        child_ids=[x.id for x in db.query(models.Child).filter_by(parent_id=user.id,deleted_at=None).all()]; q=q.filter(models.Session.child_id.in_(child_ids or ["-"]))
    elif user.role in {"therapist","lead_therapist","dietician","clinical_psychologist"}: q=q.filter(models.Session.therapist_id==user.id)
    return q

def _session_end(start,duration):
    try:return start+timedelta(minutes=duration)
    except OverflowError:raise AppError(422,'VALIDATION_ERROR','Session end is outside the supported date range')

def _ensure_session(db,user,sid,write=False):
    s=db.get(models.Session,sid)
    if not s or s.center_id!=center_id_for(user): raise AppError(404,"NOT_FOUND","Session not found")
    get_child(db,user,s.child_id,write)
    if write:
        # Notes/outcomes can reserve the next session for every assignment.
        # Lock that user set in one stable order before taking the session lock.
        clinicians={s.therapist_id,*[uid for (uid,) in db.query(models.ChildTherapist.therapist_id).filter_by(child_id=s.child_id)]}
        db.query(models.User).filter(models.User.id.in_(clinicians)).order_by(models.User.id).with_for_update().all()
        s=db.query(models.Session).filter_by(id=sid).populate_existing().with_for_update().first()
    if write and user.role in {"therapist","lead_therapist"} and s.therapist_id!=user.id: raise AppError(403,"FORBIDDEN","This is not your session")
    return s



def _session_recipients(db: Session, session: models.Session) -> list[str]:
    child=db.get(models.Child,session.child_id)
    ids={session.therapist_id}
    if child: ids.add(child.parent_id)
    return [x for x in ids if x]

def _queue_session_event(db: Session, session: models.Session) -> None:
    payload={"sessionId":session.id,"childId":session.child_id,"status":session.status,"scheduled_at":iso(session.scheduled_at)}
    for uid in _session_recipients(db,session): enqueue(db,"realtime",{"user_id":uid,"event":"sessionUpdated","data":payload},f"session:{session.id}:{session.updated_at.isoformat()}:{uid}")

def _queue_calendar(db,session,renew=False,*,require_connection=True):
    from ..services.calendar_delivery import queue
    queue(db,session)


def _validate_conflict(db,therapist_id,child_id,start,end,exclude=None):
    q=db.query(models.Session).filter(models.Session.status=="scheduled",models.Session.id!=exclude if exclude else models.Session.id!="",models.Session.scheduled_at<end,models.Session.end_at>start,or_(models.Session.therapist_id==therapist_id,models.Session.child_id==child_id))
    if q.first(): raise AppError(409,"SESSION_CONFLICT","Therapist or child already has an overlapping session")


def _scheduled(session):
    if session.status!='scheduled':raise AppError(409,'INVALID_SESSION_STATE','Only scheduled sessions can be changed')

def _submit_notes(session,data):
    require_edit_version(session,data.pop('expected_edit_version',None))
    if session.status not in {'scheduled','completed'}:raise AppError(409,'INVALID_SESSION_STATE','Notes require a scheduled or completed session')
    if datetime.now(timezone.utc)<aware(session.scheduled_at):raise AppError(409,'SESSION_NOT_STARTED','Notes can be submitted after the session starts')
    session.notes_published=data.pop('publish_to_parent',True)
    session.notes={**data,'submitted_at':datetime.now(timezone.utc).isoformat()};session.status='completed'

def _checked_note_draft(db,s,user,data):
    from ..services.note_drafts import draft_for,require_draft_version
    expected=data.pop('expected_draft_version',None)
    if expected is not None:require_draft_version(draft_for(db,s.id,user.id),expected)
    return expected


def _notes_saved(db,s,user,draft_version=None):
    from .session_workflows import completed_notice
    completed_notice(db,s)
    if draft_version is not None:db.query(models.SessionNoteDraft).filter_by(session_id=s.id,actor_id=user.id).delete()
    if (s.notes or {}).get('follow_up_required') and s.follow_up_status=='none':
        s.follow_up_owner=s.therapist_id;s.follow_up_status='open';s.follow_up_due=datetime.now(timezone.utc)+timedelta(days=1)
    db.flush();_queue_session_event(db,s)
    from ..services.recurrence import ensure_next_sessions
    return ensure_next_sessions(db,db.get(models.Child,s.child_id),user)

def _availability(db,user,therapist_id,start,end,override=False,*,mode='offline'):
    if override:
        if user.role!='center_head':raise AppError(403,'FORBIDDEN','Only the centre head can override availability')
        db.add(models.AuditEvent(actor_id=user.id,center_id=center_id_for(user),action='session.availability_override',
            target_id=therapist_id,details={'start':iso(start),'end':iso(end),'mode':mode}))
        return
    rows=db.query(models.SessionTiming).filter_by(therapist_id=therapist_id).all()
    if not rows:
        from ..config import get_settings
        if get_settings().production_like or get_settings().require_explicit_availability:
            raise AppError(409,'AVAILABILITY_NOT_CONFIGURED','Configure clinician availability or ask the centre head to override this booking')
        return
    zone=center_zone(db,center_id_for(user));local_start=aware(start).astimezone(zone);local_end=aware(end).astimezone(zone)
    # The public app/availability contract uses Sunday=0; Python uses Monday=0.
    weekday=(local_start.weekday()+1)%7
    matching=[row for row in rows if row.day==weekday and row.mode==mode and
              time.fromisoformat(row.from_time)<=local_start.time() and time.fromisoformat(row.to_time)>=local_end.time()]
    if local_start.date()==local_end.date() and matching:
        if any(row.capacity==1 for row in matching):return
        raise AppError(422,'UNSUPPORTED_CAPACITY','Group sessions are not supported; availability capacity must be 1')
    raise AppError(409,'OUTSIDE_AVAILABILITY','The therapist is unavailable at this time')

def _notify_session(db,session,action):
    child=db.get(models.Child,session.child_id)
    if not child:return
    parent=db.get(models.User,child.parent_id);therapist=db.get(models.User,session.therapist_id);centre=db.get(models.CenterProfile,session.center_id)
    local=aware(session.scheduled_at).astimezone(center_zone(db,session.center_id)).strftime('%a %d %b %Y, %I:%M %p %Z')
    body=f"{child.name.split()[0]}'s {session.type.replace('_',' ')} session with {therapist.name if therapist else 'your therapist'} at {centre.center_name if centre else 'your centre'} has been {action} for {local}."
    db.add(models.Notification(center_id=session.center_id,user_id=child.parent_id,type='session',title='Therapy session '+action,body=body,data={'session_id':session.id,'child_id':child.id}))
    email=parent.email if parent else None
    from ..services.delivery_access import session_notice_version
    if email:enqueue(db,'email',{'version':2,'purpose':'session_update',
        'center_id':session.center_id,'session_id':session.id,'child_id':child.id,
        'recipient_id':child.parent_id,'to':email,'session_updated_at':iso(session.updated_at),
        'session_fingerprint':session_notice_version(session),
        'action':action},f'{action}:{session.id}:{session.updated_at.isoformat()}')

def cancel_session(db,session):
    _scheduled(session);session.status='cancelled';session.meeting_link=None
    _queue_calendar(db,session);db.flush();_queue_session_event(db,session);_notify_session(db,session,'cancelled')


def _assigned_therapy(db,child_id,therapist_id,therapy_type):
    if not db.query(models.ChildTherapist.id).filter_by(child_id=child_id,therapist_id=therapist_id,therapy_type=therapy_type).first():
        raise AppError(422,'THERAPY_NOT_ASSIGNED','This clinician is not assigned to this therapy for the child')

@router.get('/calendar')
def calendar(from_date:date,to_date:date,child_id:str|None=None,therapist_id:str|None=None,
        mode:str|None=None,status:str|None=None,user=Depends(get_current_user),
        db:Session=Depends(get_db,scope='function'),page:Page=Depends()):
    if to_date<from_date or (to_date-from_date).days>42:
        raise AppError(422,'VALIDATION_ERROR','Choose a Calendar range of at most 43 days.')
    zone=center_zone(db,center_id_for(user))
    start=datetime.combine(from_date,time.min,tzinfo=zone).astimezone(timezone.utc)
    if to_date==date.max:raise AppError(422,'VALIDATION_ERROR','Calendar date is out of range')
    end=datetime.combine(to_date+timedelta(days=1),time.min,tzinfo=zone).astimezone(timezone.utc)
    q=_visible_query(db,user).filter(models.Session.scheduled_at<end,models.Session.end_at>start)
    if child_id:get_child(db,user,child_id);q=q.filter_by(child_id=child_id)
    if therapist_id:q=q.filter_by(therapist_id=therapist_id)
    if mode:
        if mode not in {'online','offline'}:raise AppError(422,'VALIDATION_ERROR','Invalid session mode')
        q=q.filter_by(mode=mode)
    if status:
        if status not in {'scheduled','completed','cancelled','no_show'}:raise AppError(422,'VALIDATION_ERROR','Invalid appointment status')
        q=q.filter_by(status=status)
    return sessions_dict(db,page.rows(q.order_by(models.Session.scheduled_at,models.Session.id)),user)

@router.get('/calendar-context')
def calendar_context(user=Depends(get_current_user),db:Session=Depends(get_db,scope='function')):
    zone=center_zone(db,center_id_for(user))
    now=datetime.now(timezone.utc).astimezone(zone)
    return {'timezone':str(zone),'center_now':now.replace(tzinfo=None).isoformat(),
        'online_booking_requires_google':False,'calendar_authority':'naivisense'}

@router.get('/calendar-booking-preview')
def calendar_booking_preview(child_id:str,mode:str,therapist_id:str|None=None,
        therapy_type:str|None=None,scheduled_local:str|None=None,duration_min:int|None=Query(None,ge=15,le=240),session_id:str|None=None,
        user=Depends(require_roles('center_head','therapist')),db:Session=Depends(get_db,scope='function')):
    child=get_child(db,user,child_id)
    therapist_id=user.id if user.role=='therapist' else therapist_id
    if not therapist_id:raise AppError(422,'VALIDATION_ERROR','Choose the assigned clinician first.')
    ensure_same_center_user(db,user,therapist_id,{'therapist','lead_therapist'})
    if not db.query(models.ChildTherapist.id).filter_by(child_id=child.id,therapist_id=therapist_id).first():
        raise AppError(422,'THERAPY_NOT_ASSIGNED','Choose a clinician assigned to this child.')
    if mode not in {'online','offline'}:raise AppError(422,'VALIDATION_ERROR','Invalid appointment mode')
    # Legacy callers may request only sharing information. Current forms supply
    # all booking fields; partial booking preflights are never treated as valid.
    if any(value is not None for value in (therapy_type,scheduled_local,duration_min,session_id)):
        if therapy_type is None or scheduled_local is None or duration_min is None:
            raise AppError(422,'VALIDATION_ERROR','Provide therapy, date/time and duration for booking validation')
        if therapy_type not in THERAPY_TYPES:raise AppError(422,'VALIDATION_ERROR','Invalid therapy type')
        existing=_ensure_session(db,user,session_id) if session_id else None
        if existing:
            _scheduled(existing)
            if existing.child_id!=child.id or existing.therapist_id!=therapist_id:
                raise AppError(422,'VALIDATION_ERROR','The child and clinician cannot be changed on an existing booking')
            if user.role=='therapist' and existing.therapist_id!=user.id:raise AppError(403,'FORBIDDEN','This is not your session')
        _assigned_therapy(db,child.id,therapist_id,therapy_type)
        start=booking_start(db,user,{'scheduled_local':scheduled_local})
        end=_session_end(start,duration_min)
        if start<datetime.now(timezone.utc)-timedelta(minutes=15):raise AppError(422,'SESSION_IN_PAST','A session cannot be scheduled in the past')
        _availability(db,user,therapist_id,start,end,mode=mode)
        _validate_conflict(db,therapist_id,child.id,start,end,exclude=session_id)
    from ..services.calendar_state import current_connection
    from ..services.jobs import _calendar_audience
    profile=db.get(models.CenterProfile,child.center_id)
    connection=current_connection(db,child.center_id)
    connected=bool(profile and profile.google_refresh_token_encrypted and (connection is None or connection.state=='active'))
    requested=mode=='online' or bool(connection and connection.sync_offline)
    preview=models.Session(center_id=child.center_id,child_id=child.id,therapist_id=therapist_id)
    return {'will_export':connected and requested,'google_connected':connected,'organizer':connection.email if connection else profile.google_email if profile else None,
        'recipients':list(_calendar_audience(db,preview)[2]) if requested else [],'mode':mode}

@router.get('/{sid}/calendar-detail')
def calendar_detail(sid:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope='function')):
    session=_visible_query(db,user).filter_by(id=sid).first()
    if not session:raise AppError(404,'NOT_FOUND','Appointment not found')
    get_child(db,user,session.child_id)
    result=session_dict(session,user)
    binding=db.query(models.CalendarBinding).filter_by(session_id=sid).order_by(models.CalendarBinding.updated_at.desc()).first()
    result['calendar_detail']={'error_code':binding.error_code if binding else None,
        'meet_state':binding.meet_state if binding else 'not_needed' if session.mode=='offline' else 'preparing',
        'last_success_at':iso(binding.last_success_at) if binding and binding.last_success_at else None}
    job=db.query(models.Job).filter_by(dedupe_key='calendar:'+sid).first()
    if job:
        result['calendar_detail'].update(delivery_state=job.status,next_retry_at=iso(job.available_at) if job.status=='pending' else None)
    if user.role=='center_head':
        from ..services.jobs import _calendar_audience
        result['calendar_detail']['invitation_recipients']=list(_calendar_audience(db,session)[2])
    return result

@router.post('/{sid}/calendar-retry')
def calendar_retry(sid:str,user=Depends(require_roles('center_head','therapist')),
        db:Session=Depends(get_db,scope='function')):
    session=_ensure_session(db,user,sid,True)
    if session.status not in {'scheduled','cancelled'}:raise AppError(409,'INVALID_SESSION_STATE','Historical appointments are not resynchronized through Retry.')
    binding=db.query(models.CalendarBinding).filter_by(session_id=sid,state='drifted').first()
    if binding and binding.error_code=='GOOGLE_EVENT_REMOVED':raise AppError(409,'GOOGLE_EVENT_REMOVED','Review and explicitly restore the externally deleted event.')
    from ..services.calendar_delivery import queue
    queue(db,session,recheck=True);db.commit()
    return session_dict(session,user)

@router.post('/{sid}/calendar-restore')
def calendar_restore(sid:str,user=Depends(require_roles('center_head')),
        db:Session=Depends(get_db,scope='function')):
    session=_ensure_session(db,user,sid,True)
    if session.status!='scheduled':raise AppError(409,'INVALID_SESSION_STATE','Only scheduled appointments can be restored.')
    binding=db.query(models.CalendarBinding).filter_by(session_id=sid,state='drifted').first()
    if not binding:raise AppError(409,'INVALID_CALENDAR_STATE','Refresh the appointment before restoring it.')
    binding.state='removed';session.calendar_event_id=None
    from ..services.calendar_delivery import queue
    queue(db,session,recheck=True)
    db.add(models.AuditEvent(actor_id=user.id,center_id=user.id,action='calendar.event_restored',target_id=sid,details={}))
    db.commit();return session_dict(session,user)

@router.get("")
def list_(childId:str|None=None,recent:bool=False,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=_visible_query(db,user)
    if childId: get_child(db,user,childId); q=q.filter(models.Session.child_id==childId)
    order=models.Session.updated_at if recent else models.Session.scheduled_at
    return sessions_dict(db,page.rows(q.order_by(order.desc())),user)

@router.post("",status_code=201)
def create(data:SessionCreate=Body(...),user=Depends(require_roles("therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    child_id=data.get("child_id")
    if not isinstance(child_id,str): raise AppError(422,"VALIDATION_ERROR","child_id is required")
    c=get_child(db,user,child_id,True); therapist_id=user.id if user.role=="therapist" else data.get("therapist_id")
    if not therapist_id: raise AppError(422,"VALIDATION_ERROR","therapist_id is required")
    ensure_same_center_user(db,user,therapist_id,{"therapist","lead_therapist"})
    db.query(models.Child).filter_by(id=c.id).with_for_update().first(); db.query(models.User).filter_by(id=therapist_id).with_for_update().first()
    if not db.query(models.ChildTherapist).filter_by(child_id=c.id,therapist_id=therapist_id).first(): raise AppError(422,"VALIDATION_ERROR","Therapist is not assigned to this child")
    start=booking_start(db,user,data); duration=int(bounded_num(data.get("duration_min",45),"duration_min",15,240,True)); end=_session_end(start,duration)
    if start<datetime.now(timezone.utc)-timedelta(minutes=15):raise AppError(422,'SESSION_IN_PAST','A session cannot be scheduled in the past')
    typ=data.get("type")
    if typ not in THERAPY_TYPES: raise AppError(422,"VALIDATION_ERROR","Invalid therapy type")
    _assigned_therapy(db,c.id,therapist_id,typ)
    mode=data.get("mode","offline")
    if mode not in {"online","offline"}: raise AppError(422,"VALIDATION_ERROR","Invalid session mode")
    _availability(db,user,therapist_id,start,end,data.get('override_availability',False),mode=mode)
    _validate_conflict(db,therapist_id,c.id,start,end)
    s=models.Session(center_id=c.center_id,child_id=c.id,therapist_id=therapist_id,scheduled_at=start,end_at=end,type=typ,mode=mode,duration_min=duration,status="scheduled",offline_location=data.get("offline_location"))
    db.add(s); db.flush()
    _queue_calendar(db,s)
    db.flush(); _queue_session_event(db,s);_notify_session(db,s,'scheduled')
    return commit_result(db,session_dict(s,user),201)

@router.get("/upcoming")
def upcoming(user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    now=datetime.now(timezone.utc); rows=page.rows(_visible_query(db,user).filter(models.Session.end_at>=now,models.Session.status=="scheduled").order_by(models.Session.scheduled_at)); out=[]
    attended={r[0] for r in db.query(models.Attendance.session_id).filter(models.Attendance.session_id.in_([s.id for s in rows])).all()}
    for s,d in zip(rows,sessions_dict(db,rows,user)):
        d["hasPendingAttendance"]=s.id not in attended; out.append(d)
    return out

@router.get('/notes-owed-count')
def notes_owed_count(user=Depends(require_roles('therapist', 'lead_therapist')),
                     db: Session = Depends(get_db, scope="function")):
    count = _visible_query(db, user).filter(
        models.Session.therapist_id == user.id,
        models.Session.status == 'scheduled',
        models.Session.end_at < datetime.now(timezone.utc),
        child_scope(db, user, models.Session.child_id),
    ).count()
    return {'count': count}


@router.get("/today")
def today(user=Depends(require_roles("therapist")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    now=datetime.now(timezone.utc).astimezone(center_zone(db,center_id_for(user))); local_start=now.replace(hour=0,minute=0,second=0,microsecond=0); start=local_start.astimezone(timezone.utc);end=(local_start+timedelta(days=1)).astimezone(timezone.utc)
    return [session_dict(s,user) for s in page.rows(db.query(models.Session).filter(models.Session.therapist_id==user.id,models.Session.scheduled_at>=start,models.Session.scheduled_at<end,models.Session.status=="scheduled").order_by(models.Session.scheduled_at))]

@router.get("/next")
def next_(childId:str=Query(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    get_child(db,user,childId); s=_visible_query(db,user).filter(models.Session.child_id==childId,models.Session.end_at>=datetime.now(timezone.utc),models.Session.status=="scheduled").order_by(models.Session.scheduled_at).first(); return session_dict(s,user) if s else None

@router.get("/pending-attendance")
def pending(user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    now=datetime.now(timezone.utc)
    rows=_visible_query(db,user).filter(models.Session.scheduled_at<=now+timedelta(minutes=30),models.Session.end_at>=now-timedelta(hours=2),models.Session.status.in_(["scheduled","completed"]),~models.Session.id.in_(db.query(models.Attendance.session_id).filter(models.Attendance.session_id.is_not(None)))).order_by(models.Session.scheduled_at.desc()).limit(50).all(); out=[]
    for s in rows:
        d=session_dict(s,user); d["hasPendingAttendance"]=True; out.append(d)
    return out

@router.post("/{sid}/notes")
def legacy_notes(sid:str,data:SessionNotes=Body(...),user=Depends(require_roles("therapist","lead_therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    s=_ensure_session(db,user,sid,True); draft_version=_checked_note_draft(db,s,user,data); _submit_notes(s,data); recurrence=_notes_saved(db,s,user,draft_version);db.commit()
    return {**session_dict(s,user),'recurrence':recurrence}

@router.patch("/{sid}")
def update(sid:str,data:SessionUpdate=Body(...),user=Depends(require_roles("therapist","center_head")),db:Session=Depends(get_db,scope="function"),):
    s=_update_session(db,user,sid,data)
    db.commit();return session_dict(s,user)

def _update_session(db,user,sid,data):
    data=data.model_dump(mode='json',exclude_unset=True,exclude_none=True)
    s=_ensure_session(db,user,sid,True); _scheduled(s);old_mode=s.mode; old_start=s.scheduled_at
    require_edit_version(s,data.pop('expected_edit_version',None))
    db.query(models.Child).filter_by(id=s.child_id).with_for_update().first(); db.query(models.User).filter_by(id=s.therapist_id).with_for_update().first()
    _assigned_therapy(db,s.child_id,s.therapist_id,data.get('type',s.type))
    start=booking_start(db,user,data) if "scheduled_at" in data or "scheduled_local" in data else s.scheduled_at; duration=int(bounded_num(data.get("duration_min",s.duration_min),"duration_min",15,240,True)); end=_session_end(start,duration)
    if ('scheduled_at' in data or 'scheduled_local' in data) and aware(start)<datetime.now(timezone.utc)-timedelta(minutes=15):raise AppError(422,'SESSION_IN_PAST','A session cannot be rescheduled into the past')
    _availability(db,user,s.therapist_id,start,end,data.get('override_availability',False),mode=data.get('mode',s.mode))
    _validate_conflict(db,s.therapist_id,s.child_id,start,end,exclude=s.id); s.scheduled_at=start; s.duration_min=duration; s.end_at=end
    if "mode" in data:
        if data["mode"] not in {"online","offline"}: raise AppError(422,"VALIDATION_ERROR","Invalid mode")
        s.mode=data["mode"]
    if "type" in data:
        if data["type"] not in THERAPY_TYPES: raise AppError(422,"VALIDATION_ERROR","Invalid type")
        s.type=data["type"]
    if "offline_location" in data:s.offline_location=data["offline_location"]
    _queue_calendar(db,s,renew=old_mode=='offline' and s.mode=='online')
    db.flush(); _queue_session_event(db,s)
    old=(old_start if old_start.tzinfo else old_start.replace(tzinfo=timezone.utc)); new=(start if start.tzinfo else start.replace(tzinfo=timezone.utc))
    if old!=new:_notify_session(db,s,'rescheduled')
    return s

@router.delete("/{sid}")
def cancel(sid:str,if_match:str|None=Header(None,alias='If-Match'),user=Depends(require_roles("therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    s=_ensure_session(db,user,sid,True)
    require_edit_version(s,if_match)
    cancel_session(db,s)
    db.commit();return session_dict(s,user)

@notes_router.post("/{sid}/notes")
def create_notes(sid:str,data:SessionNotes=Body(...),user=Depends(require_roles("therapist","lead_therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    s=_ensure_session(db,user,sid,True); draft_version=_checked_note_draft(db,s,user,data); _submit_notes(s,data); recurrence=_notes_saved(db,s,user,draft_version);db.commit()
    return {"data":session_dict(s,user),'recurrence':recurrence}
@notes_router.get("/{sid}/notes")
def get_notes(sid:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    s=_ensure_session(db,user,sid); return {"data":session_notes(s,user)}
@notes_router.patch("/{sid}/notes")
def edit_notes(sid:str,data:SessionNotes=Body(...),user=Depends(require_roles("therapist","lead_therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    s=_ensure_session(db,user,sid,True)
    if s.status!='completed':raise AppError(409,'INVALID_SESSION_STATE','Only completed session notes can be edited')
    draft_version=_checked_note_draft(db,s,user,data)
    require_edit_version(s,data.pop('expected_edit_version',None))
    s.notes_published=data.pop('publish_to_parent',s.notes_published)
    s.notes={**(s.notes or {}),**data,"submitted_at":datetime.now(timezone.utc).isoformat()};recurrence=_notes_saved(db,s,user,draft_version); db.commit()
    return {"data":session_dict(s,user),'recurrence':recurrence}

@timing_router.post("")
def timing_create(data:TimingWrite=Body(...),user=Depends(require_roles("therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    tid=user.id if user.role=="therapist" else data.get("therapist_id"); ensure_same_center_user(db,user,tid,{"therapist","lead_therapist"})
    day=int(bounded_num(data.get("day"),"day",0,6,True)); start=ensure_time(data.get("from_time"),"from_time"); end=ensure_time(data.get("to_time"),"to_time"); mode=str(data.get("mode","offline")); capacity=int(bounded_num(data.get("capacity",1),"capacity",1,50,True))
    if start>=end: raise AppError(422,"VALIDATION_ERROR","from_time must be before to_time")
    if mode not in {"online","offline"}: raise AppError(422,"VALIDATION_ERROR","Invalid session mode")
    if capacity!=1:raise AppError(422,'UNSUPPORTED_CAPACITY','Group sessions are not supported; availability capacity must be 1')
    t=models.SessionTiming(center_id=center_id_for(user),therapist_id=tid,day=day,from_time=start,to_time=end,mode=mode,capacity=capacity); db.add(t); db.commit(); return {"_id":t.id,"therapist_id":tid,"day":day,"from_time":start,"to_time":end,"mode":mode,"capacity":capacity}
@timing_router.patch("/{tid}")
def timing_update(tid:str,data:TimingWrite=Body(...),user=Depends(require_roles("therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    t=db.get(models.SessionTiming,tid)
    if not t or t.center_id!=center_id_for(user) or (user.role=="therapist" and t.therapist_id!=user.id): raise AppError(404,"NOT_FOUND","Session timing not found")
    day=int(bounded_num(data.get("day",t.day),"day",0,6,True)); start=ensure_time(data.get("from_time",t.from_time),"from_time"); end=ensure_time(data.get("to_time",t.to_time),"to_time"); mode=str(data.get("mode",t.mode)); capacity=int(bounded_num(data.get("capacity",t.capacity),"capacity",1,50,True))
    if start>=end: raise AppError(422,"VALIDATION_ERROR","from_time must be before to_time")
    if mode not in {"online","offline"}: raise AppError(422,"VALIDATION_ERROR","Invalid session mode")
    if capacity!=1:raise AppError(422,'UNSUPPORTED_CAPACITY','Group sessions are not supported; availability capacity must be 1')
    t.day=day;t.from_time=start;t.to_time=end;t.mode=mode;t.capacity=capacity
    db.commit(); return {"_id":t.id,"therapist_id":t.therapist_id,"day":t.day,"from_time":t.from_time,"to_time":t.to_time,"mode":t.mode,"capacity":t.capacity}
@timing_router.delete("/{tid}",status_code=204)
def timing_delete(tid:str,user=Depends(require_roles("therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    t=db.get(models.SessionTiming,tid)
    if not t or t.center_id!=center_id_for(user) or (user.role=="therapist" and t.therapist_id!=user.id): raise AppError(404,"NOT_FOUND","Session timing not found")
    db.delete(t); db.commit(); return None
