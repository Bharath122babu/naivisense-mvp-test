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

verification_router = APIRouter(prefix="/verification", tags=["verification"])
attendance_router = APIRouter(prefix="/attendance", tags=["attendance"])

# Verification
@verification_router.get("/pending")
def verify_pending(user=Depends(require_roles("center_head","therapist")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    q=db.query(models.Verification).filter_by(center_id=center_id_for(user),status="pending").filter(child_scope(db,user,models.Verification.child_id))
    return [model_dict(x) for x in page.rows(q.order_by(models.Verification.created_at.asc()))]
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
    if s.status=='cancelled' or now<start-timedelta(minutes=30) or now>end+timedelta(hours=2):raise AppError(409,"CHECKIN_WINDOW_CLOSED","Attendance can only be marked around the scheduled session")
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
    sid=req_str(data,"session_id",24,24);s=_item(db,models.Session,user,sid);c=get_child(db,user,s.child_id,True);a=db.query(models.Attendance).filter_by(session_id=s.id).first()
    s=db.query(models.Session).filter_by(id=sid).populate_existing().with_for_update().one()
    if user.role=='therapist' and s.therapist_id!=user.id:
        raise AppError(403,'FORBIDDEN','Only the session clinician or centre supervisors can record attendance')
    if request.url.path.endswith('/google-meet') and s.mode!='online':
        raise AppError(422,'ONLINE_SESSION_REQUIRED','Use manual attendance for an offline session')
    from ...services.center_time import aware
    now=datetime.now(timezone.utc)
    if s.status=='cancelled' or now<aware(s.scheduled_at)-timedelta(minutes=30) or now>aware(s.end_at)+timedelta(hours=2):raise AppError(409,'CHECKIN_WINDOW_CLOSED','Attendance can only be marked around the scheduled session')
    if a:return {**model_dict(a),'provider_verified':False}
    status=str(data.get("status","present"))
    if status not in {"present","absent","late"}: raise AppError(422,"VALIDATION_ERROR","Invalid attendance status")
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

