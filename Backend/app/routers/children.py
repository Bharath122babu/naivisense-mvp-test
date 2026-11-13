from __future__ import annotations
from datetime import datetime, timezone
from fastapi import APIRouter, Body, Depends, UploadFile,File,Request
from sqlalchemy.orm import Session
from ..pagination import Page
from ..db import get_db
from ..write_contracts import ChildWrite
from .. import models
from ..security import get_current_user, require_roles
from ..tenancy import center_id_for, get_child, ensure_same_center_user
from ..serializers import child_dict, children_dict
from ..validation import req_str, parse_dt, ensure_list, ensure_dict, ensure_time, bounded_num, ensure_email, opt_str, THERAPY_TYPES
from ..errors import AppError
from ..operations import OperationRoute, commit_result
from ..contracts import ChildCreate
from ..config import get_settings
from pydantic import BaseModel,ConfigDict,StrictBool,Field
from typing import Literal

router=APIRouter(prefix="/children",tags=["children"],route_class=OperationRoute)


class AiConsentWrite(BaseModel):
    model_config=ConfigDict(extra='forbid')
    granted:StrictBool
    providers:list[Literal['gemini','deepseek','mimo']]=Field(default_factory=list,max_length=3)


@router.get('/{child_id}/ai-consent')
def ai_consent(child_id:str,user=Depends(require_roles('parent','center_head')),db:Session=Depends(get_db,scope='function')):
    child=get_child(db,user,child_id);record=child.consent_record or {}
    allowed=record.get('allow_external_ai') is True
    return {'child_id':child.id,'granted':allowed,
        'providers':record.get('external_ai_providers', ['gemini'] if allowed else []),
        'policy_version':record.get('policy_version','legacy_unversioned'),
        'recorded_at':record.get('recorded_at'),'source':'current_guardian_record'}


@router.put('/{child_id}/ai-consent')
def set_ai_consent(child_id:str,data:AiConsentWrite,user=Depends(require_roles('parent')),db:Session=Depends(get_db,scope='function')):
    child=get_child(db,user,child_id,True)
    if data.granted and not data.providers:raise AppError(422,'AI_PROVIDER_REQUIRED','Choose the providers you permit')
    now=datetime.now(timezone.utc).isoformat()
    child.consent_record={**(child.consent_record or {}),'confirmed':True,'given_by':user.id,
        'given_at':now,'recorded_by':user.id,'recorded_at':now,'policy_version':'backend-v1',
        'allow_external_ai':data.granted,'external_ai_providers':sorted(set(data.providers)) if data.granted else []}
    db.commit()
    return ai_consent(child_id,user,db)


@router.get('/{child_id}/consent-history')
def consent_history(child_id:str,user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope='function'),page:Page=Depends()):
    get_child(db,user,child_id)
    from ..serializers import model_dict
    return [model_dict(row) for row in page.rows(db.query(models.ConsentEvent).filter_by(
        child_id=child_id,center_id=user.id).order_by(models.ConsentEvent.recorded_at.desc(),models.ConsentEvent.id))]

def _photo_url(db, actor, value):
    if not value:
        return None
    from ..services.media_links import is_media_path
    if not is_media_path(value):
        raise AppError(422, 'VALIDATION_ERROR', 'Child photos must be uploaded to this service')
    cid = center_id_for(actor)
    asset = db.query(models.MediaAsset).filter_by(url=value).first()
    if asset and (asset.center_id in {None, cid} or asset.owner_id == actor.id):
        return value
    child = db.query(models.Child).filter_by(photo_url=value, center_id=cid).first()
    owner = db.query(models.User).filter_by(photo_url=value).first()
    if not child and (not owner or center_id_for(owner) != cid):
        raise AppError(422, 'VALIDATION_ERROR', 'Photo is not an authorized centre upload')
    return value

