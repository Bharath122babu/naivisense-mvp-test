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

alerts_router = APIRouter(prefix="/alerts", tags=["alerts"], route_class=OperationRoute)
concerns_router = APIRouter(prefix="/concerns", tags=["concerns"], route_class=OperationRoute)

# Alerts
@alerts_router.post("")
def alert_create(data:AlertWrite=Body(...),user=Depends(require_roles("parent","therapist","clinical_psychologist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    cid=_child_param(data); c=get_child(db,user,cid,True); source="parent" if user.role=="parent" else user.role
    severity=str(data.get("severity","medium")); priority=str(data.get("priority","normal"))
    if severity not in {"low","medium","high","critical"}: raise AppError(422,"VALIDATION_ERROR","Invalid alert severity")
    if priority not in {"low","normal","high","urgent"}: raise AppError(422,"VALIDATION_ERROR","Invalid alert priority")
    linked=data.get("linked_video_id")
    if linked:
        video=_item(db,models.Video,user,linked)
        if video.child_id and video.child_id!=c.id: raise AppError(422,"VALIDATION_ERROR","Linked video belongs to another child")
    a=models.Alert(center_id=c.center_id,child_id=c.id,raised_by=user.id,type=req_str(data,"type",1,40),description=req_str(data,"description",1,5000),severity=severity,priority=priority,category=str(data.get("category","other"))[:40],source=source,status="open",linked_video_id=linked)
    db.add(a); db.flush();_notify_team(db,c,user,"alert");return commit_result(db,model_dict(a))
@alerts_router.get("")
def alert_list(childId:str|None=None,status:str|None=None,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.Alert).filter(models.Alert.center_id==center_id_for(user),child_scope(db,user,models.Alert.child_id));
    if childId: get_child(db,user,childId); q=q.filter(models.Alert.child_id==childId)
    if user.role=="parent": q=q.filter(models.Alert.raised_by==user.id)
    if status:q=q.filter(models.Alert.status==status)
    return [model_dict(x) for x in page.rows(q.order_by(models.Alert.created_at.desc()))]
@alerts_router.patch("/{i}")
def alert_update(i:str,data:AlertWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    a=_item(db,models.Alert,user,i); get_child(db,user,a.child_id,True)
    for k in ["status","priority","severity","resolution_note"]:
        if k in data:setattr(a,k,data[k])
    if a.status=="resolved": a.resolved_by=user.id; a.resolved_at=datetime.now(timezone.utc)
    elif a.status=="seen" and not a.acknowledged_at:a.acknowledged_at=datetime.now(timezone.utc)
    db.commit(); return model_dict(a)

# Concerns
@concerns_router.post("")
def concern_create(data:ConcernWrite=Body(...),user=Depends(require_roles("parent","therapist","clinical_psychologist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    c=get_child(db,user,_child_param(data),True); x=models.Concern(center_id=c.center_id,child_id=c.id,created_by=user.id,created_by_role=user.role,category=req_str(data,"category",1,40),description=req_str(data,"description",1,5000)); db.add(x); db.flush();_notify_team(db,c,user,"concern");return commit_result(db,concern_dict(x))
@concerns_router.get("")
def concern_list(childId:str|None=None,status:str|None=None,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.Concern).filter(models.Concern.center_id==center_id_for(user),child_scope(db,user,models.Concern.child_id));
    if childId:get_child(db,user,childId); q=q.filter(models.Concern.child_id==childId)
    if user.role=="parent": q=q.filter(models.Concern.created_by==user.id)
    if status:q=q.filter(models.Concern.status==status)
    return [concern_dict(x) for x in page.rows(q.order_by(models.Concern.created_at.desc()))]
@concerns_router.patch("/{i}")
def concern_update(i:str,data:ConcernWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    x=_item(db,models.Concern,user,i); get_child(db,user,x.child_id,True)
    if "status" in data:x.status=data["status"]
    if "resolution" in data:x.resolution=data["resolution"]
    if x.status=="resolved":x.resolved_by=user.id;x.resolved_at=datetime.now(timezone.utc)
    db.commit(); return concern_dict(x)

