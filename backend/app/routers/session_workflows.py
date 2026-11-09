"""Private session feedback, note recovery and parent/staff workflow boundaries."""
import json
from datetime import datetime,timedelta,timezone
from typing import Annotated,Literal
from fastapi import APIRouter,Depends,Query,Header
from pydantic import Field,StrictInt
from sqlalchemy.orm import Session,object_session
from sqlalchemy import func
from .. import models
from ..contracts import WriteContract,SessionNotes,Identifier
from ..db import get_db
from ..security import require_roles,get_current_user,encrypt_secret,decrypt_secret
from ..tenancy import get_child,child_scope,center_id_for,ensure_same_center_user
from ..pagination import Page
from ..serializers import model_dict,session_dict,iso
from ..operations import OperationRoute,commit_result
from ..errors import AppError
from ..services.center_time import aware
from .sessions import _ensure_session,_scheduled,_update_session,cancel_session,_queue_session_event

router=APIRouter(tags=['session-workflows'],route_class=OperationRoute)
STAFF=('therapist','lead_therapist','center_head')

@router.get('/sessions/{sid}')
def session_get(sid:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    return session_dict(_ensure_session(db,user,sid),user)

@router.get('/session-feedback/pending')
def pending_feedback(user=Depends(require_roles('parent')),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    reviewed=db.query(models.SessionFeedback.session_id).filter_by(parent_id=user.id)
    q=db.query(models.Session).filter_by(center_id=center_id_for(user),status='completed').filter(child_scope(db,user,models.Session.child_id),~models.Session.id.in_(reviewed))
    return [session_dict(s,user) for s in page.rows(q.order_by(models.Session.scheduled_at.desc(),models.Session.id))]

class FeedbackWrite(WriteContract):
    rating: Annotated[StrictInt,Field(ge=1,le=5)]
    comment: Annotated[str,Field(max_length=2000)]=''

class ReplyWrite(WriteContract):
    reply: Annotated[str,Field(min_length=1,max_length=2000)]

class ChangeWrite(WriteContract):
    kind: Literal['cancel','reschedule']
    reason: Annotated[str,Field(min_length=1,max_length=2000)]
    requested_at: Annotated[str,Field(max_length=80)]|None=None
    requested_local: Annotated[str,Field(max_length=80)]|None=None

class DecisionWrite(WriteContract):
    status: Literal['accepted','declined']
    resolution: Annotated[str,Field(min_length=1,max_length=2000)]

class OutcomeWrite(WriteContract):
    status: Literal['completed','no_show']
    reason: Annotated[str,Field(min_length=1,max_length=2000)]

class FollowUpWrite(WriteContract):
    owner_id: Identifier
    due_at: Annotated[str,Field(max_length=80)]
    status: Literal['open','resolved']='open'
    resolution: Annotated[str,Field(max_length=2000)]|None=None

def notify(db,user_id,session,title,kind,key):
    if db.query(models.Notification.id).filter_by(user_id=user_id,type=kind).filter(models.Notification.data['key'].as_string()==key).first():return
    db.add(models.Notification(center_id=session.center_id,user_id=user_id,type=kind,title=title,
        body='Open the session to view the update.',data={'session_id':session.id,'child_id':session.child_id,'key':key}))

def completed_notice(db,s):
    child=db.get(models.Child,s.child_id)
    if child:notify(db,child.parent_id,s,'Session completed — share your feedback','session_feedback','completed:'+s.id)

def _feedback_access(db,user,sid,write=False):
    s=_ensure_session(db,user,sid,write)
    if user.role not in {'parent',*STAFF}:raise AppError(403,'FORBIDDEN','Session feedback is restricted to the family and session team')
    if user.role in {'therapist','lead_therapist'} and s.therapist_id!=user.id:raise AppError(403,'FORBIDDEN','This is not your session')
    return s

def _linked_dict(row,user):
    result=model_dict(row,omit=('history',) if user.role=='parent' and isinstance(row,models.SessionFeedback) else ())
    db=object_session(row)
    if db:
        child=db.get(models.Child,row.child_id);session=db.get(models.Session,row.session_id)
        result['child_name']=child.name if child else None;result['scheduled_at']=iso(session.scheduled_at) if session else None
    return result

def _feedback_dict(row,user):
    value=_linked_dict(row,user);value['needs_follow_up']=row.rating<=2 and not row.reply
    return value

@router.get('/sessions/{sid}/feedback')
def feedback_get(sid:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    _feedback_access(db,user,sid)
    q=db.query(models.SessionFeedback).filter_by(session_id=sid)
    if user.role=='parent':q=q.filter_by(parent_id=user.id)
    row=q.order_by(models.SessionFeedback.created_at.desc()).first()
    return _feedback_dict(row,user) if row else None

def _write_feedback(sid,data,user,db,creating):
    s=_feedback_access(db,user,sid,True)
    if s.status!='completed':raise AppError(409,'SESSION_NOT_COMPLETED','Feedback is available after a completed session')
    row=db.query(models.SessionFeedback).filter_by(session_id=sid,parent_id=user.id).with_for_update().first()
    if row and creating:
        if row.rating==data.rating and row.comment==data.comment.strip():return _feedback_dict(row,user)
        raise AppError(409,'FEEDBACK_EXISTS','You have already reviewed this session. Edit your review instead.')
    if not row and not creating:raise AppError(404,'NOT_FOUND','Feedback not found')
    if row:
        from ..services.edit_versions import require_edit_version
        require_edit_version(row,data.expected_edit_version)
        row.history=[*(row.history or [])[-19:],{'rating':row.rating,'comment':row.comment,'updated_at':row.updated_at.isoformat()}]
    else:
        row=models.SessionFeedback(center_id=s.center_id,child_id=s.child_id,session_id=s.id,parent_id=user.id,therapist_id=s.therapist_id)
        db.add(row)
    row.rating=data.rating;row.comment=data.comment.strip();db.flush()
    notify(db,s.center_id,s,'New session feedback','session_feedback','feedback:'+row.id)
    if s.therapist_id!=s.center_id:notify(db,s.therapist_id,s,'New session feedback','session_feedback','feedback:'+row.id)
    return commit_result(db,_feedback_dict(row,user))

@router.post('/sessions/{sid}/feedback')
def feedback_create(sid:str,data:FeedbackWrite,user=Depends(require_roles('parent')),db:Session=Depends(get_db,scope="function")):
    return _write_feedback(sid,data,user,db,True)

@router.patch('/sessions/{sid}/feedback')
def feedback_edit(sid:str,data:FeedbackWrite,user=Depends(require_roles('parent')),db:Session=Depends(get_db,scope="function")):
    return _write_feedback(sid,data,user,db,False)

@router.get('/session-feedback')
def feedback_inbox(user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.SessionFeedback).filter_by(center_id=center_id_for(user)).filter(child_scope(db,user,models.SessionFeedback.child_id))
    if user.role!='center_head':q=q.filter_by(therapist_id=user.id)
    return [_feedback_dict(r,user) for r in page.rows(q.order_by(models.SessionFeedback.created_at.desc(),models.SessionFeedback.id))]


@router.get('/session-feedback/mine')
def own_feedback(childId: str | None = Query(None, min_length=1, max_length=128), user=Depends(require_roles('parent')),
                 db: Session = Depends(get_db, scope="function"), page: Page = Depends()):
    # Ownership must still hold today; historical feedback alone grants no access.
    q = db.query(models.SessionFeedback).filter_by(
        center_id=center_id_for(user), parent_id=user.id,
    ).filter(child_scope(db, user, models.SessionFeedback.child_id))
    if childId is not None:
        get_child(db, user, childId)
        q = q.filter(models.SessionFeedback.child_id == childId)
    return [_feedback_dict(row, user) for row in page.rows(q.order_by(
        models.SessionFeedback.created_at.desc(), models.SessionFeedback.id,
    ))]


@router.get('/session-feedback/summary')
def feedback_summary(days:int=Query(30,ge=1,le=365),user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function")):
    since=datetime.now(timezone.utc)-timedelta(days=days)
    q=db.query(models.SessionFeedback).filter_by(center_id=center_id_for(user)).filter(child_scope(db,user,models.SessionFeedback.child_id),models.SessionFeedback.created_at>=since)
    if user.role!='center_head':q=q.filter_by(therapist_id=user.id)
    ratings=q.with_entities(models.SessionFeedback.rating,func.count()).group_by(models.SessionFeedback.rating).all()
    count=sum(n for _,n in ratings)
    return {'days':days,'since':since.isoformat(),'count':count,'average_rating':round(sum(r*n for r,n in ratings)/count,2) if count else None,'distribution':{str(r):n for r,n in ratings},'measure':'Parent-reported session experience, separate from child progress'}

@router.patch('/session-feedback/{fid}/reply')
def feedback_reply(fid:str,data:ReplyWrite,user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function")):
    row=db.get(models.SessionFeedback,fid)
    if not row:raise AppError(404,'NOT_FOUND','Feedback not found')
    s=_feedback_access(db,user,row.session_id)
    row.reply=data.reply.strip();row.replied_by=user.id
    if not row.reply:raise AppError(422,'VALIDATION_ERROR','Enter a reply')
    notify(db,row.parent_id,s,'Your session feedback has a reply','session_feedback','reply:'+row.id+':'+str(row.updated_at))
    db.commit();return _feedback_dict(row,user)

@router.get('/sessions/{sid}/note-draft')
def draft_get(sid:str,user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function")):
    _ensure_session(db,user,sid,True)
    from ..services.note_drafts import draft_for,draft_version
    row=draft_for(db,sid,user.id)
    return {'data':json.loads(decrypt_secret(row.content_encrypted)) if row else None,'draft_version':draft_version(row)}

@router.put('/sessions/{sid}/note-draft')
def draft_save(sid:str,data:SessionNotes,user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function")):
    s=_ensure_session(db,user,sid,True)
    if s.status not in {'scheduled','completed'}:raise AppError(409,'INVALID_SESSION_STATE','This session cannot have draft notes')
    from ..services.note_drafts import draft_for,draft_version,require_draft_version
    row=draft_for(db,sid,user.id)
    require_draft_version(row,data.expected_draft_version or 'none')
    if not row:row=models.SessionNoteDraft(center_id=s.center_id,child_id=s.child_id,session_id=s.id,actor_id=user.id);db.add(row)
    content=data.model_dump(mode='json',exclude={'expected_draft_version'})
    row.content_encrypted=encrypt_secret(json.dumps(content,ensure_ascii=False));db.flush()
    version=draft_version(row);db.commit()
    return {'saved':True,'draft_version':version}

@router.delete('/sessions/{sid}/note-draft')
def draft_delete(sid:str,if_match:str|None=Header(default=None),user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function")):
    _ensure_session(db,user,sid,True)
    from ..services.note_drafts import draft_for,require_draft_version
    row=draft_for(db,sid,user.id)
    require_draft_version(row,if_match or 'none')
    if row:db.delete(row)
    db.commit();return {'deleted':True}

@router.post('/sessions/{sid}/outcome')
def outcome(sid:str,data:OutcomeWrite,user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function")):
    s=_ensure_session(db,user,sid,True)
    if s.status not in {"scheduled","completed","no_show"}:raise AppError(409,"INVALID_SESSION_STATE","Only attended or missed sessions can have an outcome")
    previous=s.status
    now=datetime.now(timezone.utc)
    if now<aware(s.end_at):raise AppError(409,'SESSION_NOT_ENDED','Record the outcome after the session ends')
    if previous==data.status:return session_dict(s,user)
    from ..services.edit_versions import require_edit_version
    require_edit_version(s,data.expected_edit_version)
    db.add(models.AuditEvent(actor_id=user.id,center_id=s.center_id,action='session.outcome',target_id=s.id,details={'before':previous,'after':data.status,'reason':data.reason.strip()}))
    s.status=data.status;s.outcome_reason=data.reason.strip()
    if not s.outcome_reason:raise AppError(422,'VALIDATION_ERROR','Enter an outcome reason')
    if data.status=='no_show':
        attendance=db.query(models.Attendance).filter_by(session_id=sid).first()
        if not attendance:attendance=models.Attendance(center_id=s.center_id,child_id=s.child_id,session_id=sid,date=now,status='absent',marked_by=user.id,source='staff',notes=s.outcome_reason);db.add(attendance)
        else:attendance.status='absent';attendance.notes=s.outcome_reason
    else:
        attendance=db.query(models.Attendance).filter_by(session_id=sid).first()
        if attendance and attendance.status=='absent':attendance.status='present';attendance.marked_by=user.id;attendance.source='staff';attendance.notes=s.outcome_reason
        completed_notice(db,s)
    if previous!='scheduled':
        child=db.get(models.Child,s.child_id)
        if child:notify(db,child.parent_id,s,'Session outcome corrected','session',f'outcome:{sid}:{s.updated_at}')
    db.flush();_queue_session_event(db,s)
    recurrence=None
    if data.status=='completed':
        from ..services.recurrence import ensure_next_sessions
        child=get_child(db,user,s.child_id,True)
        recurrence=ensure_next_sessions(db,child,user)
    db.commit()
    result=session_dict(s,user)
    if recurrence is not None:result['recurrence']=recurrence
    return result

@router.get('/session-follow-ups')
def follow_ups(user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.Session).filter_by(center_id=center_id_for(user),follow_up_status='open').filter(child_scope(db,user,models.Session.child_id))
    if user.role!='center_head':q=q.filter(models.Session.follow_up_owner==user.id)
    return [session_dict(s,user) for s in page.rows(q.order_by(models.Session.follow_up_due,models.Session.id))]

@router.get('/sessions/{sid}/follow-up-options')
def follow_up_options(sid:str,user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function")):
    s=_ensure_session(db,user,sid,True)
    assigned=db.query(models.ChildTherapist.therapist_id).filter_by(child_id=s.child_id)
    rows=db.query(models.User).filter(models.User.deleted_at.is_(None),models.User.id.in_(assigned) | (models.User.id==s.center_id) | ((models.User.center_id==s.center_id)&(models.User.role=='lead_therapist'))).all()
    return [{'_id':r.id,'name':r.name,'role':r.role} for r in rows if r.role in STAFF]

@router.patch('/sessions/{sid}/follow-up')
def follow_up(sid:str,data:FollowUpWrite,user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function")):
    from ..validation import parse_dt
    s=_ensure_session(db,user,sid)
    if data.status=='resolved' and s.follow_up_owner==user.id:
        get_child(db,user,s.child_id,True)
        s=db.query(models.Session).filter_by(id=sid).populate_existing().with_for_update().first()
        if s.follow_up_owner!=user.id:raise AppError(409,'FOLLOW_UP_REASSIGNED','This follow-up has been reassigned')
    else:s=_ensure_session(db,user,sid,True)
    from ..services.edit_versions import require_edit_version
    require_edit_version(s,data.expected_edit_version)
    owner=ensure_same_center_user(db,user,data.owner_id,set(STAFF))
    get_child(db,owner,s.child_id)
    if data.status=='resolved' and not (data.resolution or '').strip():raise AppError(422,'VALIDATION_ERROR','Explain how the follow-up was resolved')
    s.follow_up_owner=owner.id;s.follow_up_due=parse_dt(data.due_at,'due_at');s.follow_up_status=data.status;s.follow_up_resolution=data.resolution
    notify(db,owner.id,s,'Session follow-up resolved' if data.status=='resolved' else 'Session follow-up assigned','session_follow_up','follow:'+sid+':'+str(s.updated_at)+':'+data.status+':'+data.due_at)
    db.commit();return session_dict(s,user)

@router.post('/sessions/{sid}/change-requests')
def change_create(sid:str,data:ChangeWrite,user=Depends(require_roles('parent')),db:Session=Depends(get_db,scope="function")):
    from ..validation import parse_dt
    s=_ensure_session(db,user,sid,True);_scheduled(s)
    if datetime.now(timezone.utc)>=aware(s.scheduled_at):raise AppError(409,'SESSION_STARTED','Contact your centre for a session that has already started')
    if not data.reason.strip():raise AppError(422,'VALIDATION_ERROR','Enter a reason')
    from ..services.center_time import booking_start
    requested=booking_start(db,user,{'scheduled_local':data.requested_local,'scheduled_at':data.requested_at}) if data.requested_at or data.requested_local else None
    if data.kind=='reschedule' and (not requested or requested<=datetime.now(timezone.utc)):raise AppError(422,'VALIDATION_ERROR','Choose a future date and time')
    if db.query(models.SessionChangeRequest).filter_by(session_id=sid,parent_id=user.id,status='pending').first():raise AppError(409,'REQUEST_PENDING','A change request is already pending')
    row=models.SessionChangeRequest(center_id=s.center_id,child_id=s.child_id,session_id=sid,parent_id=user.id,kind=data.kind,reason=data.reason.strip(),requested_at=requested)
    db.add(row);db.flush();notify(db,s.center_id,s,'Parent requested a session change','session_change','request:'+row.id)
    return commit_result(db,model_dict(row))

@router.get('/session-change-requests')
def change_list(user=Depends(require_roles('parent',*STAFF)),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.SessionChangeRequest).filter_by(center_id=center_id_for(user)).filter(child_scope(db,user,models.SessionChangeRequest.child_id))
    if user.role=='parent':q=q.filter_by(parent_id=user.id)
    elif user.role in {'therapist','lead_therapist'}:q=q.join(models.Session,models.Session.id==models.SessionChangeRequest.session_id).filter(models.Session.therapist_id==user.id)
    return [_linked_dict(r,user) for r in page.rows(q.order_by(models.SessionChangeRequest.created_at.desc(),models.SessionChangeRequest.id))]

@router.patch('/session-change-requests/{rid}')
def change_decide(rid:str,data:DecisionWrite,user=Depends(require_roles(*STAFF)),db:Session=Depends(get_db,scope="function")):
    from ..contracts import SessionUpdate
    row=db.query(models.SessionChangeRequest).filter_by(id=rid).with_for_update().first()
    if not row:raise AppError(404,'NOT_FOUND','Request not found')
    s=_ensure_session(db,user,row.session_id,True)
    if row.status!='pending':raise AppError(409,'REQUEST_RESOLVED','This request was already resolved')
    # Parent ownership can change while an old request remains pending.
    child=get_child(db,user,s.child_id)
    if child.parent_id!=row.parent_id:raise AppError(409,'FAMILY_CHANGED','The child is no longer linked to this parent')
    row.status=data.status;row.resolution=data.resolution.strip();row.resolved_by=user.id
    if not row.resolution:raise AppError(422,'VALIDATION_ERROR','Enter a decision explanation')
    if data.status=='accepted':
        if datetime.now(timezone.utc)>=aware(s.scheduled_at):raise AppError(409,'SESSION_STARTED','This session has started; record its outcome instead')
        if row.kind=='cancel':cancel_session(db,s)
        else:_update_session(db,user,s.id,SessionUpdate(scheduled_at=aware(row.requested_at).isoformat(),expected_edit_version=aware(s.updated_at).isoformat()))
    notify(db,row.parent_id,s,'Session change request '+data.status,'session_change','decision:'+row.id)
    db.commit();return model_dict(row)