def _validate_assignments(db,actor,items):
    items=ensure_list(items,"therapists",30)
    if not items: raise AppError(422,"VALIDATION_ERROR","At least one therapist is required")
    out=[];seen=set()
    for item in items:
        if not isinstance(item,dict): raise AppError(422,"VALIDATION_ERROR","therapist must be an object")
        tid=req_str(item,"therapist_id",24,24); tt=item.get("therapy_type")
        if tt not in THERAPY_TYPES: raise AppError(422,"VALIDATION_ERROR","Invalid therapy_type")
        if (tid,tt) in seen:raise AppError(422,'VALIDATION_ERROR','Each therapist and therapy assignment must be unique')
        seen.add((tid,tt))
        ensure_same_center_user(db,actor,tid,{"therapist","lead_therapist"})
        schedules=ensure_list(item.get("schedule"),"schedule",30)
        if not schedules: raise AppError(422,"VALIDATION_ERROR","Each therapist requires a schedule")
        for s in schedules:
            if not isinstance(s,dict): raise AppError(422,"VALIDATION_ERROR","schedule entry must be an object")
            if s.get("enrollment_mode") not in {"online","offline"}: raise AppError(422,"VALIDATION_ERROR","Invalid enrollment_mode")
            days=ensure_list(s.get("days"),"days",7)
            if not days:raise AppError(422,'VALIDATION_ERROR','Each routine requires at least one day')
            for d in days: bounded_num(d,"day",0,6,True)
            ensure_time(s.get("from_time"),"from_time"); ensure_time(s.get("to_time"),"to_time")
            if s["from_time"]>=s["to_time"]: raise AppError(422,"VALIDATION_ERROR","Schedule start must be before end")
        out.append((tid,tt,schedules))
    return out


def _validate_care_context(data):
    """Keep clinical JSON extensible while enforcing known field semantics."""
    enums={
        'medical':{'birth_history':{'normal','premature','complications'}},
        'home_context':{'play_type':{'alone','guided','group'},'parent_involvement':{'low','medium','high'}},
        'functional_baseline':{'communication_level':{'non_verbal','single_words','phrases','sentences'},
            'social_interaction':{'avoids','parallel','interactive'},'motor_skills':{'low','medium','age_appropriate'},
            'behavior_pattern':{'calm','challenging','mixed'}},
    }
    booleans={'medical':{'milestones_delay','hearing_issues','vision_issues'},
              'previous_therapy':{'had_therapy'},'nutrition_profile':{'picky_eating'},
              'consent_record':{'confirmed','allow_external_ai'}}
    numbers={'home_context':{'screen_time_hours':(0,24)},'functional_baseline':{'attention_span_mins':(0,120)},
             'previous_therapy':{'duration_months':(0,None)},'goals':{'timeline_months':(0,None)}}
    lists={'medical':{'current_medications'},'previous_therapy':{'types'},'goals':{'priorities'}}
    text={'emergency_contact':{'name','phone'},'home_context':{'primary_caregiver'},
          'previous_therapy':{'progress_noted'},'consent_record':{'given_by'}}
    for field in {'medical','emergency_contact','home_context','functional_baseline','nutrition_profile','previous_therapy','goals','consent_record'}&data.keys():
        value=ensure_dict(data[field],field)
        for key,allowed in enums.get(field,{}).items():
            if key in value and (not isinstance(value[key],str) or value[key] not in allowed):
                raise AppError(422,'VALIDATION_ERROR',f'{field}.{key} has an unsupported value')
        for key in booleans.get(field,set()):
            if key in value and not isinstance(value[key],bool):raise AppError(422,'VALIDATION_ERROR',f'{field}.{key} must be a boolean')
        for key,(minimum,maximum) in numbers.get(field,{}).items():
            if key in value:
                if not isinstance(value[key],(int,float)) or isinstance(value[key],bool):
                    raise AppError(422,'VALIDATION_ERROR',f'{field}.{key} must be numeric')
                bounded_num(value[key],f'{field}.{key}',minimum,maximum)
        for key in lists.get(field,set()):
            if key in value:
                if not isinstance(value[key],list):raise AppError(422,'VALIDATION_ERROR',f'{field}.{key} must be a list')
                items=ensure_list(value[key],f'{field}.{key}',100)
                if any(not isinstance(item,str) for item in items):raise AppError(422,'VALIDATION_ERROR',f'{field}.{key} must contain strings')
        for key in text.get(field,set()):
            if key in value:req_str(value,key,0,1000)
        if field=='consent_record' and 'given_at' in value:
            if parse_dt(value['given_at'],'consent_record.given_at')>datetime.now(timezone.utc):
                raise AppError(422,'VALIDATION_ERROR','Consent date cannot be in the future')
        if field=='consent_record' and 'external_ai_providers' in value:
            providers=value['external_ai_providers']
            if not isinstance(providers,list) or len(providers)>3 or any(not isinstance(provider,str) or provider not in {'gemini','deepseek','mimo'} for provider in providers):
                raise AppError(422,'VALIDATION_ERROR','Consent providers must be a list of supported provider names')


