"""Deduplicated in-app reminders; no external messaging service is needed."""
from datetime import datetime,timedelta,timezone
from sqlalchemy import func,cast,String,BigInteger,case,literal
from .. import models
from .center_time import aware
from .jobs import enqueue

def sweep(db,now=None):
    now=now or datetime.now(timezone.utc)
    epoch=lambda col: cast(func.floor(func.extract('epoch',col)),BigInteger) if db.bind.dialect.name=='postgresql' else cast(func.strftime('%s',col),BigInteger)
    phase=case((models.Session.scheduled_at<=now+timedelta(hours=1),'1h'),else_='24h')
    key=literal('reminder:')+models.Session.id+literal(':')+cast(epoch(models.Session.scheduled_at),String)+literal(':')+phase
    sent=db.query(models.Job.id).filter(models.Job.dedupe_key==key).exists()
    rows=db.query(models.Session).filter(models.Session.status=='scheduled',models.Session.scheduled_at>now,models.Session.scheduled_at<=now+timedelta(hours=24),~sent).order_by(models.Session.scheduled_at).limit(200)
    for s in rows:
        phase_value='1h' if (aware(s.scheduled_at)-now).total_seconds()<=3600 else '24h'
        enqueue(db,'session_notice',{'session_id':s.id,'scheduled_at':aware(s.scheduled_at).isoformat(),'phase':phase_value},f'reminder:{s.id}:{int(aware(s.scheduled_at).timestamp())}:{phase_value}')
    due_key=literal('follow-up:')+models.Session.id+literal(':')+cast(epoch(models.Session.follow_up_due),String)+literal(':')+models.Session.follow_up_owner
    sent_due=db.query(models.Job.id).filter(models.Job.dedupe_key==due_key).exists()
    for s in db.query(models.Session).filter(models.Session.follow_up_status=='open',models.Session.follow_up_due<=now,models.Session.follow_up_owner.is_not(None),~sent_due).order_by(models.Session.follow_up_due).limit(200):
        enqueue(db,'session_notice',{'session_id':s.id,'phase':'follow_up','owner_id':s.follow_up_owner,'due_at':aware(s.follow_up_due).isoformat()},f'follow-up:{s.id}:{int(aware(s.follow_up_due).timestamp())}:{s.follow_up_owner}')
    db.commit()

def deliver(db,payload):
    from ..routers.session_workflows import notify
    s=db.get(models.Session,payload['session_id'])
    if not s:return
    if payload['phase']=='follow_up':
        if s.follow_up_status!='open' or payload.get('owner_id',s.follow_up_owner)!=s.follow_up_owner or not s.follow_up_owner or not s.follow_up_due or aware(s.follow_up_due).isoformat()!=payload['due_at']:return
        notify(db,s.follow_up_owner,s,'Session follow-up is due','session_follow_up','due:'+s.id+':'+payload['due_at'])
    else:
        if s.status!='scheduled' or aware(s.scheduled_at).isoformat()!=payload['scheduled_at'] or aware(s.scheduled_at)<=datetime.now(timezone.utc):return
        child=db.get(models.Child,s.child_id)
        if not child or child.deleted_at:return
        for uid in {child.parent_id,s.therapist_id}:
            notify(db,uid,s,'Upcoming session reminder','session_reminder','reminder:'+s.id+':'+payload['scheduled_at']+':'+payload['phase'])
    db.commit()
