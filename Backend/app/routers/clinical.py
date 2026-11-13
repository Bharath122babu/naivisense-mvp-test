from __future__ import annotations
from pathlib import Path
import math,json,re
from datetime import date, datetime, time, timezone, timedelta
from fastapi import APIRouter, Body, Depends, Query, UploadFile, File, Form,Request
from typing import Literal
from ..services.media_cache import CachedMediaResponse
from sqlalchemy.orm import Session
from sqlalchemy import func, and_, or_
from ..pagination import Page
from ..db import get_db
from ..config import get_settings
from ..write_contracts import AlertWrite,AttendanceWrite,ConcernWrite,DietRequestWrite,GoalWrite,NotificationWrite,ReviewWrite
from .. import models
from ..security import get_current_user, require_roles
from ..tenancy import get_child, center_id_for, ensure_same_center_user, child_scope
from ..serializers import session_notes, model_dict, concern_dict, goal_dict, diet_request_dict, session_dict, sessions_dict, with_pending_attendance
from ..validation import req_str, parse_dt, bounded_num, ensure_list, ensure_dict, opt_str
from ..errors import AppError
from ..contracts import PaymentCreate
from ..operations import OperationRoute, commit_result
from ..services.jobs import enqueue
from ..services.storage import commit_upload
from ..services.storage import save_upload_sync, media_path, SAFE_VIDEO

alerts_router=APIRouter(prefix="/alerts",tags=["alerts"],route_class=OperationRoute)
concerns_router=APIRouter(prefix="/concerns",tags=["concerns"],route_class=OperationRoute)
goals_router=APIRouter(prefix="/goals",tags=["goals"],route_class=OperationRoute)
reviews_router=APIRouter(prefix="/reviews",tags=["reviews"],route_class=OperationRoute)
notifications_router=APIRouter(prefix="/notifications",tags=["notifications"],route_class=OperationRoute)
diet_requests_router=APIRouter(prefix="/diet-requests",tags=["diet-requests"],route_class=OperationRoute)
payments_router=APIRouter(prefix="/payments",tags=["payments"],route_class=OperationRoute)
verification_router=APIRouter(prefix="/verification",tags=["verification"])
attendance_router=APIRouter(prefix="/attendance",tags=["attendance"])
reports_router=APIRouter(prefix="/reports",tags=["reports"])
parent_router=APIRouter(prefix="/parent",tags=["parent"])
settings_router=APIRouter(prefix="/settings",tags=["settings"])
videos_router=APIRouter(prefix="/videos",tags=["videos"],route_class=OperationRoute)
media_router=APIRouter(prefix="/media",tags=["media"])

def _item(db,cls,user,i):
    if not i: raise AppError(404,"NOT_FOUND","Record not found")
    x=db.get(cls,i)
    if not x or getattr(x,"center_id",None)!=center_id_for(user): raise AppError(404,"NOT_FOUND","Record not found")
    if getattr(x,"child_id",None): get_child(db,user,x.child_id)
    return x


def _revision_history(db, user, cls, record_id, page):
    from ..security import decrypt_secret
    row = _item(db, cls, user, record_id)
    records = page.rows(db.query(models.ClinicalRevision).filter_by(
        center_id=center_id_for(user), resource=cls.__tablename__, resource_id=row.id
    ).order_by(models.ClinicalRevision.created_at.desc()))
    return [{**model_dict(item, omit=('snapshot_encrypted',)),
             'content': json.loads(decrypt_secret(item.snapshot_encrypted))} for item in records]


@goals_router.get('/{i}/history')
def goal_history(i: str, user=Depends(require_roles('center_head','therapist','lead_therapist')),
                 db: Session=Depends(get_db, scope='function'), page: Page=Depends()):
    return _revision_history(db,user,models.Goal,i,page)


@reviews_router.get('/{i}/history')
def review_history(i: str, user=Depends(require_roles('center_head','therapist','lead_therapist')),
                   db: Session=Depends(get_db, scope='function'), page: Page=Depends()):
    return _revision_history(db,user,models.Review,i,page)

def _child_param(data,query=None):
    return (data or {}).get("child_id") or (data or {}).get("childId") or query


def _query_alias(current, legacy, name):
    if current is not None and legacy is not None and current != legacy:
        raise AppError(422, 'CONFLICTING_FILTERS', f'Supply one consistent {name} filter')
    return current if current is not None else legacy


def _notify_team(db,child,user,kind):
    if user.role!='parent':return
    ids={child.center_id}
    ids.update(uid for (uid,) in db.query(models.ChildTherapist.therapist_id).filter_by(child_id=child.id))
    for (uid,) in db.query(models.User.id).filter(models.User.id.in_(ids),models.User.deleted_at.is_(None)):
        db.add(models.Notification(center_id=child.center_id,user_id=uid,type=kind,title='New parent '+kind,body='A parent has raised an item for clinical review.',data={'child_id':child.id}))

def _setting_key(key):
    if not re.fullmatch(r'[a-z0-9_.-]{1,120}',key):raise AppError(422,'VALIDATION_ERROR','Invalid setting key')

# Alerts
@alerts_router.post("")
def alert_create(
    data: AlertWrite = Body(...),
    user=Depends(require_roles("parent", "therapist", "lead_therapist", "clinical_psychologist", "center_head")),
    db: Session = Depends(get_db, scope="function"),
):
    data = data.model_dump(mode='json', exclude_unset=True)
    cid = _child_param(data)
    c = get_child(db, user, cid, True)
    source = "parent" if user.role == "parent" else user.role
    severity = str(data.get("severity", "medium"))
    priority = str(data.get("priority", "normal"))
    if severity not in {"low", "medium", "high", "critical"}:
        raise AppError(422, "VALIDATION_ERROR", "Invalid alert severity")
    if priority not in {"low", "normal", "high", "urgent"}:
        raise AppError(422, "VALIDATION_ERROR", "Invalid alert priority")
    linked = data.get("linked_video_id")
    if linked:
        video = _item(db, models.Video, user, linked)
        if video.child_id and video.child_id != c.id:
            raise AppError(422, "VALIDATION_ERROR", "Linked video belongs to another child")
    a = models.Alert(
        center_id=c.center_id, child_id=c.id, raised_by=user.id,
        type=req_str(data, "type", 1, 40), description=req_str(data, "description", 1, 5000),
        severity=severity, priority=priority, category=str(data.get("category", "other"))[:40],
        source=source, status="open", linked_video_id=linked,
    )
    db.add(a)
    db.flush()
    _notify_team(db, c, user, "alert")
    return commit_result(db, model_dict(a))
@alerts_router.get("")
def alert_list(childId:str|None=None,status:str|None=None,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.Alert).filter(models.Alert.center_id==center_id_for(user),child_scope(db,user,models.Alert.child_id));
    if childId: get_child(db,user,childId); q=q.filter(models.Alert.child_id==childId)
    if user.role=="parent": q=q.filter(models.Alert.raised_by==user.id)
    if status:q=q.filter(models.Alert.status==status)
    return [model_dict(x) for x in page.rows(q.order_by(models.Alert.created_at.desc()))]
@alerts_router.patch("/{i}")
def alert_update(
    i: str,
    data: AlertWrite = Body(...),
    user=Depends(require_roles("therapist", "center_head", "lead_therapist", "clinical_psychologist")),
    db: Session = Depends(get_db, scope="function"),
):
    data = data.model_dump(mode='json', exclude_unset=True)
    a = _item(db, models.Alert, user, i)
    get_child(db, user, a.child_id, True)
    a = db.query(models.Alert).filter_by(id=a.id).populate_existing().with_for_update().one()
    for k in ["status", "priority", "severity", "resolution_note"]:
        if k in data:
            setattr(a, k, data[k])
    now = datetime.now(timezone.utc)
    if a.status == "resolved":
        a.resolved_by = user.id
        a.resolved_at = now
    elif a.status == "seen":
        if not a.acknowledged_at:
            a.acknowledged_at = now
        a.resolved_by = None
        a.resolved_at = None
    elif a.status == "open":
        a.resolved_by = None
        a.resolved_at = None
    db.add(models.AuditEvent(actor_id=user.id, center_id=a.center_id, action="alert.updated", target_id=a.id, details={"status": a.status}))
    db.commit()
    return model_dict(a)

