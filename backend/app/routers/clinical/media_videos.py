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

videos_router = APIRouter(prefix="/videos", tags=["videos"], route_class=OperationRoute)
media_router = APIRouter(prefix="/media", tags=["media"])

# Videos
@videos_router.post("")
def video_create(request:Request,video:UploadFile=File(...),title:str=Form(...),description:str|None=Form(None),category:str=Form("education"),child_id:str|None=Form(None),visibility:str=Form("internal"),linked_concern_id:str|None=Form(None),linked_alert_id:str|None=Form(None),linked_review_id:str|None=Form(None),user=Depends(require_roles("parent","therapist","clinical_psychologist","center_head")),db:Session=Depends(get_db,scope="function")):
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
    if child_id:get_child(db,user,child_id,True)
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
def video_update(i:str,data:dict=Body(...),user=Depends(require_roles("parent","therapist","clinical_psychologist","center_head")),db:Session=Depends(get_db,scope="function")):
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
def video_delete(i:str,user=Depends(require_roles("parent","therapist","clinical_psychologist","center_head")),db:Session=Depends(get_db,scope="function")):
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
    from ...services.media_links import signed_actor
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
