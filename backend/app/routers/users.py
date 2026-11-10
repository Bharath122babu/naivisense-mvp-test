from __future__ import annotations
from datetime import datetime, timezone
from fastapi import APIRouter, Body, Depends, File, UploadFile, Request
from sqlalchemy.orm import Session
from sqlalchemy import func
from ..pagination import Page
from ..db import get_db
from ..write_contracts import UserWrite
from .. import models
from ..security import get_current_user, require_roles, hash_password, encrypt_secret, new_id
from ..serializers import user_dict
from ..validation import req_str, ensure_phone, ensure_email, ensure_role, parse_dt, ensure_list, bounded_num, ensure_time
from ..errors import AppError
from ..operations import OperationRoute, commit_result
from ..contracts import StaffEnrollment
from ..tenancy import ensure_same_center_user
from ..services.storage import save_upload_sync, SAFE_DOC, commit_upload, enqueue_replaced_media
from ..config import get_settings

STAFF_ROLES={'therapist','lead_therapist','dietician','clinical_psychologist'}
MANAGED_ROLES=STAFF_ROLES|{'parent'}

router=APIRouter(prefix="/users",tags=["users"],route_class=OperationRoute)

def _check_unique(db,phone,email,exclude=None):
    q=db.query(models.User).filter(models.User.id!=exclude) if exclude else db.query(models.User)
    if q.filter(models.User.phone==phone).first(): raise AppError(409,"CONFLICT","Phone number already registered",details=[{"loc":["body","phone"],"type":"unique","msg":"Please check this field"}])
    if email and q.filter(models.User.email==email).first(): raise AppError(409,"CONFLICT","Email already registered",details=[{"loc":["body","email"],"type":"unique","msg":"Please check this field"}])


def _reconcile_member_calendar(db,actor,member_id):
    """Revise pending invitations when a current member address/access changes."""
    from .sessions import _queue_calendar
    now=datetime.now(timezone.utc)
    query=db.query(models.Session).join(models.Child,models.Child.id==models.Session.child_id).filter(
        models.Session.center_id==actor.id,models.Session.status=='scheduled',models.Session.mode=='online',
        models.Session.end_at>=now,(models.Session.therapist_id==member_id)|(models.Child.parent_id==member_id))
    ids=[row.id for row in query]
    # The caller may already hold the member's write lock. Only acquire session
    # locks here: taking child locks now would reverse booking's child -> user
    # order. The delivery worker independently resolves the live audience.
    for session in db.query(models.Session).filter(models.Session.id.in_(ids),
            models.Session.status=='scheduled',models.Session.mode=='online').order_by(models.Session.id).with_for_update():
        _queue_calendar(db,session,require_connection=False)

def _profile_dict(db,u):
    d=user_dict(u)
    if u.role in {"therapist","lead_therapist","dietician","clinical_psychologist"}:
        p=db.get(models.TherapistProfile,u.id)
        if p:
            from ..serializers import model_dict
            d["profile"]=model_dict(p,omit=("mail_password_encrypted",))
            slots=db.query(models.SessionTiming).filter_by(therapist_id=u.id).order_by(
                models.SessionTiming.day,models.SessionTiming.from_time,models.SessionTiming.id).all()
            canonical=[{key:getattr(slot,key) for key in ('day','from_time','to_time','mode','capacity')} for slot in slots]
            legacy=p.available_slots or []
            d['profile']['booking_availability']=canonical
            d['profile']['available_slots']=[{key:value for key,value in slot.items()
                if key not in {'mode','capacity'} or any(key in prior for prior in legacy)
                or key=='mode' and value!='offline' or key=='capacity' and value!=1} for slot in canonical]
            d['profile']['availability_state']='configured' if slots else 'unconfigured'
    return d