# Concerns
@concerns_router.post("")
def concern_create(data:ConcernWrite=Body(...),user=Depends(require_roles("parent","therapist","clinical_psychologist","lead_therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    c=get_child(db,user,_child_param(data),True); x=models.Concern(center_id=c.center_id,child_id=c.id,created_by=user.id,created_by_role=user.role,category=req_str(data,"category",1,40),description=req_str(data,"description",1,5000)); db.add(x); db.flush();_notify_team(db,c,user,"concern");return commit_result(db,concern_dict(x))
@concerns_router.get("")
def concern_list(childId:str|None=None,status:str|None=None,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.Concern).filter(models.Concern.center_id==center_id_for(user),child_scope(db,user,models.Concern.child_id));
    if childId:get_child(db,user,childId); q=q.filter(models.Concern.child_id==childId)
    if user.role=="parent": q=q.filter(models.Concern.created_by==user.id)
    if status:q=q.filter(models.Concern.status==status)
    return [concern_dict(x) for x in page.rows(q.order_by(models.Concern.created_at.desc()))]
@concerns_router.get("/{i}")
def concern_get(i:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    x=_item(db,models.Concern,user,i); get_child(db,user,x.child_id)
    return concern_dict(x)
@concerns_router.patch("/{i}")
def concern_update(
    i: str,
    data: ConcernWrite = Body(...),
    user=Depends(require_roles("therapist", "center_head", "lead_therapist", "clinical_psychologist")),
    db: Session = Depends(get_db, scope="function"),
):
    data = data.model_dump(mode='json', exclude_unset=True)
    x = _item(db, models.Concern, user, i)
    get_child(db, user, x.child_id, True)
    x = db.query(models.Concern).filter_by(id=x.id).populate_existing().with_for_update().one()
    if "status" in data:
        x.status = data["status"]
    if "resolution" in data:
        x.resolution = data["resolution"]
    if x.status in {"resolved", "dismissed"}:
        x.resolved_by = user.id
        x.resolved_at = datetime.now(timezone.utc)
    else:
        x.resolved_by = None
        x.resolved_at = None
    db.add(models.AuditEvent(actor_id=user.id, center_id=x.center_id, action="concern.updated", target_id=x.id, details={"status": x.status}))
    db.commit()
    return concern_dict(x)

# Goals
@goals_router.post("")
def goal_create(data:GoalWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist","clinical_psychologist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    c=get_child(db,user,_child_param(data),True)
    status=str(data.get("status","proposed"))
    now=datetime.now(timezone.utc)
    accepted_by=user.id if status in {"accepted","active"} else None
    accepted_at=now if status in {"accepted","active"} else None
    g=models.Goal(center_id=c.center_id,child_id=c.id,created_by=user.id,title=req_str(data,"title",1,200),description=opt_str(data,"description",5000),priority=int(bounded_num(data.get("priority",0),"priority",0,10,True)),status=status,accepted_by=accepted_by,accepted_at=accepted_at,target_date=parse_dt(data["target_date"],"target_date") if data.get("target_date") else None)
    db.add(g); db.flush(); return commit_result(db,goal_dict(g))
@goals_router.get("")
def goal_list(childId:str=Query(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,user,childId)
    query=db.query(models.Goal).filter_by(child_id=childId)
    if user.role=='parent':query=query.filter(models.Goal.status.in_({'accepted','active','completed'}))
    return [goal_dict(x) for x in page.rows(query.order_by(models.Goal.priority.desc(),models.Goal.created_at.desc(),models.Goal.id))]
@goals_router.patch("/{i}")
def goal_update(i:str,data:GoalWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist","clinical_psychologist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    g=_item(db,models.Goal,user,i); get_child(db,user,g.child_id,True)
    from ..services.clinical_history import require_version
    db.refresh(g); require_version(g,data.get("expected_version"))
    if "title" in data: g.title=req_str(data,"title",1,200)
    if "description" in data: g.description=opt_str(data,"description",5000)
    if "priority" in data: g.priority=int(bounded_num(data["priority"],"priority",0,10,True))
    if "status" in data:
        if data["status"] not in {"proposed","accepted","active","paused","completed","archived"}: raise AppError(422,"VALIDATION_ERROR","Invalid goal status")
        g.status=data["status"]
    if "target_date" in data: g.target_date=parse_dt(data["target_date"],"target_date") if data["target_date"] else None
    if g.status in {"accepted","active"} and not g.accepted_at:g.accepted_by=user.id;g.accepted_at=datetime.now(timezone.utc)
    db.commit();return goal_dict(g)

# Reviews
def _published_review_notice(db,review):
    child=db.get(models.Child,review.child_id)
    if child:db.add(models.Notification(center_id=review.center_id,user_id=child.parent_id,type='review_published',title='A progress review is available',body='Open your child history to read the published review.',data={'child_id':child.id,'review_id':review.id}))

@reviews_router.post("")
def review_create(data:ReviewWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist","clinical_psychologist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    c=get_child(db,user,_child_param(data),True); start=parse_dt(data.get("period_start"),"period_start"); end=parse_dt(data.get("period_end"),"period_end")
    if end<start: raise AppError(422,"VALIDATION_ERROR","period_end must be on or after period_start")
    video_ids=ensure_list(data.get("video_ids",[]),"video_ids",50)
    for vid in video_ids:
        v=_item(db,models.Video,user,str(vid))
        if v.child_id and v.child_id!=c.id: raise AppError(422,"VALIDATION_ERROR","Review video belongs to another child")
    assessment_id=data.get("assessment_id")
    if assessment_id:
        a=db.get(models.Assessment,assessment_id)
        if not a or a.center_id!=c.center_id or a.child_id!=c.id: raise AppError(422,"VALIDATION_ERROR","Invalid assessment linkage")
    status=str(data.get("status","draft"))
    if status not in {"draft","published","archived"}: raise AppError(422,"VALIDATION_ERROR","Invalid review status")
    r=models.Review(center_id=c.center_id,child_id=c.id,review_type=str(data.get("review_type","monthly"))[:20],created_by=user.id,period_start=start,period_end=end,text_observations=req_str(data,"text_observations",1,10000),admin_notes=opt_str(data,"admin_notes",10000),video_ids=video_ids,assessment_id=assessment_id,status=status); db.add(r); db.flush();
    if r.status=='published':_published_review_notice(db,r)
    return commit_result(db,model_dict(r))
@reviews_router.get("")
def review_list(childId:str=Query(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,user,childId); q=db.query(models.Review).filter_by(child_id=childId); 
    if user.role=="parent":q=q.filter(models.Review.status=="published")
    return [model_dict(x,omit=("admin_notes",) if user.role=="parent" else ()) for x in page.rows(q.order_by(models.Review.created_at.desc()))]
@reviews_router.patch("/{i}")
def review_update(i:str,data:ReviewWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist","clinical_psychologist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    r=_item(db,models.Review,user,i); c=get_child(db,user,r.child_id,True)
    from ..services.clinical_history import require_version
    db.refresh(r); require_version(r,data.get('expected_version'));was_published=r.status=='published'
    if "review_type" in data: r.review_type=req_str(data,"review_type",1,20)
    if "text_observations" in data: r.text_observations=req_str(data,"text_observations",1,10000)
    if "admin_notes" in data: r.admin_notes=opt_str(data,"admin_notes",10000)
    if "video_ids" in data:
        vids=ensure_list(data["video_ids"],"video_ids",50)
        for vid in vids:
            v=_item(db,models.Video,user,str(vid))
            if v.child_id and v.child_id!=c.id: raise AppError(422,"VALIDATION_ERROR","Review video belongs to another child")
        r.video_ids=vids
    if "assessment_id" in data:
        aid=data["assessment_id"]
        if aid:
            a=db.get(models.Assessment,aid)
            if not a or a.center_id!=c.center_id or a.child_id!=c.id: raise AppError(422,"VALIDATION_ERROR","Invalid assessment linkage")
        r.assessment_id=aid
    if "status" in data:
        if data["status"] not in {"draft","published","archived"}: raise AppError(422,"VALIDATION_ERROR","Invalid review status")
        r.status=data["status"]
    if r.status=='published' and not was_published:_published_review_notice(db,r)
    db.commit();return model_dict(r)

# Notifications
@notifications_router.post("")
def notif_create(data:NotificationWrite=Body(...),user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    uid=req_str(data,"user_id",24,24); ensure_same_center_user(db,user,uid); n=models.Notification(center_id=user.id,user_id=uid,type=str(data.get("type","general")),title=req_str(data,"title",1,200),body=req_str(data,"body",1,5000),data=data.get("data") or {});db.add(n);db.flush();return commit_result(db,model_dict(n))
@notifications_router.get("")
def notif_list(user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    from ..services.delivery_access import permitted
    return [model_dict(x) for x in page.rows(db.query(models.Notification).filter_by(user_id=user.id).order_by(models.Notification.created_at.desc(),models.Notification.id)) if permitted(db,user,x.data)]
@notifications_router.patch("/{i}/read")
def notif_read(i:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    n=db.get(models.Notification,i)
    if not n or n.user_id!=user.id:raise AppError(404,"NOT_FOUND","Notification not found")
    from ..services.delivery_access import permitted
    if not permitted(db,user,n.data):raise AppError(404,'NOT_FOUND','Notification not found')
    n.read=True;db.commit();return model_dict(n)

# Diet requests
@diet_requests_router.post("")
def dr_create(data:DietRequestWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist","clinical_psychologist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    c=get_child(db,user,_child_param(data),True); aid=data.get("assigned_dietician_id")
    if aid:ensure_same_center_user(db,user,aid,{"dietician"})
    r=models.DietRequest(center_id=c.center_id,child_id=c.id,requested_by=user.id,requested_by_role=user.role,assigned_dietician_id=aid,reason=req_str(data,"reason",1,5000),status="requested",notes=data.get("notes"));db.add(r);db.flush();return commit_result(db,diet_request_dict(r))
@diet_requests_router.get("")
def dr_list(childId:str|None=None,user=Depends(require_roles("therapist","center_head","dietician","lead_therapist","clinical_psychologist")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.DietRequest).filter(models.DietRequest.center_id==center_id_for(user),child_scope(db,user,models.DietRequest.child_id));
    if childId:get_child(db,user,childId);q=q.filter(models.DietRequest.child_id==childId)
    if user.role=="dietician":q=q.filter((models.DietRequest.assigned_dietician_id==user.id)|(models.DietRequest.assigned_dietician_id.is_(None)))
    return [diet_request_dict(x) for x in page.rows(q.order_by(models.DietRequest.created_at.desc()))]
@diet_requests_router.patch("/{i}")
def dr_update(i:str,data:DietRequestWrite=Body(...),user=Depends(require_roles("center_head","dietician")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    r=_item(db,models.DietRequest,user,i)
    r=db.query(models.DietRequest).filter_by(id=r.id).populate_existing().with_for_update().one()
    get_child(db,user,r.child_id,True)
    if user.role=="dietician" and r.assigned_dietician_id not in {None,user.id}:raise AppError(403,"FORBIDDEN","Request assigned to another dietician")
    if "assigned_dietician_id" in data:
        if user.role!="center_head":raise AppError(403,"FORBIDDEN","Only center head can assign dieticians")
        ensure_same_center_user(db,user,data["assigned_dietician_id"],{"dietician"});r.assigned_dietician_id=data["assigned_dietician_id"]
    if user.role=="dietician" and r.assigned_dietician_id is None and data.get("status") in {"accepted","in_progress","completed"}:
        r.assigned_dietician_id=user.id
    for k in ["status","notes"]:
        if k in data:setattr(r,k,data[k])
    db.commit();return diet_request_dict(r)

# Payments
@payments_router.get("/summary")
def payment_summary(currency:str=Query('INR',pattern=r'^[A-Za-z]{3}$'),user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    # Never add unlike currencies. Legacy totals describe the selected currency;
    # the explicit groups retain visibility of other ledger currencies.
    rows=db.query(models.Payment.currency,models.Payment.status,func.sum(models.Payment.amount_paise),func.count()).filter_by(center_id=user.id).group_by(models.Payment.currency,models.Payment.status).all()
    def empty(code):
        return {'currency':code,'total_paid_paise':0,'total_pending_paise':0,'total_refunded_paise':0,'count':0,'pending_payments':0}
    groups={}
    for code,status,amount,count in rows:
        group=groups.setdefault(code,empty(code));group['count']+=count
        if status in {'paid','pending','refunded'}:group['total_'+status+'_paise']+=int(amount or 0)
        if status=='pending':group['pending_payments']+=count
    selected=groups.get(currency.upper(),empty(currency.upper())).copy()
    selected.update(total_payments=selected['count'],total_collected_paise=selected['total_paid_paise'],totals_by_currency={key:groups[key] for key in sorted(groups)})
    return selected
@payments_router.get("")
def payment_list(parentId:str|None=None,childId:str|None=None,status:Literal['pending','paid','failed','refunded']|None=None,parent_id:str|None=None,child_id:str|None=None,user=Depends(require_roles("center_head","parent")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    parentId=_query_alias(parentId,parent_id,'parent');childId=_query_alias(childId,child_id,'child')
    q=db.query(models.Payment).filter_by(center_id=center_id_for(user));
    if user.role=="parent":
        if parentId and parentId!=user.id:raise AppError(403,'FORBIDDEN','Payment filter must reference your own family')
        q=q.filter_by(parent_id=user.id)
    elif parentId:
        ensure_same_center_user(db,user,parentId,{"parent"});q=q.filter_by(parent_id=parentId)
    if childId:get_child(db,user,childId);q=q.filter_by(child_id=childId)
    if status:q=q.filter_by(status=status)
    return [model_dict(x) for x in page.rows(q.order_by(models.Payment.created_at.desc()))]
@payments_router.post("")
def payment_create(data:PaymentCreate=Body(...),user=Depends(require_roles("center_head","parent")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    parent_id=user.id if user.role=="parent" else data.get("parent_id")
    if not isinstance(parent_id,str): raise AppError(422,"VALIDATION_ERROR","parent_id is required")
    ensure_same_center_user(db,user,parent_id,{"parent"})
    child_id=data.get("child_id")
    child=None
    if child_id:
        child=get_child(db,user,child_id)
        if child.parent_id!=parent_id:raise AppError(422,"VALIDATION_ERROR","Child does not belong to parent")
    sid=data.get("session_id")
    if sid:
        session=db.get(models.Session,sid)
        if not session or session.center_id!=center_id_for(user):raise AppError(422,"VALIDATION_ERROR","Invalid session linkage")
        session_child=db.get(models.Child,session.child_id)
        if not session_child or session_child.parent_id!=parent_id:raise AppError(422,"VALIDATION_ERROR","Session does not belong to parent")
        if child_id and session.child_id!=child_id:raise AppError(422,"VALIDATION_ERROR","Session does not belong to child")
        child_id=session.child_id
    status=str(data.get("status","pending"))
    if status not in {"pending","paid","failed","refunded"}: raise AppError(422,"VALIDATION_ERROR","Invalid payment status")
    if user.role=="parent" and (status!="pending" or any(k in data for k in ("razorpay_order_id","razorpay_payment_id","paid_at"))):
        raise AppError(403,"FORBIDDEN","Only the center head can reconcile payment status")
    p=models.Payment(center_id=center_id_for(user),parent_id=parent_id,child_id=child_id,session_id=sid,type=str(data.get("type","other"))[:32],amount_paise=int(bounded_num(data.get("amount_paise"),"amount_paise",1,100000000,True)),currency=str(data.get("currency","INR"))[:8].upper(),status="pending",notes=opt_str(data,"notes",5000));db.add(p);db.flush()
    db.add(models.AuditEvent(actor_id=user.id,center_id=p.center_id,action="payment.created",target_id=p.id,details={"status":"pending","amount_paise":p.amount_paise}))
    return commit_result(db,model_dict(p))
@payments_router.patch("/{i}/status")
def payment_status(i:str,data:dict=Body(...),user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    p=_item(db,models.Payment,user,i); st=data.get("status")
    p=db.query(models.Payment).filter_by(id=p.id,center_id=user.id).populate_existing().with_for_update().one()
    if st not in {"pending","paid","failed","refunded"}:raise AppError(422,"VALIDATION_ERROR","Invalid payment status")
    # Manual reconciliation is an authorized center-head action, not proof of a provider transaction.
    previous=p.status
    allowed={"pending":{"paid","failed"},"failed":{"pending"},"paid":{"refunded"},"refunded":set()}
    if st!=previous and st not in allowed.get(previous,set()):raise AppError(409,"INVALID_PAYMENT_STATE","This payment transition is not allowed")
    for field in ("razorpay_order_id","razorpay_payment_id"):
        if field in data:
            value=opt_str(data,field,120)
            if value and db.query(models.Payment).filter(getattr(models.Payment,field)==value,models.Payment.id!=p.id).first():raise AppError(409,"CONFLICT","Provider transaction is already linked to a payment")
            setattr(p,field,value)
    p.status=st;p.paid_at=datetime.now(timezone.utc) if st=="paid" and previous!="paid" else p.paid_at if st in {"paid","refunded"} else None
    db.add(models.AuditEvent(actor_id=user.id,center_id=p.center_id,action="payment.reconciled",target_id=p.id,details={"previous_status":previous,"status":st,"source":"manual_center_head"}))
    db.commit();return model_dict(p)

# Verification
@verification_router.get("/pending")
def verify_pending(user=Depends(require_roles("center_head","therapist","lead_therapist")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.Verification).filter_by(center_id=center_id_for(user),status="pending").filter(child_scope(db,user,models.Verification.child_id))
    rows=page.rows(q.order_by(models.Verification.created_at.asc(),models.Verification.id))
    center=center_id_for(user)
    log_models={'home':models.HomeTaskLog,'diet':models.MealLog,'attendance':models.Attendance}
    logs={kind:{log.id:log for log in db.query(model).filter(model.center_id==center,
        model.id.in_([row.log_id for row in rows if row.log_type==kind])).all()}
        for kind,model in log_models.items()}
    homes={plan.id:plan for plan in db.query(models.HomePlan).filter(models.HomePlan.center_id==center,
        models.HomePlan.id.in_([log.home_plan_id for log in logs['home'].values()])).all()}
    diets={plan.id:plan for plan in db.query(models.DietPlan).filter(models.DietPlan.center_id==center,
        models.DietPlan.id.in_([log.diet_plan_id for log in logs['diet'].values()])).all()}
    sessions={session.id:session for session in db.query(models.Session).filter(models.Session.center_id==center,
        models.Session.id.in_([log.session_id for log in logs['attendance'].values() if log.session_id])).all()}
    result=[]
    from ..services.media_links import signed_url
    for row in rows:
        log=logs.get(row.log_type,{}).get(row.log_id)
        detail={}
        if log and log.child_id==row.child_id:
            detail={'notes':log.notes,'status':log.status,'occurrence_date':str(getattr(log,'log_date',None) or getattr(log,'date',None) or log.created_at)}
            if row.log_type in {'home','diet'}:
                home=row.log_type=='home'
                plan=homes.get(log.home_plan_id) if home else diets.get(log.diet_plan_id)
                key='task_id' if home else 'meal_id'
                entries=(plan.tasks if home else plan.meals) if plan and plan.child_id==row.child_id else []
                item=next((item for item in entries or [] if str(item.get(key))==str(getattr(log,key))),{})
                detail['title']=item.get('title') or item.get('name') or 'Historical care item'
                detail['instructions']=item.get('instructions') or []
                detail['evidence_url']=signed_url(log.evidence_url,db=db) if home and log.evidence_url else None
            else:
                session=sessions.get(log.session_id)
                detail['title']='Session attendance'
                detail['session_at']=str(session.scheduled_at) if session and session.child_id==row.child_id else None
        result.append({**model_dict(row),'submission':detail})
    return result
@verification_router.post("/{log_id}")
def verify(log_id:str,data:dict=Body(...),user=Depends(require_roles("center_head","therapist","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    v=db.query(models.Verification).filter_by(center_id=center_id_for(user),log_id=log_id).first()
    if not v:raise AppError(404,"NOT_FOUND","Verification item not found")
    get_child(db,user,v.child_id,True)
    # Match parent undo/evidence lock order: child -> log -> verification.
    # Reload after acquiring locks so a concurrent undo cannot be reviewed as
    # though its deleted row still existed in the identity map.
    log_model={'home':models.HomeTaskLog,'diet':models.MealLog,'attendance':models.Attendance}.get(v.log_type)
    if log_model is None:raise AppError(409,'INVALID_VERIFICATION','Unsupported verification item')
    log=db.query(log_model).filter_by(id=v.log_id,center_id=v.center_id,child_id=v.child_id).populate_existing().with_for_update().first()
    if not log:raise AppError(404,'NOT_FOUND','The record awaiting review no longer exists')
    v=db.query(models.Verification).filter_by(id=v.id).populate_existing().with_for_update().first()
    if not v:raise AppError(404,'NOT_FOUND','Verification item no longer exists')
    st=data.get("status")
    if st not in {"approved","rejected"}:raise AppError(422,"VALIDATION_ERROR","status must be approved or rejected")
    remarks=opt_str(data,'remarks',5000)
    if v.status==st and v.remarks==remarks:return model_dict(v)
    if v.status!='pending':
        if not data.get('correction_reason'):
            raise AppError(409,'ALREADY_REVIEWED','This submission has already been reviewed. Refresh before making a correction.')
        reason=req_str(data,'correction_reason',5,1000)
        db.info['clinical_correction_reason']=reason
    v.status=st;v.remarks=opt_str(data,"remarks",5000);v.verified_by=user.id;v.verified_at=datetime.now(timezone.utc)
    if v.log_type in {'home','diet'}:log.status=st
    db.add(models.AuditEvent(actor_id=user.id,center_id=v.center_id,action='verification.reviewed',target_id=v.id,details={'log_id':v.log_id,'log_type':v.log_type,'status':st}))
    db.commit();return model_dict(v)


@verification_router.get('/{log_id}/history')
def verification_history(log_id:str,user=Depends(require_roles('center_head','therapist','lead_therapist')),
        db:Session=Depends(get_db,scope='function'),page:Page=Depends()):
    row=db.query(models.Verification).filter_by(center_id=center_id_for(user),log_id=log_id).first()
    if not row:raise AppError(404,'NOT_FOUND','Verification item not found')
    return _revision_history(db,user,models.Verification,row.id,page)

# Attendance
def _distance_m(lat1,lon1,lat2,lon2):
    R=6371000; p1=math.radians(lat1);p2=math.radians(lat2);dp=math.radians(lat2-lat1);dl=math.radians(lon2-lon1);a=math.sin(dp/2)**2+math.cos(p1)*math.cos(p2)*math.sin(dl/2)**2;return 2*R*math.asin(math.sqrt(min(1,max(0,a))))
@attendance_router.post("/parent-checkin")
def parent_checkin(data:AttendanceWrite=Body(...),user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    sid=req_str(data,"session_id",24,24);s=db.get(models.Session,sid)
    if not s:raise AppError(404,"NOT_FOUND","Session not found")
    c=get_child(db,user,s.child_id,True)
    s=db.query(models.Session).filter_by(id=sid).populate_existing().with_for_update().one()
    now=datetime.now(timezone.utc); start=s.scheduled_at if s.scheduled_at.tzinfo else s.scheduled_at.replace(tzinfo=timezone.utc);end=s.end_at if s.end_at.tzinfo else s.end_at.replace(tzinfo=timezone.utc)
    if s.status not in {'scheduled','completed'} or now<start-timedelta(minutes=30) or now>end+timedelta(hours=2):raise AppError(409,"CHECKIN_WINDOW_CLOSED","Attendance can only be marked around the scheduled session")
    if db.query(models.Attendance).filter_by(session_id=s.id).first():raise AppError(409,"CONFLICT","Attendance already marked")
    loc=ensure_dict(data.get("location"),"location")
    source="online" if s.mode=="online" else "geo"
    if s.mode=="offline" and (loc.get("lat") is None or loc.get("lng") is None):
        raise AppError(422,"LOCATION_REQUIRED","Location is required for an offline-session check-in")
    if loc.get("lat") is not None or loc.get("lng") is not None:
        lat=bounded_num(loc.get("lat"),"latitude",-90,90); lng=bounded_num(loc.get("lng"),"longitude",-180,180)
        cp=db.get(models.CenterProfile,c.center_id)
        if not cp or cp.latitude is None or cp.longitude is None: raise AppError(409,"CENTER_LOCATION_UNAVAILABLE","Center location is not configured")
        dist=_distance_m(lat,lng,cp.latitude,cp.longitude)
        if dist>cp.geofence_m:raise AppError(403,"OUTSIDE_GEOFENCE","You are outside the center check-in radius",{"distance_m":round(dist)})
        loc={"lat":lat,"lng":lng}; source="geo"
    a=models.Attendance(center_id=c.center_id,child_id=c.id,session_id=s.id,date=now,status="present",marked_by=user.id,source=source,location=loc,notes=data.get("notes"));db.add(a);db.flush();db.add(models.Verification(center_id=c.center_id,log_id=a.id,log_type="attendance",child_id=c.id));db.commit();return model_dict(a)
@attendance_router.patch("/update-status")
def attendance_update(data:AttendanceWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    bulk=data.get('attendance_ids')
    if bulk is not None and (data.get('attendance_id') or data.get('id')):
        raise AppError(422,'CONFLICTING_RECORDS','Use attendance_ids or one attendance_id, not both')
    single=_query_alias(data.get('attendance_id'),data.get('id'),'attendance')
    ids=sorted(set(bulk if bulk is not None else [single])) if bulk is not None or single else []
    if not ids:raise AppError(422,'VALIDATION_ERROR','Supply an attendance record')
    st=data.get('status','present' if bulk is not None else None)
    if st not in {"present","absent","late"}:raise AppError(422,"VALIDATION_ERROR","Invalid attendance status")
    # Validate the complete batch before changing anything. A foreign ID must
    # not leave the authorized half of a legacy bulk request partly changed.
    child_ids=set();session_ids=set()
    for ident in ids:
        item=_item(db,models.Attendance,user,ident)
        child_ids.add(item.child_id)
        if item.session_id:session_ids.add(item.session_id)
        elif user.role=='therapist':raise AppError(403,'FORBIDDEN','Only centre supervisors can correct unlinked attendance')
        if data.get('session_id') and item.session_id!=data['session_id']:
            raise AppError(422,'SESSION_MISMATCH','Attendance does not belong to the supplied session')
    for cid in sorted(child_ids):get_child(db,user,cid,True)
    for session in db.query(models.Session).filter(models.Session.id.in_(session_ids)).order_by(models.Session.id).populate_existing().with_for_update():
        if user.role=='therapist' and session.therapist_id!=user.id:
            raise AppError(403,'FORBIDDEN','Only the session clinician or centre supervisors can correct attendance')
    rows=db.query(models.Attendance).filter(models.Attendance.id.in_(ids),models.Attendance.center_id==center_id_for(user)).order_by(models.Attendance.id).populate_existing().with_for_update().all()
    if len(rows)!=len(ids):raise AppError(409,'ATTENDANCE_CHANGED','An attendance record changed; refresh before retrying')
    changed=0
    for item in rows:
        before=item.status;changed+=before!=st
        item.status=st;item.notes=data.get('notes',item.notes);item.marked_by=user.id;item.source='staff'
        db.add(models.AuditEvent(actor_id=user.id,center_id=item.center_id,action='attendance.corrected',target_id=item.id,details={'before':before,'after':st,'source':'staff'}))
    db.commit()
    if bulk is not None:return {'message':f'Updated {changed} attendance records','matchedCount':len(rows),'modifiedCount':changed,'records':[model_dict(item) for item in rows]}
    return model_dict(rows[0])

@attendance_router.post('/manual')
@attendance_router.post("/google-meet",deprecated=True)
def meet_attendance(request:Request,data:AttendanceWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    sid=req_str(data,"session_id",24,24);s=_item(db,models.Session,user,sid);c=get_child(db,user,s.child_id,True)
    s=db.query(models.Session).filter_by(id=sid).populate_existing().with_for_update().one()
    if user.role=='therapist' and s.therapist_id!=user.id:
        raise AppError(403,'FORBIDDEN','Only the session clinician or centre supervisors can record attendance')
    if request.url.path.endswith('/google-meet') and s.mode!='online':
        raise AppError(422,'ONLINE_SESSION_REQUIRED','Use manual attendance for an offline session')
    from ..services.center_time import aware
    now=datetime.now(timezone.utc)
    if s.status not in {'scheduled','completed'} or now<aware(s.scheduled_at)-timedelta(minutes=30) or now>aware(s.end_at)+timedelta(hours=2):raise AppError(409,'CHECKIN_WINDOW_CLOSED','Attendance can only be marked around the scheduled session')
    status=str(data.get("status","present"))
    if status not in {"present","absent","late"}: raise AppError(422,"VALIDATION_ERROR","Invalid attendance status")
    a=db.query(models.Attendance).filter_by(session_id=s.id).first()
    if a:
        if a.status!=status:raise AppError(409,'ATTENDANCE_EXISTS','Attendance is already recorded. Use the attendance correction action to change its status.')
        return {**model_dict(a),'provider_verified':False}
    # A permitted staff assertion is useful, but it is not provider evidence.
    # Keep the old online path as a deprecated alias without inventing Google
    # verification. New callers use the explicitly named manual interface.
    a=models.Attendance(center_id=c.center_id,child_id=c.id,session_id=s.id,date=now,status=status,marked_by=user.id,source='staff',notes=opt_str(data,"notes",5000));db.add(a);db.flush()
    db.add(models.AuditEvent(actor_id=user.id,center_id=c.center_id,action='attendance.recorded',target_id=a.id,details={'status':status,'source':'staff','provider_verified':False}))
    db.commit();return {**model_dict(a),'provider_verified':False}
@attendance_router.get("")
def attendance_list(childId:str|None=None,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.Attendance).filter_by(center_id=center_id_for(user)).filter(child_scope(db,user,models.Attendance.child_id));
    if childId:get_child(db,user,childId);q=q.filter_by(child_id=childId)
    if user.role=="parent":q=q.join(models.Child,models.Child.id==models.Attendance.child_id).filter(models.Child.parent_id==user.id)
    return [model_dict(x) for x in page.rows(q.order_by(models.Attendance.date.desc()))]

# Reports + parent
def _progress(db,user,child_id,from_date=None,to_date=None):
    from ..services.center_time import aware,center_zone
    c=get_child(db,user,child_id)
    if from_date and to_date and from_date>to_date:
        raise AppError(422,'VALIDATION_ERROR','Report start date must be on or before end date')
    zone=center_zone(db,c.center_id)
    sessions=db.query(models.Session).filter_by(child_id=c.id)
    home=db.query(models.HomeTaskLog).filter_by(child_id=c.id)
    meals=db.query(models.MealLog).filter_by(child_id=c.id)
    if from_date:
        start=datetime.combine(from_date,time.min,tzinfo=zone).astimezone(timezone.utc)
        sessions=sessions.filter(models.Session.scheduled_at>=start)
        home=home.filter(models.HomeTaskLog.log_date>=from_date)
        meals=meals.filter(models.MealLog.log_date>=from_date)
    if to_date:
        # Inclusive calendar end date; use the next local midnight so DST is respected.
        if to_date==date.max:raise AppError(422,'VALIDATION_ERROR','Report end date is out of range')
        end=datetime.combine(to_date+timedelta(days=1),time.min,tzinfo=zone).astimezone(timezone.utc)
        sessions=sessions.filter(models.Session.scheduled_at<end)
        home=home.filter(models.HomeTaskLog.log_date<=to_date)
        meals=meals.filter(models.MealLog.log_date<=to_date)
    sessions=sessions.order_by(models.Session.scheduled_at).yield_per(200);byweek={}
    for s in sessions:
        if s.status == "cancelled":
            continue
        iso=aware(s.scheduled_at).astimezone(zone).isocalendar();k=(iso.year,iso.week); x=byweek.setdefault(k,{"year":iso.year,"week":iso.week,"total":0,"completed":0,"att":[],"comm":[],"motor":[],"behavior":[]});x["total"]+=1;x["completed"]+=s.status=="completed";n=session_notes(s,user) or {}
        for key,dest in [("attention_score","att"),("communication_score","comm"),("motor_score","motor"),("behavior_score","behavior")]:
            if isinstance(n.get(key),(int,float)):x[dest].append(n[key])
    weeks=[]
    for x in byweek.values():weeks.append({"year":x['year'],"week":x["week"],"week_label":f"{x['year']}-W{x['week']:02}","total":x["total"],"completed":x["completed"],"avg_attention":sum(x["att"])/len(x["att"]) if x["att"] else None,"avg_communication":sum(x["comm"])/len(x["comm"]) if x["comm"] else None,"avg_motor":sum(x["motor"])/len(x["motor"]) if x["motor"] else None,"avg_behavior":sum(x["behavior"])/len(x["behavior"]) if x["behavior"] else None})
    logs=home.count()+meals.count()
    def approved_count(query,log_model,kind):
        reviews=db.query(models.Verification.id).filter(
            models.Verification.center_id==c.center_id,
            models.Verification.child_id==c.id,
            models.Verification.log_id==log_model.id,
            models.Verification.log_type==kind).correlate(log_model)
        # Imported/historical logs retain completion status while review lives
        # on Verification. Its decision overrides the legacy log-only status.
        return query.filter(or_(reviews.filter(models.Verification.status=='approved').exists(),
            and_(log_model.status=='approved',~reviews.exists()))).count()
    approved=approved_count(home,models.HomeTaskLog,'home')+approved_count(meals,models.MealLog,'diet')
    return {"child_id":c.id,"period":{'from':from_date.isoformat() if from_date else None,'to':to_date.isoformat() if to_date else None},"sessions_by_week":weeks,"compliance":{"total_logged":logs,"approved":approved,"percentage":round(100*approved/max(1,logs),1)},'compliance_measure':'approved_share_of_recorded_logs'}


def _report_day(value, db, child):
    if value is None:return None
    try:return date.fromisoformat(value)
    except (TypeError,ValueError):
        # Preserve ISO-instant query compatibility while retaining explicit
        # centre-local calendar-day report boundaries.
        from ..services.center_time import center_zone
        return parse_dt(value,'report_date').astimezone(center_zone(db,child.center_id)).date()


def _assessment_comparison(db, child_id, user=None):
    from ..serializers import assessment_dict,assessment_view
    rows=db.query(models.Assessment).filter_by(child_id=child_id,is_complete=True).order_by(models.Assessment.date.desc(),models.Assessment.id.desc()).limit(2).all()
    return {'latest':assessment_dict(rows[0],user) if rows else None,'previous':assessment_dict(rows[1],user) if len(rows)>1 else assessment_view(rows[0].previous if rows else None,user)}


@reports_router.get("/progress")
def report_progress(childId:str|None=None,child_id:str|None=None,from_date:str|None=Query(None,alias='from'),to_date:str|None=Query(None,alias='to'),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    ident=_query_alias(childId,child_id,'child')
    if not ident:raise AppError(422,'VALIDATION_ERROR','childId is required')
    child=get_child(db,user,ident)
    return _progress(db,user,ident,_report_day(from_date,db,child),_report_day(to_date,db,child))

@parent_router.get("/child/{cid}/progress")
def parent_progress(cid:str,user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function")):
    result=_progress(db,user,cid)
    result.update(_assessment_comparison(db,cid,user))
    return result
@parent_router.get("/child/{cid}/sessions/upcoming")
def parent_upcoming(cid:str,user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,user,cid)
    rows=page.rows(db.query(models.Session).filter(models.Session.child_id==cid,models.Session.status=="scheduled",models.Session.end_at>=datetime.now(timezone.utc)).order_by(models.Session.scheduled_at))
    return with_pending_attendance(db,rows,sessions_dict(db,rows,user))
@parent_router.get("/child/{cid}/sessions/pending-attendance")
def parent_pending(cid:str,user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,user,cid)
    now=datetime.now(timezone.utc)
    q=db.query(models.Session).filter(models.Session.child_id==cid,models.Session.scheduled_at<=now+timedelta(minutes=30),models.Session.end_at>=now-timedelta(hours=2),models.Session.status.in_(['scheduled','completed']),~models.Session.id.in_(db.query(models.Attendance.session_id).filter(models.Attendance.session_id.is_not(None)))).order_by(models.Session.scheduled_at.desc())
    return [{**session_dict(s,user),'hasPendingAttendance':True} for s in page.rows(q)]
@parent_router.get("/child/{cid}/sessions/history")
def parent_history(cid:str,view:Literal['sessions','recurring']='sessions',user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,user,cid)
    if view=='recurring':return parent_schedule(cid,user,db)
    return [session_dict(s,user) for s in page.rows(db.query(models.Session).filter_by(child_id=cid).order_by(models.Session.scheduled_at.desc()))]


@parent_router.get('/child/{cid}/schedule')
def parent_schedule(cid:str,user=Depends(require_roles('parent')),db:Session=Depends(get_db,scope='function')):
    get_child(db,user,cid)
    return [{'therapist_id':assignment.therapist_id,'therapyType':assignment.therapy_type,
             'enrollmentMode':slot.get('enrollment_mode'),'days':slot.get('days',[]),
             'fromTime':slot.get('from_time'),'toTime':slot.get('to_time')}
            for assignment in db.query(models.ChildTherapist).filter_by(child_id=cid).order_by(models.ChildTherapist.therapist_id,models.ChildTherapist.therapy_type)
            for slot in assignment.schedule or []]
@parent_router.get("/session/{sid}/notes")
def parent_notes(sid:str,view:Literal['notes','envelope']='notes',user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function")):
    s=db.get(models.Session,sid)
    if not s:raise AppError(404,"NOT_FOUND","Session not found")
    get_child(db,user,s.child_id)
    notes=session_notes(s,user)
    if view=='envelope':
        from ..serializers import iso
        return {'session_id':s.id,'scheduled_at':iso(s.scheduled_at),'therapist_id':s.therapist_id,'notes':notes}
    return notes
@parent_router.get("/child/{cid}/homework")
def parent_homework(cid:str,user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,user,cid)
    rows=page.rows(db.query(models.HomeTaskLog).filter_by(child_id=cid).order_by(models.HomeTaskLog.logged_at.desc()))
    reviews=db.query(models.Verification).filter(models.Verification.child_id==cid,models.Verification.log_type=='home',models.Verification.log_id.in_([row.id for row in rows])).order_by(models.Verification.created_at).all() if rows else []
    states={review.log_id:review.status for review in reviews}
    return [{**model_dict(row),'status':states.get(row.id,row.status)} for row in rows]
@parent_router.get("/dashboard")
def parent_dashboard(user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function")):
    cs=db.query(models.Child).filter_by(parent_id=user.id,deleted_at=None).order_by(models.Child.created_at,models.Child.id).all()
    upcoming=db.query(models.Session).join(models.Child,models.Child.id==models.Session.child_id).filter(models.Child.parent_id==user.id,models.Child.deleted_at.is_(None),models.Session.status=='scheduled',models.Session.end_at>=datetime.now(timezone.utc))
    rows=upcoming.order_by(models.Session.scheduled_at).limit(10).all()
    from .sessions import sessions_dict, with_pending_attendance
    upcoming_serialized = with_pending_attendance(db, rows, sessions_dict(db, rows, user))
    result={'children':[{'_id':c.id,'name':c.name} for c in cs],'upcoming_sessions':upcoming_serialized}
    # Add the legacy first-child summary without removing multi-child fields.
    first=cs[0] if cs else None
    result.update(child={'id':first.id,'name':first.name} if first else None,
                  assessment=_assessment_comparison(db,first.id,user) if first else {'previous':None,'latest':None},
                  sessions={'upcoming':upcoming.filter(models.Session.child_id==first.id).count() if first else 0,
                            'completed':db.query(models.Session).filter_by(child_id=first.id,status='completed').count() if first else 0},
                  homework={'pending':db.query(models.Verification).filter_by(child_id=first.id,log_type='home',status='pending').count() if first else 0})
    return result

# Settings
@settings_router.get("")
def settings_list(user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):return [model_dict(x) for x in page.rows(db.query(models.SystemSetting).filter_by(center_id=user.id))]
@settings_router.get("/{key}")
def setting_get(key:str,user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    _setting_key(key)
    x=db.query(models.SystemSetting).filter_by(center_id=user.id,key=key).first()
    if not x:raise AppError(404,"NOT_FOUND","Setting not found")
    return model_dict(x)
@settings_router.put("/{key}")
def setting_put(key:str,data:dict=Body(...),user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    _setting_key(key)
    value=data.get('value',data)
    if value is None:raise AppError(422,'VALIDATION_ERROR','Setting value cannot be null')
    if len(json.dumps(value,ensure_ascii=False).encode())>50*1024:raise AppError(422,'VALIDATION_ERROR','Setting value must be at most 50 KiB')
    x=db.query(models.SystemSetting).filter_by(center_id=user.id,key=key).first() or models.SystemSetting(center_id=user.id,key=key,value={},updated_by=user.id);x.value=value;x.updated_by=user.id;db.add(x);db.commit();return model_dict(x)
@settings_router.delete("/{key}",status_code=204)
def setting_delete(key:str,user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    _setting_key(key)
    x=db.query(models.SystemSetting).filter_by(center_id=user.id,key=key).first()
    if x:db.delete(x);db.commit()
    return None

# Videos
@videos_router.post("")
def video_create(request:Request,video:UploadFile=File(...),title:str=Form(...),description:str|None=Form(None),category:str=Form("education"),child_id:str|None=Form(None),visibility:str=Form("internal"),linked_concern_id:str|None=Form(None),linked_alert_id:str|None=Form(None),linked_review_id:str|None=Form(None),user=Depends(require_roles("parent","therapist","clinical_psychologist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    if user.role=="parent" and not child_id: raise AppError(422,"VALIDATION_ERROR","A parent video must be linked to their child")
    if child_id:get_child(db,user,child_id)
    title=req_str({'title':title},'title',1,200)
    category=req_str({'category':category},'category',1,40)
    description=opt_str({'description':description},'description',5000)
    if visibility not in {"internal","parent_visible"}: raise AppError(422,"VALIDATION_ERROR","Invalid video visibility")
    if user.role=="parent":visibility="parent_visible"
    linked={}
    for field,ident,cls in [('linked_concern_id',linked_concern_id,models.Concern),('linked_alert_id',linked_alert_id,models.Alert),('linked_review_id',linked_review_id,models.Review)]:
        if ident:
            record=_item(db,cls,user,ident)
            if not child_id or record.child_id!=child_id:raise AppError(422,"VALIDATION_ERROR","Linked record must belong to the video's child")
            linked[field]=ident
    identity=(user.id,center_id_for(user),user.role)
    db.rollback()  # No row lock or pooled connection during file/provider I/O.
    path,url=save_upload_sync(video,category="videos",allowed=SAFE_VIDEO,max_bytes=get_settings().video_upload_max_bytes)
    # Permissions/links may have changed during a long upload. The pre-existing
    # durable orphan job reclaims bytes if this final validation cannot commit.
    user=get_current_user(request,request.headers.get('authorization'),db)
    if identity!=(user.id,center_id_for(user),user.role):
        raise AppError(409,'ACCESS_CHANGED','Your access changed during upload. Refresh before trying again')
    if child_id:
        get_child(db,user,child_id,True)
        from ..services.consent import check_consent
        check_consent(db, child_id, 'photo_video', raise_error=True)
    for field,ident,cls in [('linked_concern_id',linked_concern_id,models.Concern),('linked_alert_id',linked_alert_id,models.Alert),('linked_review_id',linked_review_id,models.Review)]:
        if ident:
            record=_item(db,cls,user,ident)
            if record.child_id!=child_id:raise AppError(409,'LINK_CHANGED','The linked record changed during upload')
    v=models.Video(center_id=center_id_for(user),child_id=child_id,uploaded_by=user.id,uploaded_by_role=user.role,title=title,description=description,category=category,url=url,storage_key=path,visibility=visibility,**linked)
    db.add(v)
    return commit_upload(db,path,lambda: model_dict(v,omit=("storage_key",)))
@videos_router.get("")
def video_list(childId:str|None=None,category:str|None=None,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.Video).filter_by(center_id=center_id_for(user))
    q=q.filter(models.Video.child_id.is_(None)|child_scope(db,user,models.Video.child_id))
    if childId:
        get_child(db,user,childId)
        q=q.filter((models.Video.child_id==childId)|(models.Video.id.in_(db.query(models.VideoAssignment.video_id).filter_by(child_id=childId))))
    if category:q=q.filter_by(category=category)
    if user.role=="parent":
        child_ids=[c.id for c in db.query(models.Child).filter_by(parent_id=user.id,deleted_at=None).all()]
        assigned=db.query(models.VideoAssignment.video_id).filter(models.VideoAssignment.child_id.in_(child_ids or ["-"]))
        q=q.filter(models.Video.visibility=="parent_visible").filter((models.Video.child_id.in_(child_ids or ["-"]))|(models.Video.id.in_(assigned)))
    return [model_dict(x,omit=("storage_key",)) for x in page.rows(q.order_by(models.Video.created_at.desc()))]
@videos_router.get("/{i}")
def video_get(i:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    v=_item(db,models.Video,user,i)
    if user.role=="parent":
        allowed=(v.visibility=="parent_visible" and ((v.child_id and db.get(models.Child,v.child_id).parent_id==user.id) or db.query(models.VideoAssignment).join(models.Child,models.Child.id==models.VideoAssignment.child_id).filter(models.VideoAssignment.video_id==v.id,models.Child.parent_id==user.id).first()))
        if not allowed:raise AppError(403,"FORBIDDEN","Video is not visible to this parent")
    return model_dict(v,omit=("storage_key",))
@videos_router.patch("/{i}")
def video_update(i:str,data:dict=Body(...),user=Depends(require_roles("parent","therapist","clinical_psychologist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    v=_item(db,models.Video,user,i)
    if user.role!="center_head" and v.uploaded_by!=user.id:raise AppError(403,"FORBIDDEN","Cannot edit another user's video")
    if "title" in data: v.title=req_str(data,"title",1,200)
    if "description" in data: v.description=opt_str(data,"description",5000)
    if "category" in data: v.category=req_str(data,"category",1,40)
    if "visibility" in data:
        if data["visibility"] not in {"internal","parent_visible"}: raise AppError(422,"VALIDATION_ERROR","Invalid video visibility")
        v.visibility="parent_visible" if user.role=="parent" else data["visibility"]
    for field,cls in [("linked_alert_id",models.Alert),("linked_concern_id",models.Concern),("linked_review_id",models.Review)]:
        if field in data:
            linked_id=data[field]
            if linked_id:
                linked=_item(db,cls,user,linked_id)
                if v.child_id and getattr(linked,"child_id",None)!=v.child_id: raise AppError(422,"VALIDATION_ERROR",f"{field} belongs to another child")
            setattr(v,field,linked_id)
    db.commit();return model_dict(v,omit=("storage_key",))
@videos_router.delete("/{i}")
def video_delete(i:str,user=Depends(require_roles("parent","therapist","clinical_psychologist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    v=_item(db,models.Video,user,i)
    if user.role!="center_head" and v.uploaded_by!=user.id:raise AppError(403,"FORBIDDEN","Cannot delete another user's video")
    url=v.url or ''
    key=url.removeprefix('/api/v1/media/videos/') if url.startswith('/api/v1/media/videos/') else Path(v.storage_key).name
    enqueue(db,"file_delete",{"path":str(media_path('videos',key)),"url":f'/api/v1/media/videos/{key}'},"video-delete:"+v.id)
    db.query(models.Alert).filter_by(center_id=v.center_id,linked_video_id=v.id).update({'linked_video_id':None})
    for review in db.query(models.Review).filter_by(center_id=v.center_id):
        if v.id in (review.video_ids or []):review.video_ids=[vid for vid in review.video_ids if vid!=v.id]
    db.query(models.VideoAssignment).filter_by(video_id=v.id).delete()
    db.delete(v);db.commit();return {"success":True}
@videos_router.post("/{i}/assign")
def video_assign(i:str,data:dict=Body(...),user=Depends(require_roles("therapist","clinical_psychologist","center_head")),db:Session=Depends(get_db,scope="function")):
    v=_item(db,models.Video,user,i);cid=data.get("child_id") or data.get("childId");get_child(db,user,cid,True)
    if v.child_id and v.child_id!=cid: raise AppError(403,"FORBIDDEN","A child's video cannot be shared with another child")
    if not db.query(models.VideoAssignment).filter_by(video_id=v.id,child_id=cid).first():db.add(models.VideoAssignment(video_id=v.id,child_id=cid));db.commit()
    return model_dict(v,omit=("storage_key",))
@videos_router.delete("/{i}/assign/{cid}")
def video_deassign(i:str,cid:str,user=Depends(require_roles("therapist","clinical_psychologist","center_head")),db:Session=Depends(get_db,scope="function")):
    v=_item(db,models.Video,user,i);get_child(db,user,cid,True);db.query(models.VideoAssignment).filter_by(video_id=v.id,child_id=cid).delete();db.commit();return model_dict(v,omit=("storage_key",))

@media_router.get("/{category}/{key}")
def media(category:str,key:str,request:Request,expires:int|None=None,signature:str|None=None,actor:str|None=None,sid:str|None=None,db:Session=Depends(get_db,scope="function")):
    from ..services.media_links import signed_actor
    path=f'/api/v1/media/{category}/{key}'
    if signature is not None and not (request.headers.get('authorization') or request.cookies.get('ns_access')):
        user=signed_actor(db,path,expires,signature,actor,sid)
        request.state.actor_id=user.id
        request.state.center_id=user.id if user.role=='center_head' else user.center_id
        request.state.session_id=db.info['access_session_id']
    else:user=get_current_user(request,request.headers.get('authorization'),db)
    p=media_path(category,key)
    if user.role=='platform_admin':
        if category=='documents' and db.query(models.CenterProfile.user_id).filter_by(registration_doc_url=path).first():
            db.rollback()
            return CachedMediaResponse(category,key)
        raise AppError(403,'FORBIDDEN','Platform administrators can only view centre registration documents')
    cid=center_id_for(user)
    if category=="videos":
        v=db.query(models.Video).filter((models.Video.storage_key==str(p))|(models.Video.url==path)).first()
        if not v or v.center_id!=cid:raise AppError(404,"NOT_FOUND","Media not found")
        video_get(v.id,user,db)
    elif category=="photos":
        url=f"/api/v1/media/{category}/{key}"
        owner=db.query(models.User).filter_by(photo_url=url,deleted_at=None).first()
        child=db.query(models.Child).filter_by(photo_url=url,deleted_at=None).first()
        if child:
            get_child(db,user,child.id)
            db.rollback()
            return CachedMediaResponse(category,key)
        if not owner or center_id_for(owner)!=cid: raise AppError(404,"NOT_FOUND","Media not found")
        if user.role=="parent" and owner.id!=user.id:
            assigned=db.query(models.ChildTherapist).join(models.Child,models.Child.id==models.ChildTherapist.child_id).filter(models.ChildTherapist.therapist_id==owner.id,models.Child.parent_id==user.id,models.Child.deleted_at.is_(None)).first()
            if not assigned:raise AppError(403,"FORBIDDEN","Media is not visible to this user")
    elif category=="documents":
        centre_doc=db.query(models.CenterProfile).filter_by(user_id=cid,registration_doc_url=path).first()
        if centre_doc:
            if user.role!='center_head':raise AppError(403,'FORBIDDEN','Media is not visible to this user')
            db.rollback()
            return CachedMediaResponse(category,key)
        url=f"/api/v1/media/{category}/{key}"
        prof=db.query(models.TherapistProfile).filter((models.TherapistProfile.degree_certificate_url==url)|(models.TherapistProfile.identity_proof_url==url)).first()
        if not prof or prof.center_id!=cid: raise AppError(404,"NOT_FOUND","Media not found")
        if user.role!="center_head" and prof.user_id!=user.id: raise AppError(403,"FORBIDDEN","Media is not visible to this user")
    elif category=="evidence":
        log=db.query(models.HomeTaskLog).filter_by(center_id=cid,evidence_url=path).first()
        if not log:raise AppError(404,"NOT_FOUND","Media not found")
        get_child(db,user,log.child_id)
    else:
        raise AppError(404,"NOT_FOUND","Media not found")
    db.rollback()
    return CachedMediaResponse(category,key)
