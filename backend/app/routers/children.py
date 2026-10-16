from __future__ import annotations
from datetime import datetime, timezone
from fastapi import APIRouter, Body, Depends, UploadFile,File
from sqlalchemy.orm import Session
from ..pagination import Page
from ..db import get_db
from ..write_contracts import ChildWrite
from .. import models
from ..security import get_current_user, require_roles
from ..tenancy import center_id_for, get_child, ensure_same_center_user
from ..serializers import child_dict, children_dict, iso
from ..validation import req_str, parse_dt, ensure_list, ensure_dict, ensure_time, bounded_num, ensure_email, opt_str, THERAPY_TYPES
from ..errors import AppError
from ..operations import OperationRoute, commit_result
from ..contracts import ChildCreate
from ..config import get_settings

router=APIRouter(prefix="/children",tags=["children"],route_class=OperationRoute)

def _photo_url(db,actor,value):
    if not value:return None
    from ..services.media_links import signed_url
    if not signed_url(value):raise AppError(422,'VALIDATION_ERROR','Child photos must be uploaded to this service')
    owner=db.query(models.User).filter_by(photo_url=value).first()
    child=db.query(models.Child).filter_by(photo_url=value,center_id=center_id_for(actor)).first()
    if not child and (not owner or center_id_for(owner)!=center_id_for(actor)):raise AppError(422,'VALIDATION_ERROR','Photo is not an authorized centre upload')
    return value

def _validate_assignments(db,actor,items):
    items=ensure_list(items,"therapists",30)
    if not items: raise AppError(422,"VALIDATION_ERROR","At least one therapist is required")
    out=[]
    for item in items:
        if not isinstance(item,dict): raise AppError(422,"VALIDATION_ERROR","therapist must be an object")
        tid=req_str(item,"therapist_id",24,24); tt=item.get("therapy_type")
        if tt not in THERAPY_TYPES: raise AppError(422,"VALIDATION_ERROR","Invalid therapy_type")
        ensure_same_center_user(db,actor,tid,{"therapist","lead_therapist"})
        schedules=ensure_list(item.get("schedule"),"schedule",30)
        if not schedules: raise AppError(422,"VALIDATION_ERROR","Each therapist requires a schedule")
        for s in schedules:
            if not isinstance(s,dict): raise AppError(422,"VALIDATION_ERROR","schedule entry must be an object")
            if s.get("enrollment_mode") not in {"online","offline"}: raise AppError(422,"VALIDATION_ERROR","Invalid enrollment_mode")
            days=ensure_list(s.get("days"),"days",7)
            for d in days: bounded_num(d,"day",0,6,True)
            ensure_time(s.get("from_time"),"from_time"); ensure_time(s.get("to_time"),"to_time")
            if s["from_time"]>=s["to_time"]: raise AppError(422,"VALIDATION_ERROR","Schedule start must be before end")
        out.append((tid,tt,schedules))
    return out

def _visible(db,user,deleted=False):
    q=db.query(models.Child).filter(models.Child.deleted_at.is_not(None) if deleted else models.Child.deleted_at.is_(None))
    cid=center_id_for(user); q=q.filter(models.Child.center_id==cid)
    if user.role=="parent": q=q.filter(models.Child.parent_id==user.id)
    elif user.role=="therapist": q=q.join(models.ChildTherapist,models.ChildTherapist.child_id==models.Child.id).filter(models.ChildTherapist.therapist_id==user.id).distinct()
    return q

@router.get("")
def list_children(user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()): return children_dict(db,page.rows(_visible(db,user).order_by(models.Child.created_at.desc())))

