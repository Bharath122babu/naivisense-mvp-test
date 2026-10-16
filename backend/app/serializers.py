from __future__ import annotations
from datetime import datetime, timezone, date
from sqlalchemy import inspect, func
from sqlalchemy.orm import Session
from . import models

def iso(v):
    if isinstance(v,date) and not isinstance(v,datetime):return v.isoformat()
    if not isinstance(v,datetime): return v
    # SQLite returns naive datetimes even for timezone-aware ORM columns.
    if v.tzinfo is None: v=v.replace(tzinfo=timezone.utc)
    return v.astimezone(timezone.utc).isoformat()

def model_dict(obj, *, omit:tuple[str,...]=()) -> dict:
    if obj is None: return {}
    out={}
    for c in inspect(obj).mapper.column_attrs:
        k=c.key
        if k in omit: continue
        out[k]=iso(getattr(obj,k))
    if "id" in out: out["_id"]=out.pop("id")
    from .services.media_links import signed_url
    for field in ('url','photo_url','degree_certificate_url','identity_proof_url'):
        if field in out:
            link=None if isinstance(obj,models.Video) else signed_url(out[field])
            if link:out[field+'_signed']=link
    return out

def user_dict(u:models.User) -> dict:
    d=model_dict(u,omit=("password_hash",))
    d["is_active"]=u.deleted_at is None
    if u.role!='platform_admin':
        from sqlalchemy.orm import object_session
        db=object_session(u)
        profile=db.get(models.CenterProfile,u.id if u.role=='center_head' else u.center_id) if db else None
        d.update(centreStatus=profile.status if profile else 'pending',centreCode=profile.centre_code if profile else None,
                 centreReason=profile.status_reason if profile else None)
    return d

def child_dict(db:Session,c:models.Child,*,assignments=None,upcoming=None) -> dict:
    d=model_dict(c)
    d["goals"]=d.pop("goals_context",{})
    if assignments is None: assignments=db.query(models.ChildTherapist).filter(models.ChildTherapist.child_id==c.id).all()
    arr=[]
    for a in assignments:
        sessions=upcoming.get((c.id,a.therapist_id),[]) if upcoming is not None else db.query(models.Session).filter(models.Session.child_id==c.id,models.Session.therapist_id==a.therapist_id,models.Session.status=="scheduled",models.Session.end_at>=datetime.now(timezone.utc)).order_by(models.Session.scheduled_at.asc(),models.Session.id).limit(10).all()
        arr.append({"therapist_id":a.therapist_id,"therapy_type":a.therapy_type,"schedule":a.schedule or [],"upcoming_sessions":[{"session_id":s.id,"scheduled_at":iso(s.scheduled_at),"end_at":iso(s.end_at),"mode":s.mode,"status":s.status} for s in sessions]})
    d["therapists"]=arr
    try:
        now=datetime.now(c.dob.tzinfo) if c.dob.tzinfo else datetime.now()
        d["age_years"]=max(0,now.year-c.dob.year-((now.month,now.day)<(c.dob.month,c.dob.day)))
    except Exception: d["age_years"]=0
    from .services.media_links import signed_url
    d['avatar_url']=c.photo_url if signed_url(c.photo_url) else None
    d['avatar_url_signed']=d.get('photo_url_signed')
    return d

def children_dict(db,children):
    if not children:return []
    ids=[c.id for c in children]; assignments={}; upcoming={}
    for a in db.query(models.ChildTherapist).filter(models.ChildTherapist.child_id.in_(ids)).all():
        assignments.setdefault(a.child_id,[]).append(a)
    ranked=db.query(models.Session.id.label('id'),func.row_number().over(partition_by=(models.Session.child_id,models.Session.therapist_id),order_by=(models.Session.scheduled_at,models.Session.id)).label('rank')).filter(models.Session.child_id.in_(ids),models.Session.status=='scheduled',models.Session.end_at>=datetime.now(timezone.utc)).subquery()
    for s in db.query(models.Session).join(ranked,models.Session.id==ranked.c.id).filter(ranked.c.rank<=10).order_by(models.Session.scheduled_at,models.Session.id).all():
        upcoming.setdefault((s.child_id,s.therapist_id),[]).append(s)
    return [child_dict(db,c,assignments=assignments.get(c.id,[]),upcoming=upcoming) for c in children]

PARENT_NOTE_FIELDS={'mood','attention_score','communication_score','motor_score','behavior_score','activities','what_worked','what_didnt_work','homework','follow_up_required','submitted_at','synthetic_generated'}

def session_notes(s,user):
    if user is not None and user.role=='parent':
        if not s.notes_published:return None
        return {k:v for k,v in (s.notes or {}).items() if k in PARENT_NOTE_FIELDS} or None
    return s.notes or None

def session_dict(s:models.Session,user=None,*,names=None) -> dict:
    d=model_dict(s); n=session_notes(s,user) or {}
    d['notes']=n or None
    if user is not None and user.role=='parent':
        for k in ('follow_up_owner','follow_up_resolution','outcome_reason'):d.pop(k,None)
    for k in ["mood","attention_score","communication_score","motor_score","behavior_score","activities","what_worked","what_didnt_work","homework","notes","observations","progress_log","tantrums_observed","resolution_notes","follow_up_required","submitted_at"]:
        if k in n and k!='notes': d[k]=n[k]
    from sqlalchemy.orm import object_session
    db=object_session(s)
    if names is not None:
        d['child_name']=names[0].get(s.child_id);d['therapist_name']=names[1].get(s.therapist_id)
    elif db:
        child=db.get(models.Child,s.child_id);therapist=db.get(models.User,s.therapist_id)
        d['child_name']=child.name if child else None;d['therapist_name']=therapist.name if therapist else None
    d["meetingLink"]=s.meeting_link
    return d


def sessions_dict(db,sessions,user=None):
    """Resolve display names once per page, preserving role-filtered notes."""
    if not sessions:return []
    children=dict(db.query(models.Child.id,models.Child.name).filter(models.Child.id.in_({s.child_id for s in sessions})).all())
    therapists=dict(db.query(models.User.id,models.User.name).filter(models.User.id.in_({s.therapist_id for s in sessions})).all())
    return [session_dict(s,user,names=(children,therapists)) for s in sessions]

def assessment_dict(a:models.Assessment)->dict:
    d=model_dict(a)
    scores=a.domain_scores or {}
    d.update(scores)
    return d

def _plan_dict(p):
    from sqlalchemy.orm import object_session
    from .services.center_time import center_zone,aware
    out=model_dict(p)
    db=object_session(p)
    if db:
        local_now=datetime.now(timezone.utc).astimezone(center_zone(db,p.center_id))
        out['center_utc_offset_seconds']=int(local_now.utcoffset().total_seconds())
        out['today_log_date']=local_now.date().isoformat()
        out['is_expired']=not p.is_active or aware(p.end_date).astimezone(center_zone(db,p.center_id)).date()<local_now.date()
    return out

def home_plan_dict(p:models.HomePlan)->dict: return _plan_dict(p)
def diet_plan_dict(p:models.DietPlan)->dict: return _plan_dict(p)
def ai_draft_dict(d:models.AiDraft)->dict: return model_dict(d)
def concern_dict(c): return model_dict(c)
def goal_dict(g): return model_dict(g)
def diet_request_dict(r): return model_dict(r)