def _reconcile_child_sessions(db,child,old_parent,removed_pairs):
    """Revoke obsolete bookings/invitees in the same child-edit transaction."""
    parent_changed=old_parent!=child.parent_id
    if not parent_changed and not removed_pairs:return
    from .sessions import cancel_session,_queue_calendar,_queue_session_event,_notify_session
    upcoming=db.query(models.Session).filter(models.Session.child_id==child.id,
        models.Session.status=='scheduled',models.Session.end_at>=datetime.now(timezone.utc))
    ids=sorted({row[0] for row in upcoming.with_entities(models.Session.therapist_id)})
    # The child is already locked by update(); keep the booking lock order.
    db.query(models.User).filter(models.User.id.in_(ids)).order_by(models.User.id).with_for_update().all()
    for session in upcoming.order_by(models.Session.id).with_for_update().populate_existing():
        if (session.therapist_id,session.type) in removed_pairs:
            cancel_session(db,session)
        elif parent_changed:
            if session.mode=='online':
                # Preserve a reconciliation intent even if Calendar was just
                # disconnected; the worker reports/retries provider failure.
                _queue_calendar(db,session,require_connection=False)
            db.flush();_queue_session_event(db,session);_notify_session(db,session,'updated')

def _visible(db,user,deleted=False):
    q=db.query(models.Child).filter(models.Child.deleted_at.is_not(None) if deleted else models.Child.deleted_at.is_(None))
    cid=center_id_for(user); q=q.filter(models.Child.center_id==cid)
    if user.role=="parent": q=q.filter(models.Child.parent_id==user.id)
    elif user.role=="therapist": q=q.join(models.ChildTherapist,models.ChildTherapist.child_id==models.Child.id).filter(models.ChildTherapist.therapist_id==user.id).distinct()
    return q