def _sync_availability(db,user,slots):
    validated=[]
    for slot in slots:
        if not isinstance(slot,dict):raise AppError(422,'VALIDATION_ERROR','Availability entries must be objects')
        day=int(bounded_num(slot.get('day'),'day',0,6,True));start=ensure_time(slot.get('from_time'),'from_time');end=ensure_time(slot.get('to_time'),'to_time')
        if start>=end:raise AppError(422,'VALIDATION_ERROR','Availability start must be before end')
        mode=slot.get('mode','offline')
        if mode not in {'offline','online'}:raise AppError(422,'VALIDATION_ERROR','Invalid availability mode')
        validated.append((day,start,end,mode))
    db.query(models.SessionTiming).filter_by(therapist_id=user.id).delete()
    for day,start,end,mode in set(validated):db.add(models.SessionTiming(center_id=user.center_id,therapist_id=user.id,day=day,from_time=start,to_time=end,mode=mode,capacity=1))

def _enrollment_limit(db,actor):
    if get_settings().secure_http:
        from ..services.rate_limits import consume
        consume(db,'enroll:centre:'+actor.id,30)
        consume(db,'enroll:centre-day:'+actor.id,300,86400)

def _enroll_staff(db,actor,data,role,request,commit=True):
    if actor.role!="center_head": raise AppError(403,"FORBIDDEN","Center head access required")
    settings=get_settings()
    # The approval caller reserves budgets before locking its transaction.
    # Database counter commits must never release those locks mid-approval.
    if commit:_enrollment_limit(db,actor)
    # The centre head can issue an initial therapist password. First login
    # still requires the therapist to replace it; other roles retain invitations.
    if role!='therapist' and data.get('password') is not None and (settings.production_like or settings.public_test_mode):
        raise AppError(422,'INVITATION_REQUIRED','Invite this member so they can choose their own password')
    name=req_str(data,"name",2,100); phone=ensure_phone(data.get("phone")); email=ensure_email(data.get("email")); password=_enrollment_password(data) if data.get("password") is not None else None; _check_unique(db,phone,email)
    u=models.User(id=new_id(),name=name,phone=phone,email=email,password_hash=hash_password(password) if password else "!invite",must_change_password=bool(password),role=role,is_verified=bool(password),center_id=actor.id); db.add(u); db.flush()
    if role=="parent": db.add(models.ParentProfile(user_id=u.id,center_id=actor.id))
    else:
        slots=ensure_list(data.get("available_slots",[]),"available_slots",50)
        for s in slots:
            if not isinstance(s,dict): raise AppError(422,"VALIDATION_ERROR","available_slots entries must be objects")
            d=bounded_num(s.get("day"),"day",0,6,True); start=ensure_time(s.get("from_time"),"from_time"); end=ensure_time(s.get("to_time"),"to_time")
            if start>=end:raise AppError(422,'VALIDATION_ERROR','Availability start must be before end')
        p=models.TherapistProfile(user_id=u.id,center_id=actor.id,qualification=str(data.get("qualification") or "")[:255],certifications=ensure_list(data.get("certifications",[]),"certifications"),years_experience=int(bounded_num(data.get("years_experience",0),"years_experience",0,80,True)),workplace_type=str(data.get("workplace_type") or "clinic"),organization_name=data.get("organization_name"),license_number=data.get("license_number"),age_groups=ensure_list(data.get("age_groups",[]),"age_groups"),conditions_handled=ensure_list(data.get("conditions_handled",[]),"conditions_handled"),therapy_methods=ensure_list(data.get("therapy_methods",[]),"therapy_methods"),session_modes=ensure_list(data.get("session_modes",[]),"session_modes"),session_duration=int(bounded_num(data.get("session_duration",45),"session_duration",15,240,True)),identity_proof_type=data.get("identity_proof_type"),available_slots=slots)
        if data.get("dob"):
            p.dob=parse_dt(data["dob"],"dob")
            if p.dob>datetime.now(timezone.utc):raise AppError(422,'VALIDATION_ERROR','dob cannot be in the future')
        if data.get("gender"): p.gender=data["gender"]
        db.add(p);_sync_availability(db,u,slots)
    db.flush()
    result=_profile_dict(db,u)
    if not password:
        from ..services.invitations import issue_invitation, invitation_origin
        result['invite_url']=issue_invitation(db,u,actor,invitation_origin(request))
    return commit_result(db,result,201) if commit else result

def _enrollment_password(data):
    value=data.get('password')
    minimum=12 if get_settings().production_like else 8
    if not isinstance(value,str) or not minimum<=len(value)<=128:
        raise AppError(422,'WEAK_PASSWORD',f'Password must be {minimum}-128 characters')
    return value

