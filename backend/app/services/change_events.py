"""Transactional tenant/resource versions; events contain no clinical data."""
from sqlalchemy import event, select, or_, inspect
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from .. import models
from ..db import SessionLocal
from .jobs import enqueue_many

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
    if not groups:return
    centers={center for center,_,_ in groups}
    # Read the current audience once after flush. Never cache authorization
    # across transactions or include a former owner from another centre.
    child_ids={child_id for _,child_id,_ in groups if child_id}
    families={}
    if child_ids:
        for child_id,parent_id,therapist_id in db.query(models.Child.id,models.Child.parent_id,
                models.ChildTherapist.therapist_id).outerjoin(models.ChildTherapist,
                models.ChildTherapist.child_id==models.Child.id).filter(models.Child.id.in_(child_ids)):
            families.setdefault(child_id,set()).update({parent_id,therapist_id})
    candidate_ids=set(centers)
    for targets in [*groups.values(),*families.values()]:candidate_ids.update(targets-{None})
    specialist_roles={'lead_therapist','dietician','clinical_psychologist'}
    users=db.query(models.User.id,models.User.center_id,models.User.role,models.User.deleted_at).filter(
        or_(models.User.id.in_(candidate_ids),
            models.User.center_id.in_(centers) & models.User.role.in_(specialist_roles))).all()
    existing_centers={u.id for u in users if u.id in centers}
    active={u.id:u for u in users if u.deleted_at is None}
    specialists={center:{u.id for u in users if u.center_id==center and u.role in specialist_roles}
        for center in centers}
    insert=pg_insert if db.bind.dialect.name=='postgresql' else sqlite_insert
    # Stable row-lock order avoids deadlocks between multi-resource writes.
    keys=[key for key in sorted(groups) if key[0] in existing_centers]
    revisions={}
    for offset in range(0,len(keys),128):
        statement=insert(models.ResourceRevision).values([
            dict(center_id=center,child_id=child_id,resource=resource,revision=1)
            for center,child_id,resource in keys[offset:offset+128]])
        rows=db.execute(statement.on_conflict_do_update(
            index_elements=['center_id','child_id','resource'],
            set_={'revision':models.ResourceRevision.revision+1}
        ).returning(models.ResourceRevision.center_id,models.ResourceRevision.child_id,
            models.ResourceRevision.resource,models.ResourceRevision.revision))
        revisions.update({(row.center_id,row.child_id,row.resource):row.revision for row in rows})
    events=[]
    for center,child_id,resource in keys:
        ids={center,*groups[(center,child_id,resource)],*specialists[center],*families.get(child_id,set())}
        for uid in sorted(ids-{None}):
            user=active.get(uid)
            if not user or (user.center_id!=center and uid!=center):continue
            data={'centerId':center,'childId':child_id or None,'resource':resource,'revision':revisions[(center,child_id,resource)]}
            # Coalesce only this resource. Never lose another child's event.
            events.append(('realtime',{'user_id':uid,'event':'dataChanged','data':data},f'data-change:{uid}:{child_id}:{resource}'))
    enqueue_many(db,events)

@event.listens_for(SessionLocal,'after_rollback')
def _discard(db):db.info.pop('changed',None)
