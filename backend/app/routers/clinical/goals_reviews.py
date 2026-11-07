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

goals_router = APIRouter(prefix="/goals", tags=["goals"], route_class=OperationRoute)
reviews_router = APIRouter(prefix="/reviews", tags=["reviews"], route_class=OperationRoute)

@goals_router.get('/{i}/history')
def goal_history(i: str, user=Depends(require_roles('center_head','therapist','lead_therapist')),
                 db: Session=Depends(get_db, scope='function'), page: Page=Depends()):
    return _revision_history(db,user,models.Goal,i,page)


@reviews_router.get('/{i}/history')
def review_history(i: str, user=Depends(require_roles('center_head','therapist','lead_therapist')),
                   db: Session=Depends(get_db, scope='function'), page: Page=Depends()):
    return _revision_history(db,user,models.Review,i,page)

# Goals
@goals_router.post("")
def goal_create(data:GoalWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    c=get_child(db,user,_child_param(data),True); g=models.Goal(center_id=c.center_id,child_id=c.id,created_by=user.id,title=req_str(data,"title",1,200),description=opt_str(data,"description",5000),priority=int(bounded_num(data.get("priority",0),"priority",0,10,True)),status=str(data.get("status","proposed")),target_date=parse_dt(data["target_date"],"target_date") if data.get("target_date") else None); db.add(g); db.flush(); return commit_result(db,goal_dict(g))
@goals_router.get("")
def goal_list(childId:str=Query(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,user,childId)
    query=db.query(models.Goal).filter_by(child_id=childId)
    if user.role=='parent':query=query.filter(models.Goal.status.in_({'accepted','active','completed'}))
    return [goal_dict(x) for x in page.rows(query.order_by(models.Goal.priority.desc(),models.Goal.created_at.desc(),models.Goal.id))]
@goals_router.patch("/{i}")
def goal_update(i:str,data:GoalWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    g=_item(db,models.Goal,user,i); get_child(db,user,g.child_id,True)
    from ...services.clinical_history import require_version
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
def review_create(data:ReviewWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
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
def review_update(i:str,data:ReviewWrite=Body(...),user=Depends(require_roles("therapist","center_head","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    r=_item(db,models.Review,user,i); c=get_child(db,user,r.child_id,True)
    from ...services.clinical_history import require_version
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

