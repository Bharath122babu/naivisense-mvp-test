"""Transactional tenant/resource versions; events contain no clinical data."""
from sqlalchemy import event, select, or_, inspect
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from .. import models
from ..db import SessionLocal
from .jobs import enqueue

RESOURCES = {
    models.User: ('accounts',), models.CenterProfile: ('accounts',),
    models.TherapistProfile: ('accounts',), models.ParentProfile: ('accounts',),
    models.Child: ('children', 'progress'), models.ChildTherapist: ('access',),
    models.Session: ('sessions',), models.SessionTiming: ('sessions',),
    models.Assessment: ('assessments', 'progress'), models.AiDraft: ('drafts',),
    models.HomePlan: ('home_plan',), models.HomeTaskLog: ('home_logs', 'progress', 'verifications'),
    models.DietPlan: ('diet_plan',), models.MealLog: ('meal_logs', 'progress', 'verifications'),
    models.Verification: ('verifications', 'home_logs', 'meal_logs', 'progress'),
    models.Alert: ('alerts',), models.Concern: ('concerns',), models.Goal: ('goals',),
    models.Review: ('reviews',), models.Video: ('videos',), models.VideoAssignment: ('videos',),
    models.DietRequest: ('diet_requests',), models.Attendance: ('sessions',),
    models.Notification: ('notifications',), models.Payment: ('payments',),
    models.SystemSetting: ('accounts',), models.ChatThread: ('chat',), models.ChatMessage: ('chat',),
    models.SessionFeedback: ('sessions','accounts'), models.SessionChangeRequest: ('sessions',),
    models.KnowledgeDocument: ('knowledge',), models.KnowledgeChunk: ('knowledge',),
}
TRACKED = set(RESOURCES)

def _remember(db,row):
    center=getattr(row,'center_id',None)
    child_id=row.id if isinstance(row,models.Child) else getattr(row,'child_id',None)
    target=row.id if isinstance(row,models.User) else (getattr(row,'user_id',None) or getattr(row,'parent_id',None) or getattr(row,'therapist_id',None))
    if isinstance(row,models.User) and row.role=='center_head':center=row.id
    if isinstance(row,models.CenterProfile):center=row.user_id
    if isinstance(row,models.ChatMessage):
        thread=db.get(models.ChatThread,row.thread_id)
        if thread:center,child_id,target=thread.center_id,thread.child_id,thread.parent_id
    if isinstance(row,(models.Attendance,models.SessionFeedback,models.SessionChangeRequest)) and row.session_id:
        session=db.get(models.Session,row.session_id)
        if session:center,child_id=session.center_id,session.child_id
    if isinstance(row,models.VideoAssignment):
        video=db.get(models.Video,row.video_id)
        if video:center,child_id=video.center_id,video.child_id
    if child_id:
        child=db.get(models.Child,child_id)
        if child:center=center or child.center_id
    if not center:return
    resources=set(RESOURCES[type(row)])
    former=set()
    # Ownership/status changes clear account reads; ordinary edits stay scoped.
    for field in ('parent_id','therapist_id','center_id','deleted_at','role'):
        if hasattr(row,field):
            history=inspect(row).attrs[field].history
            if isinstance(row,(models.User,models.Child)) and history.has_changes():resources.add('access')
            if field in {'parent_id','therapist_id'}:former.update(uid for uid in history.deleted if uid)
    if isinstance(row,models.CenterProfile) and inspect(row).attrs.status.history.has_changes():resources.add('access')
    if isinstance(row,models.ChildTherapist):former.add(row.therapist_id)
    changed=db.info.setdefault('changed',set())
    for resource in resources:
        changed.add((center,child_id,target,resource))
    for uid in former:changed.add((center,child_id,uid,'access'))

@event.listens_for(SessionLocal,'before_flush')
def _collect(db,*_):
    for row in set(db.new)|set(db.dirty)|set(db.deleted):
        if type(row) in TRACKED and (row in db.new or row in db.deleted or db.is_modified(row,include_collections=False)):_remember(db,row)

@event.listens_for(SessionLocal,'do_orm_execute')
def _bulk(state):
    if not (state.is_update or state.is_delete):return
    model=state.bind_mapper.class_ if state.bind_mapper else None
    if model not in TRACKED:return
    for row in state.session.execute(select(model).where(*state.statement._where_criteria)).scalars():
        _remember(state.session,row)
    if model in {models.Child,models.User,models.CenterProfile,models.ChildTherapist}:
        # Bulk statements apply after this hook, so attribute history cannot
        # reliably identify an ownership/status change. Fail safe for access.
        changed=state.session.info.get('changed',set())
        changed.update((*item[:3],'access') for item in list(changed))

@event.listens_for(SessionLocal,'before_commit')
def _queue(db):
    db.flush()
    changed=db.info.pop('changed',set())
    groups={}
    for center,child_id,target,resource in changed:
        groups.setdefault((center,child_id or '',resource),set()).add(target)
    insert=pg_insert if db.bind.dialect.name=='postgresql' else sqlite_insert
    # Stable row-lock order avoids deadlocks between multi-resource writes.
    for (center,child_id,resource),targets in sorted(groups.items()):
        if db.get(models.User,center) is None:continue
        statement=insert(models.ResourceRevision).values(center_id=center,child_id=child_id,resource=resource,revision=1)
        revision=db.execute(statement.on_conflict_do_update(
            index_elements=['center_id','child_id','resource'],
            set_={'revision':models.ResourceRevision.revision+1}
        ).returning(models.ResourceRevision.revision)).scalar_one()
        ids={center,*targets}
        ids.update(uid for (uid,) in db.query(models.User.id).filter_by(center_id=center).filter(models.User.role.in_({'lead_therapist','dietician','clinical_psychologist'})))
        if child_id:
            child=db.get(models.Child,child_id,populate_existing=True)
            if child:ids.add(child.parent_id)
            ids.update(uid for (uid,) in db.query(models.ChildTherapist.therapist_id).filter_by(child_id=child_id))
        recipients=db.query(models.User.id).filter(models.User.id.in_(ids-{None}),models.User.deleted_at.is_(None),or_(models.User.center_id==center,models.User.id==center))
        for (uid,) in recipients:
            data={'centerId':center,'childId':child_id or None,'resource':resource,'revision':revision}
            # Coalesce only this resource. Never lose another child's event.
            enqueue(db,'realtime',{'user_id':uid,'event':'dataChanged','data':data},f'data-change:{uid}:{child_id}:{resource}')

@event.listens_for(SessionLocal,'after_rollback')
def _discard(db):db.info.pop('changed',None)