@router.get("")
def list_children(directory:bool=False,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    return children_dict(db,page.rows(_visible(db,user).order_by(models.Child.created_at.desc())),user,directory=directory)

@router.post("",status_code=201)
def create(data:ChildCreate=Body(...),actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    _validate_care_context(data)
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
    c.birth_date=dob.date()
    c.intake_schema_versions={key:1 for key in ('medical','emergency_contact','home_context','functional_baseline','nutrition_profile','previous_therapy','goals','consent_record') if key in data}
    for tid,tt,schedules in assigns: db.add(models.ChildTherapist(child_id=c.id,therapist_id=tid,therapy_type=tt,schedule=schedules))
    db.flush()
    from ..services.recurrence import ensure_next_sessions
    recurrence=ensure_next_sessions(db,c,actor)
    from ..services.audit import record_audit
    record_audit(db, actor=actor, action='child.created', resource='children', target_id=c.id, details={'name': c.name, 'parent_id': c.parent_id})
    return commit_result(db,{**child_dict(db,c),'recurrence':recurrence},201)

@router.get("/deleted")
def deleted(actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()): return children_dict(db,page.rows(_visible(db,actor,True).order_by(models.Child.deleted_at.desc())))

@router.get("/{child_id}")
def get(child_id:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")): return child_dict(db,get_child(db,user,child_id),user=user)

@router.patch("/{child_id}")
def update(child_id:str,data:ChildWrite=Body(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    if user.role=="parent": raise AppError(403,"FORBIDDEN","Parents cannot edit child enrollment")
    c=get_child(db,user,child_id,True)
    from ..services.edit_versions import require_edit_version
    require_edit_version(c,data.pop('expected_edit_version',None))
    old_parent=c.parent_id
    old_pairs={(a.therapist_id,a.therapy_type) for a in db.query(models.ChildTherapist).filter_by(child_id=c.id)} if 'therapists' in data else set()
    removed_pairs=set()
    allowed={
        'therapist':{'diagnosis','primary_concerns','therapy_targets','functional_baseline','goals','previous_therapy','home_context','severity'},
        'lead_therapist':{'diagnosis','primary_concerns','therapy_targets','functional_baseline','goals','previous_therapy','home_context','severity'},
        'clinical_psychologist':{'diagnosis','severity','functional_baseline','previous_therapy','primary_concerns'},
        'dietician':{'nutrition_profile'},
    }
    denied=set(data)-allowed.get(user.role,set()) if user.role!='center_head' else set()
    if denied:raise AppError(403,'FIELD_NOT_PERMITTED','This role cannot edit these child fields',{'fields':sorted(denied)})
    _validate_care_context(data)
    c.intake_schema_versions={**(c.intake_schema_versions or {}),**{key:1 for key in ('medical','emergency_contact','home_context','functional_baseline','nutrition_profile','previous_therapy','goals','consent_record') if key in data}}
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
        c.birth_date=dob.date()
    if "parent_id" in data:
        if user.role!="center_head": raise AppError(403,"FORBIDDEN","Only center head can reassign parent")
        ensure_same_center_user(db,user,data["parent_id"],{"parent"}); c.parent_id=data["parent_id"]
    if "therapists" in data:
        if user.role!="center_head": raise AppError(403,"FORBIDDEN","Only center head can change therapist assignments")
        assigns=_validate_assignments(db,user,data["therapists"]); db.query(models.ChildTherapist).filter_by(child_id=c.id).delete()
        removed_pairs=old_pairs-{(tid,tt) for tid,tt,_ in assigns}
        for tid,tt,schedules in assigns: db.add(models.ChildTherapist(child_id=c.id,therapist_id=tid,therapy_type=tt,schedule=schedules))
    db.flush()
    _reconcile_child_sessions(db,c,old_parent,removed_pairs)
    db.add(models.AuditEvent(actor_id=user.id,center_id=c.center_id,action='child.updated',target_id=c.id,details={'fields':sorted(data)}))
    recurrence=None
    if 'therapists' in data:
        db.flush()
        from ..services.recurrence import ensure_next_sessions
        recurrence=ensure_next_sessions(db,c,user)
    db.commit();result=child_dict(db,c,user=user)
    if recurrence is not None:result['recurrence']=recurrence
    return result

@router.delete("/{child_id}")
def remove(child_id: str, actor=Depends(require_roles("center_head")), db: Session = Depends(get_db, scope="function")):
    c = get_child(db, actor, child_id, True)
    from .sessions import cancel_session
    now = datetime.now(timezone.utc)
    for session in db.query(models.Session).filter(models.Session.child_id == c.id, models.Session.status == 'scheduled', models.Session.end_at >= now).with_for_update():
        cancel_session(db, session)
    for cls in (models.HomePlan, models.DietPlan):
        db.query(cls).filter_by(child_id=c.id, is_active=True).update({'is_active': False, 'retired_at': now})
    db.query(models.ChatThread).filter_by(child_id=c.id, is_active=True).update({'is_active': False})
    c.deleted_at = now
    c.deleted_by = actor.id
    db.add(models.AuditEvent(actor_id=actor.id, center_id=c.center_id, action='child.deleted', target_id=c.id, details={}))
    db.commit()
    return {'success': True}

@router.post('/{child_id}/photo')
def upload_photo(request:Request,child_id:str,photo:UploadFile=File(...),actor=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    from ..services.storage import save_upload_sync,commit_upload,enqueue_replaced_media
    child=get_child(db,actor,child_id);old=child.photo_url
    db.rollback()
    path,url=save_upload_sync(photo,category='photos',allowed={'image/jpeg':'.jpg','image/png':'.png','image/webp':'.webp'},max_bytes=5*1024*1024)
    actor=get_current_user(request,request.headers.get('authorization'),db)
    if actor.role!='center_head':raise AppError(403,'FORBIDDEN','Centre approval is required')
    child=get_child(db,actor,child_id,True)
    if child.photo_url!=old:raise AppError(409,'PHOTO_CHANGED','The child photo changed during upload; refresh before trying again')
    child.photo_url=url;enqueue_replaced_media(db,old)
    return commit_upload(db,path,lambda:child_dict(db,child))

@router.post("/{child_id}/restore")
def restore(child_id: str, actor=Depends(require_roles("center_head")), db: Session = Depends(get_db, scope="function")):
    c = db.query(models.Child).filter_by(id=child_id, center_id=actor.id).with_for_update().first()
    if not c or c.deleted_at is None:
        raise AppError(404, "NOT_FOUND", "Deleted child not found")
    c.deleted_at = None
    c.deleted_by = None
    db.add(models.AuditEvent(actor_id=actor.id, center_id=c.center_id, action='child.restored', target_id=c.id, details={}))
    db.commit()
    return child_dict(db, c)

@router.get("/{child_id}/snapshot")
def snapshot(child_id:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    c=get_child(db,user,child_id)
    from ..services.progress_snapshot import snapshot as build_snapshot
    return build_snapshot(db,c)
