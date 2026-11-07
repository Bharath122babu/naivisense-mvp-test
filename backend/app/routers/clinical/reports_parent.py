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

reports_router = APIRouter(prefix="/reports", tags=["reports"])
parent_router = APIRouter(prefix="/parent", tags=["parent"])
settings_router = APIRouter(prefix="/settings", tags=["settings"])

# Reports + parent
def _progress(db,user,child_id,from_date=None,to_date=None):
    from ...services.center_time import aware,center_zone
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
        from ...services.center_time import center_zone
        return parse_dt(value,'report_date').astimezone(center_zone(db,child.center_id)).date()


def _assessment_comparison(db, child_id, user=None):
    from ...serializers import assessment_dict,assessment_view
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
    get_child(db,user,cid);return [session_dict(s,user) for s in page.rows(db.query(models.Session).filter(models.Session.child_id==cid,models.Session.status=="scheduled",models.Session.end_at>=datetime.now(timezone.utc)).order_by(models.Session.scheduled_at))]
@parent_router.get("/child/{cid}/sessions/pending-attendance")
def parent_pending(cid:str,user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,user,cid);q=db.query(models.Session).filter(models.Session.child_id==cid,models.Session.end_at<datetime.now(timezone.utc),models.Session.status=="scheduled",~models.Session.id.in_(db.query(models.Attendance.session_id).filter(models.Attendance.session_id.is_not(None)))).order_by(models.Session.scheduled_at.desc());return [session_dict(s,user) for s in page.rows(q)]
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
        from ...serializers import iso
        return {'session_id':s.id,'scheduled_at':iso(s.scheduled_at),'therapist_id':s.therapist_id,'notes':notes}
    return notes
@parent_router.get("/child/{cid}/homework")
def parent_homework(cid:str,user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,user,cid);return [model_dict(x) for x in page.rows(db.query(models.HomeTaskLog).filter_by(child_id=cid).order_by(models.HomeTaskLog.logged_at.desc()))]
@parent_router.get("/dashboard")
def parent_dashboard(user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function")):
    cs=db.query(models.Child).filter_by(parent_id=user.id,deleted_at=None).order_by(models.Child.created_at,models.Child.id).all()
    upcoming=db.query(models.Session).join(models.Child,models.Child.id==models.Session.child_id).filter(models.Child.parent_id==user.id,models.Child.deleted_at.is_(None),models.Session.status=='scheduled',models.Session.end_at>=datetime.now(timezone.utc))
    result={'children':[{'_id':c.id,'name':c.name} for c in cs],'upcoming_sessions':[session_dict(s,user) for s in upcoming.order_by(models.Session.scheduled_at).limit(10)]}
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

