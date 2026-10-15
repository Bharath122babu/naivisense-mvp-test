"""Commit child-scoped invalidations with writes; send no patient data."""
from sqlalchemy import event, select, or_, inspect
from .. import models
from ..db import SessionLocal
from .jobs import enqueue

TRACKED={models.User,models.CenterProfile,models.TherapistProfile,models.ParentProfile,
    models.Child,models.ChildTherapist,models.Session,models.SessionTiming,
    models.Assessment,models.AiDraft,models.HomePlan,models.HomeTaskLog,
    models.DietPlan,models.MealLog,models.Verification,models.Alert,
    models.Concern,models.Goal,models.Review,models.Video,models.VideoAssignment,
    models.DietRequest,models.Attendance,models.Notification,models.Payment,
    models.SystemSetting,models.ChatThread,models.ChatMessage,models.SessionFeedback,models.SessionChangeRequest}

def _remember(db,row):
    center=getattr(row,'center_id',None)
    child_id=row.id if isinstance(row,models.Child) else getattr(row,'child_id',None)
    target=row.id if isinstance(row,models.User) else getattr(row,'user_id',None)
    if isinstance(row,models.User) and row.role=='center_head':center=row.id
    if isinstance(row,models.CenterProfile):center=row.user_id
    if isinstance(row,models.ChatMessage):
        thread=db.get(models.ChatThread,row.thread_id)
        if thread:center,child_id,target=thread.center_id,thread.child_id,thread.parent_id
    if child_id:
        child=db.get(models.Child,child_id)
        if child:center=center or child.center_id
    if not center:return
    db.info.setdefault('changed',set()).add((center,child_id,target))
    # Refresh former assignees/parents when permissions are removed.
    for field in ('parent_id','therapist_id'):
        if hasattr(row,field):
            history=inspect(row).attrs[field].history
            for uid in history.deleted:
                if uid:db.info['changed'].add((center,child_id,uid))
    if isinstance(row,models.ChildTherapist):db.info['changed'].add((center,child_id,row.therapist_id))

@event.listens_for(SessionLocal,'before_flush')
def _collect(db,*_):
    for row in set(db.new)|set(db.dirty)|set(db.deleted):
        if type(row) in TRACKED and (row in db.new or row in db.deleted or db.is_modified(row,include_collections=False)):_remember(db,row)

@event.listens_for(SessionLocal,'do_orm_execute')
def _bulk(state):
    if not (state.is_update or state.is_delete):return
    model=state.bind_mapper.class_ if state.bind_mapper else None
    if model not in TRACKED:return
    for row in state.session.execute(select(model).where(*state.statement._where_criteria)).scalars():_remember(state.session,row)

@event.listens_for(SessionLocal,'before_commit')
def _queue(db):
    db.flush()
    changed=db.info.pop('changed',set())
    recipients=set()
    for center,child_id,target in changed:
        ids={center,target}
        ids.update(uid for (uid,) in db.query(models.User.id).filter_by(center_id=center).filter(models.User.role.in_({'lead_therapist','dietician','clinical_psychologist'})))
        if child_id:
            child=db.get(models.Child,child_id)
            if child:ids.add(child.parent_id)
            ids.update(uid for (uid,) in db.query(models.ChildTherapist.therapist_id).filter_by(child_id=child_id))
        recipients.update(uid for (uid,) in db.query(models.User.id).filter(models.User.id.in_(ids-{None}),models.User.deleted_at.is_(None),or_(models.User.center_id==center,models.User.id==center)))
    for uid in recipients:enqueue(db,'realtime',{'user_id':uid,'event':'dataChanged','data':{}},f'data-change:{uid}')

@event.listens_for(SessionLocal,'after_rollback')
def _discard(db):db.info.pop('changed',None)