@router.post("",status_code=201)
def create(data:ChildCreate=Body(...),actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    name=req_str(data,"name",1,100); dob=parse_dt(data.get("dob"),"dob"); gender=data.get("gender")
    if dob > datetime.now(timezone.utc): raise AppError(422,"VALIDATION_ERROR","dob cannot be in the future")
    if gender not in {"boy","girl","other"}: raise AppError(422,"VALIDATION_ERROR","Invalid gender")
    diagnosis=ensure_list(data.get("diagnosis"),"diagnosis",30); targets=ensure_list(data.get("therapy_targets"),"therapy_targets",30)
    if not diagnosis or not targets: raise AppError(422,"VALIDATION_ERROR","diagnosis and therapy_targets cannot be empty")
    parent_id=req_str(data,"parent_id",24,24); ensure_same_center_user(db,actor,parent_id,{"parent"})
    assigns=_validate_assignments(db,actor,data.get("therapists"))
    data['photo_url']=_photo_url(db,actor,data.get('photo_url'))
    c=models.Child(name=name,nickname=opt_str(data,"nickname",120),dob=dob,gender=gender,photo_url=opt_str(data,"photo_url",2000),diagnosis=diagnosis,severity=data.get("severity"),primary_concerns=ensure_list(data.get("primary_concerns",[]),"primary_concerns"),therapy_targets=targets,parent_id=parent_id,center_id=actor.id,medical=ensure_dict(data.get("medical"),"medical"),emergency_contact=ensure_dict(data.get("emergency_contact"),"emergency_contact"),documents=ensure_list(data.get("documents",[]),"documents"),home_context=ensure_dict(data.get("home_context"),"home_context"),goals_context=ensure_dict(data.get("goals"),"goals"),parent_email=ensure_email(data.get("parent_email")),consent_record=ensure_dict(data.get("consent_record"),"consent_record"),functional_baseline=ensure_dict(data.get("functional_baseline"),"functional_baseline"),nutrition_profile=ensure_dict(data.get("nutrition_profile"),"nutrition_profile"),previous_therapy=ensure_dict(data.get("previous_therapy"),"previous_therapy"))
    if c.severity not in {"mild","moderate","severe"}: raise AppError(422,"VALIDATION_ERROR","Invalid severity")
    if get_settings().production_like:
        consent=c.consent_record
        if consent.get("confirmed") is not True or not str(consent.get("given_by") or "").strip() or not consent.get("given_at"):
            raise AppError(422,"CONSENT_REQUIRED","Record informed guardian consent before enrolling a child")
        if parse_dt(consent['given_at'],'consent_record.given_at')>datetime.now(timezone.utc):
            raise AppError(422,"VALIDATION_ERROR","Consent date cannot be in the future")
        c.consent_record=consent|{'recorded_by':actor.id,'recorded_at':datetime.now(timezone.utc).isoformat()}
    db.add(c); db.flush()
    for tid,tt,schedules in assigns: db.add(models.ChildTherapist(child_id=c.id,therapist_id=tid,therapy_type=tt,schedule=schedules))
    db.flush(); return commit_result(db,child_dict(db,c),201)

@router.get("/deleted")
def deleted(actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()): return children_dict(db,page.rows(_visible(db,actor,True).order_by(models.Child.deleted_at.desc())))

@router.get("/{child_id}")
def get(child_id:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")): return child_dict(db,get_child(db,user,child_id))

@router.patch("/{child_id}")
def update(child_id:str,data:ChildWrite=Body(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    if user.role=="parent": raise AppError(403,"FORBIDDEN","Parents cannot edit child enrollment")
    c=get_child(db,user,child_id,True)
    allowed={
        'therapist':{'diagnosis','primary_concerns','therapy_targets','functional_baseline','goals','previous_therapy','home_context','severity'},
        'lead_therapist':{'diagnosis','primary_concerns','therapy_targets','functional_baseline','goals','previous_therapy','home_context','severity'},
        'clinical_psychologist':{'diagnosis','severity','functional_baseline','previous_therapy','primary_concerns'},
        'dietician':{'nutrition_profile'},
    }
    denied=set(data)-allowed.get(user.role,set()) if user.role!='center_head' else set()
    if denied:raise AppError(403,'FIELD_NOT_PERMITTED','This role cannot edit these child fields',{'fields':sorted(denied)})
    if "name" in data: c.name=req_str(data,"name",1,120)
    if "nickname" in data: c.nickname=opt_str(data,"nickname",120)
    if "gender" in data:
        if data["gender"] not in {"boy","girl","other"}: raise AppError(422,"VALIDATION_ERROR","Invalid gender")
        c.gender=data["gender"]
    if "severity" in data:
        if data["severity"] not in {"mild","moderate","severe"}: raise AppError(422,"VALIDATION_ERROR","Invalid severity")
        c.severity=data["severity"]
    if "parent_email" in data: c.parent_email=ensure_email(data["parent_email"])
    if "photo_url" in data: c.photo_url=_photo_url(db,user,opt_str(data,"photo_url",2000))
    for k in {"diagnosis","primary_concerns","therapy_targets","documents"}:
        if k in data: setattr(c,k,ensure_list(data[k],k,100))
    for k in {"medical","emergency_contact","home_context","functional_baseline","nutrition_profile","previous_therapy"}:
        if k in data: setattr(c,k,ensure_dict(data[k],k))
    if "goals" in data: c.goals_context=ensure_dict(data["goals"],"goals")
    if "consent_record" in data:
        if user.role!="center_head": raise AppError(403,"FORBIDDEN","Only the center head can record consent changes")
        c.consent_record=ensure_dict(data['consent_record'],'consent_record')|{'recorded_by':user.id,'recorded_at':datetime.now(timezone.utc).isoformat()}
    if "dob" in data:
        dob=parse_dt(data["dob"],"dob")
        if dob > datetime.now(timezone.utc): raise AppError(422,"VALIDATION_ERROR","dob cannot be in the future")
        c.dob=dob
    if "parent_id" in data:
        if user.role!="center_head": raise AppError(403,"FORBIDDEN","Only center head can reassign parent")
        ensure_same_center_user(db,user,data["parent_id"],{"parent"}); c.parent_id=data["parent_id"]
    if "therapists" in data:
        if user.role!="center_head": raise AppError(403,"FORBIDDEN","Only center head can change therapist assignments")
        assigns=_validate_assignments(db,user,data["therapists"]); db.query(models.ChildTherapist).filter_by(child_id=c.id).delete()
        for tid,tt,schedules in assigns: db.add(models.ChildTherapist(child_id=c.id,therapist_id=tid,therapy_type=tt,schedule=schedules))
    db.add(models.AuditEvent(actor_id=user.id,center_id=c.center_id,action='child.updated',target_id=c.id,details={'fields':sorted(data)}))
    db.commit(); return child_dict(db,c)

@router.delete("/{child_id}")
def remove(child_id:str,actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    c=get_child(db,actor,child_id,True)
    from .sessions import cancel_session
    now=datetime.now(timezone.utc)
    for session in db.query(models.Session).filter(models.Session.child_id==c.id,models.Session.status=='scheduled',models.Session.end_at>=now).with_for_update():cancel_session(db,session)
    for cls in (models.HomePlan,models.DietPlan):db.query(cls).filter_by(child_id=c.id,is_active=True).update({'is_active':False})
    c.deleted_at=now;c.deleted_by=actor.id;db.commit();return {'success':True}

@router.post('/{child_id}/photo')
def upload_photo(child_id:str,photo:UploadFile=File(...),actor=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    from ..services.storage import save_upload_sync,commit_upload,enqueue_replaced_media
    child=get_child(db,actor,child_id,True);old=child.photo_url
    path,url=save_upload_sync(photo,category='photos',allowed={'image/jpeg':'.jpg','image/png':'.png'},max_bytes=5*1024*1024)
    child.photo_url=url;enqueue_replaced_media(db,old)
    return commit_upload(db,path,lambda:child_dict(db,child))

@router.post("/{child_id}/restore")
def restore(child_id:str,actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    c=db.get(models.Child,child_id)
    if not c or c.center_id!=actor.id or c.deleted_at is None: raise AppError(404,"NOT_FOUND","Deleted child not found")
    c.deleted_at=None; c.deleted_by=None; db.commit(); return child_dict(db,c)

@router.get("/{child_id}/snapshot")
def snapshot(child_id:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    c=get_child(db,user,child_id)
    from ..services.progress_metrics import metrics
    return {'child_id':c.id,'is_current':True,'version':int((c.updated_at.timestamp())*1000000),'updated_at':iso(c.updated_at),'metrics':metrics(db,c)}
