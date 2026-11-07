from __future__ import annotations
from pathlib import Path
import math, json, re
from datetime import date, datetime, time, timezone, timedelta
from typing import Literal
from fastapi import APIRouter, Body, Depends, Query, UploadFile, File, Form, Request
from sqlalchemy.orm import Session
from sqlalchemy import func, and_, or_

from ...pagination import Page
from ...db import get_db
from ...config import get_settings
from ...write_contracts import (
    AlertWrite, AttendanceWrite, ConcernWrite, DietRequestWrite, GoalWrite, NotificationWrite, ReviewWrite
)
from ... import models
from ...security import get_current_user, require_roles
from ...tenancy import get_child, center_id_for, ensure_same_center_user, child_scope
from ...serializers import (
    session_notes, model_dict, concern_dict, goal_dict, diet_request_dict, session_dict
)
from ...validation import req_str, parse_dt, bounded_num, ensure_list, ensure_dict, opt_str
from ...errors import AppError
from ...contracts import PaymentCreate
from ...operations import OperationRoute, commit_result
from ...services.jobs import enqueue
from ...services.storage import commit_upload, save_upload_sync, media_path, SAFE_VIDEO
from ...services.media_cache import CachedMediaResponse
from .common import _item, _revision_history, _child_param, _query_alias, _notify_team, _setting_key

notifications_router = APIRouter(prefix="/notifications", tags=["notifications"], route_class=OperationRoute)
diet_requests_router = APIRouter(prefix="/diet-requests", tags=["diet-requests"], route_class=OperationRoute)
payments_router = APIRouter(prefix="/payments", tags=["payments"], route_class=OperationRoute)

# Notifications
@notifications_router.post("")
def notif_create(data:NotificationWrite=Body(...),user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    uid=req_str(data,"user_id",24,24); ensure_same_center_user(db,user,uid); n=models.Notification(center_id=user.id,user_id=uid,type=str(data.get("type","general")),title=req_str(data,"title",1,200),body=req_str(data,"body",1,5000),data=data.get("data") or {});db.add(n);db.flush();return commit_result(db,model_dict(n))
@notifications_router.get("")
def notif_list(user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    from ...services.delivery_access import permitted
    return [model_dict(x) for x in page.rows(db.query(models.Notification).filter_by(user_id=user.id).order_by(models.Notification.created_at.desc(),models.Notification.id)) if permitted(db,user,x.data)]
@notifications_router.patch("/{i}/read")
def notif_read(i:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    n=db.get(models.Notification,i)
    if not n or n.user_id!=user.id:raise AppError(404,"NOT_FOUND","Notification not found")
    from ...services.delivery_access import permitted
    if not permitted(db,user,n.data):raise AppError(404,'NOT_FOUND','Notification not found')
    n.read=True;db.commit();return model_dict(n)

# Diet requests
@diet_requests_router.post("")
def dr_create(data:DietRequestWrite=Body(...),user=Depends(require_roles("therapist","center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    c=get_child(db,user,_child_param(data),True); aid=data.get("assigned_dietician_id")
    if aid:ensure_same_center_user(db,user,aid,{"dietician"})
    r=models.DietRequest(center_id=c.center_id,child_id=c.id,requested_by=user.id,requested_by_role=user.role,assigned_dietician_id=aid,reason=req_str(data,"reason",1,5000),status="requested",notes=data.get("notes"));db.add(r);db.flush();return commit_result(db,diet_request_dict(r))
@diet_requests_router.get("")
def dr_list(childId:str|None=None,user=Depends(require_roles("therapist","center_head","dietician","lead_therapist")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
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