@router.post("/center-heads",status_code=201)
def enroll_center(request:Request,data:dict=Body(...),actor=Depends(require_roles('platform_admin')),db:Session=Depends(get_db,scope="function")):
    # Centres are provisioned by the operator after commercial onboarding.
    # Never create a tenant from an unauthenticated registration request.
    settings=get_settings()
    name=req_str(data,"name",2,100); phone=ensure_phone(data.get("phone")); email=ensure_email(data.get("email"))
    if settings.production_like and not email:raise AppError(422,'VALIDATION_ERROR','Recovery email is required')
    password=_enrollment_password(data) if data.get('password') is not None else None
    _check_unique(db,phone,email)
    uid=new_id(); u=models.User(id=uid,name=name,phone=phone,email=email,password_hash=hash_password(password) if password else '!invite',role="center_head",is_verified=bool(password) and not settings.production_like,center_id=uid,must_change_password=bool(password)); db.add(u); db.flush()
    creds=data.get("smtp_credentials") or {}; center_name=req_str(data,"center_name",2,160)
    cp=models.CenterProfile(
        user_id=uid, center_name=center_name, status="active",reviewed_by=actor.id,reviewed_at=datetime.now(timezone.utc),
        city=req_str(data,'city',0,80) if data.get('city') is not None else None,
        address=req_str(data,'address',0,2000) if data.get('address') is not None else None,
        registration_number=req_str(data,'registration_number',0,80) if data.get('registration_number') is not None else None,
        latitude=bounded_num(data["latitude"],"latitude",-90,90) if data.get("latitude") is not None else None,
        longitude=bounded_num(data["longitude"],"longitude",-180,180) if data.get("longitude") is not None else None,
        smtp_host=(str(creds.get("smtp_host")).strip()[:255] if creds.get("smtp_host") else None),
        smtp_port=int(bounded_num(creds.get("smtp_port",587),"smtp_port",1,65535,True)),
        smtp_secure=bool(creds.get("smtp_secure",False)),
        smtp_user=ensure_email(creds.get("smtp_user")),
        smtp_password_encrypted=encrypt_secret(creds.get("smtp_password")),
    )
    db.add(cp); db.flush()
    from ..services.centre_codes import assign_code
    assign_code(db,cp)
    result={"user":user_dict(u),"profile":{"user_id":uid,"center_name":cp.center_name,"centre_code":cp.centre_code}}
    if password is None:
        from ..services.invitations import issue_invitation,invitation_origin
        result['invite_url']=issue_invitation(db,u,actor,invitation_origin(request))
    elif settings.production_like:
        from .auth import _verification_email
        _verification_email(db,u,commit=False)
        result['verificationRequired']=True
    db.add(models.AuditEvent(actor_id=actor.id,center_id=uid,action='centre.created',target_id=uid,details={'status':'active'}))
    return commit_result(db,result,201)

@router.post("/therapists",status_code=201)
def enroll_therapist(request:Request,data:StaffEnrollment=Body(...),actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")): return _enroll_staff(db,actor,data.model_dump(mode='json',exclude_unset=True),"therapist",request)
@router.post("/parents",status_code=201)
def enroll_parent(request:Request,data:StaffEnrollment=Body(...),actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")): return _enroll_staff(db,actor,data.model_dump(mode='json',exclude_unset=True),"parent",request)
@router.post("/staff",status_code=201)
def enroll_staff(request:Request,data:StaffEnrollment=Body(...),actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    role=data.get("role");
    if role not in {"lead_therapist","dietician","clinical_psychologist"}: raise AppError(422,"VALIDATION_ERROR","Invalid staff role")
    return _enroll_staff(db,actor,data,role,request)

@router.get("/therapists-overview")
def overview(actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    out=[]
    users=page.rows(db.query(models.User).filter(models.User.center_id==actor.id,models.User.role.in_({"therapist","lead_therapist"}),models.User.deleted_at.is_(None)).order_by(models.User.name))
    ids=[u.id for u in users]
    profiles={p.user_id:p for p in db.query(models.TherapistProfile).filter(models.TherapistProfile.user_id.in_(ids)).all()}
    ratings={tid:(round(float(average),2),count) for tid,average,count in db.query(
        models.SessionFeedback.therapist_id,func.avg(models.SessionFeedback.rating),func.count(models.SessionFeedback.id)
    ).filter(models.SessionFeedback.center_id==actor.id,models.SessionFeedback.therapist_id.in_(ids)).group_by(models.SessionFeedback.therapist_id).all()}
    grouped={}
    for a,c in db.query(models.ChildTherapist,models.Child).join(models.Child,models.Child.id==models.ChildTherapist.child_id).filter(models.ChildTherapist.therapist_id.in_(ids),models.Child.deleted_at.is_(None)).all():
        grouped.setdefault(a.therapist_id,[]).append({"_id":c.id,"name":c.name,"diagnosis":c.diagnosis,"severity":c.severity or "","therapy_type":a.therapy_type})
    for u in users:
        p=profiles.get(u.id);children=grouped.get(u.id,[])
        average,count=ratings.get(u.id,(None,0))
        out.append({"_id":u.id,"name":u.name,"phone":u.phone,"specialties":p.conditions_handled if p else [],"therapy_methods":p.therapy_methods if p else [],"qualification":p.qualification if p else "","years_experience":p.years_experience if p else 0,"children":children,"session_rating_average":average,"session_rating_count":count})
    return out

@router.get("/staff")
def list_staff(role:str="therapist",actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    ensure_role(role); return [user_dict(u) for u in page.rows(db.query(models.User).filter(models.User.center_id==actor.id,models.User.role==role,models.User.deleted_at.is_(None)).order_by(models.User.name))]

@router.get("/deleted")
def deleted(role:str="therapist",actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    if role not in MANAGED_ROLES: raise AppError(422,"VALIDATION_ERROR","Unsupported managed role")
    return [user_dict(u) for u in page.rows(db.query(models.User).filter(models.User.center_id==actor.id,models.User.role==role,models.User.deleted_at.is_not(None)).order_by(models.User.deleted_at.desc()))]

@router.get("")
@router.get("/me")
def get_me(actor=Depends(get_current_user),db:Session=Depends(get_db,scope="function")): return _profile_dict(db,actor)

@router.patch("/me")
def update_me(data:UserWrite=Body(...),actor=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    actor.name=req_str(data,"name",2,100); db.commit(); return user_dict(actor)

@router.post("/me/photo")
def photo(request:Request,photo:UploadFile=File(...),actor=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    old=actor.photo_url
    db.rollback()
    path,url=save_upload_sync(photo,category="photos",allowed={"image/jpeg":".jpg","image/png":".png","image/webp":".webp"},max_bytes=5*1024*1024)
    actor=get_current_user(request,request.headers.get('authorization'),db)
    actor=db.query(models.User).filter_by(id=actor.id).populate_existing().with_for_update().one()
    if actor.photo_url!=old:raise AppError(409,'PHOTO_CHANGED','Your photo changed during upload. Refresh before trying again')
    actor.photo_url=url; enqueue_replaced_media(db,old)
    return commit_upload(db,path,lambda: user_dict(actor))

@router.post("/therapists/{user_id}/{doc_type}")
def therapist_doc(request:Request,user_id:str,doc_type:str,file:UploadFile=File(...),actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    if doc_type not in {"photo","degree","identity"}: raise AppError(422,"VALIDATION_ERROR","docType must be photo, degree, or identity")
    u=ensure_same_center_user(db,actor,user_id,STAFF_ROLES); p=db.get(models.TherapistProfile,u.id)
    old=u.photo_url if doc_type=="photo" else p.degree_certificate_url if doc_type=="degree" else p.identity_proof_url
    db.rollback()
    path,url=save_upload_sync(file,category="documents",allowed=SAFE_DOC,max_bytes=10*1024*1024)
    actor=get_current_user(request,request.headers.get('authorization'),db)
    if actor.role!='center_head':raise AppError(403,'FORBIDDEN','Centre approval is required')
    u=ensure_same_center_user(db,actor,user_id,STAFF_ROLES);p=db.get(models.TherapistProfile,u.id)
    current=u.photo_url if doc_type=='photo' else p.degree_certificate_url if doc_type=='degree' else p.identity_proof_url
    if current!=old:raise AppError(409,'DOCUMENT_CHANGED','This document changed during upload. Refresh before trying again')
    if doc_type=="photo": u.photo_url=url
    elif doc_type=="degree": p.degree_certificate_url=url
    else: p.identity_proof_url=url
    enqueue_replaced_media(db,old)
    return commit_upload(db,path,lambda: _profile_dict(db,u))

@router.get("/{user_id}")
def get_user(user_id:str,actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    u=ensure_same_center_user(db,actor,user_id); return _profile_dict(db,u)

@router.patch("/{user_id}")
def update_user(user_id:str,data:UserWrite=Body(...),actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    data=data.model_dump(mode='json',exclude_unset=True)
    u=ensure_same_center_user(db,actor,user_id,MANAGED_ROLES); phone=ensure_phone(data.get("phone",u.phone)); email=ensure_email(data.get("email",u.email)); _check_unique(db,phone,email,exclude=u.id)
    previous_email=u.email
    if "name" in data: u.name=req_str(data,"name",2,100)
    u.phone=phone; u.email=email
    if u.role in STAFF_ROLES:
        p=db.get(models.TherapistProfile,u.id)
        for field in ["qualification","organization_name","license_number","workplace_type","gender","identity_proof_type"]:
            if field in data: setattr(p,field,data[field])
        for field in ["certifications","conditions_handled","therapy_methods","age_groups","session_modes","available_slots"]:
            if field in data: setattr(p,field,ensure_list(data[field],field,100))
        if 'available_slots' in data:_sync_availability(db,u,data['available_slots'])
        if "years_experience" in data: p.years_experience=int(bounded_num(data["years_experience"],"years_experience",0,80,True))
        if "session_duration" in data: p.session_duration=int(bounded_num(data["session_duration"],"session_duration",15,240,True))
        if data.get("dob"): p.dob=parse_dt(data["dob"],"dob")
    if previous_email!=u.email:_reconcile_member_calendar(db,actor,u.id)
    db.commit(); return user_dict(u)

@router.delete("/{user_id}")
def delete_user(user_id:str,actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    u=ensure_same_center_user(db,actor,user_id,MANAGED_ROLES); u.deleted_at=datetime.now(timezone.utc); u.deleted_by=actor.id
    if u.role=='parent':_reconcile_member_calendar(db,actor,u.id)
    if u.role in STAFF_ROLES:
        from .sessions import cancel_session
        for session in db.query(models.Session).filter(models.Session.therapist_id==u.id,models.Session.status=='scheduled',models.Session.end_at>=u.deleted_at).with_for_update():cancel_session(db,session)
        db.query(models.ChildTherapist).filter_by(therapist_id=u.id).delete()
    db.query(models.RefreshSession).filter_by(user_id=u.id,revoked_at=None).update({'revoked_at':u.deleted_at})
    db.commit(); return {"success":True}

@router.post("/{user_id}/restore")
def restore_user(user_id:str,actor=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    u=db.get(models.User,user_id)
    if not u or u.center_id!=actor.id or u.role not in MANAGED_ROLES or u.deleted_at is None: raise AppError(404,"NOT_FOUND","Deleted user not found")
    u.deleted_at=None; u.deleted_by=None
    if u.role=='parent':_reconcile_member_calendar(db,actor,u.id)
    db.commit(); return user_dict(u)

@router.post('/{user_id}/resend-invite')
def resend_invite(user_id:str,request:Request,actor=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    user=ensure_same_center_user(db,actor,user_id,MANAGED_ROLES)
    user=db.query(models.User).filter_by(id=user.id).with_for_update().populate_existing().one()
    if user.password_hash!='!invite' and not user.must_change_password:raise AppError(409,'ALREADY_ACTIVATED','This user has already chosen a password')
    from ..services.invitations import issue_invitation, invitation_origin
    from datetime import datetime,timezone
    user.password_hash='!invite';user.must_change_password=False;user.is_verified=False
    db.query(models.RefreshSession).filter_by(user_id=user.id,revoked_at=None).update({'revoked_at':datetime.now(timezone.utc)})
    link=issue_invitation(db,user,actor,invitation_origin(request))
    db.commit();return {'_id':user.id,'invite_url':link}
