from __future__ import annotations
import hashlib
import hmac
import secrets
from urllib.parse import quote
from datetime import datetime, timedelta, timezone
from fastapi import APIRouter, Body, Depends, Request, Response
from sqlalchemy.orm import Session
from ..db import get_db
from .. import models
from ..security import hash_password, verify_password, issue_access, issue_refresh, decode_token, get_current_user, new_id
from ..serializers import user_dict
from ..validation import req_str, ensure_phone, ensure_role, ensure_email
from ..errors import AppError
from ..config import get_settings
from ..services.jobs import enqueue
from ..services.rate_limits import consume,check

router=APIRouter(prefix="/auth",tags=["auth"]); settings=get_settings()

def _hash_token(t:str)->str: return hashlib.sha256(t.encode()).hexdigest()
def _aware(dt):
    if dt is None: return None
    return dt if dt.tzinfo is not None else dt.replace(tzinfo=timezone.utc)
def _password(data):
    value=data.get("password")
    if not isinstance(value,str) or not 8<=len(value)<=128:
        raise AppError(422,"WEAK_PASSWORD","Password must be 8-128 characters")
    if settings.production_like and len(value)<12:
        raise AppError(422,"WEAK_PASSWORD","Use a password with at least 12 characters")
    return value
def _tokens(db:Session,u:models.User,request:Request):
    rid=new_id(); refresh=issue_refresh(u,rid)
    db.add(models.RefreshSession(id=rid,user_id=u.id,token_hash=_hash_token(refresh),expires_at=datetime.now(timezone.utc)+timedelta(days=settings.refresh_ttl_days),user_agent=request.headers.get("user-agent"),ip_address=request.client.host if request.client else None)); db.commit()
    return {"accessToken":issue_access(u,rid),"refreshToken":refresh}

def _auth_response(u,t,request,response):
    if request.headers.get("x-naivisense-client")=="web":
        secure=settings.secure_http
        response.set_cookie("ns_access",t["accessToken"],max_age=settings.access_ttl_minutes*60,httponly=True,secure=secure,samesite="strict",path="/")
        response.set_cookie("ns_refresh",t["refreshToken"],max_age=settings.refresh_ttl_days*86400,httponly=True,secure=secure,samesite="strict",path="/api/v1/auth")
        return {"user":user_dict(u),"cookieSession":True,"centreStatus":user_dict(u).get("centreStatus")}
    return {"user":user_dict(u),"accessToken":t["accessToken"],"refreshToken":t["refreshToken"],"tokens":t,"centreStatus":user_dict(u).get("centreStatus")}

def _limit(request,db,action,account=None):
    ip=getattr(request.state,'client_ip',None) or (request.client.host if request.client else "unknown")
    consume(db,f"auth:{action}:ip:{ip}",settings.auth_rate_limit_per_minute)
    if account: consume(db,f"auth:{action}:account:{account}",10)

@router.post("/register",status_code=201)
def register(request:Request,response:Response,data:dict=Body(...),db:Session=Depends(get_db,scope="function")):
    _limit(request,db,"register")
    if settings.secure_http:
        consume(db,'centre-register:ip:'+request.state.client_ip,5,86400)
        consume(db,'centre-register:global',100,86400)
    # Public registration creates an isolated center tenant only. Staff/parent
    # accounts must be enrolled by their center head; this closes self-assigned
    # tenant/role escalation present in the legacy service.
    role=ensure_role(data.get("role","center_head"))
    if role!="center_head": raise AppError(403,"PUBLIC_ROLE_FORBIDDEN","Public registration is limited to center heads")
    name=req_str(data,"name",2,100); phone=ensure_phone(data.get("phone")); password=_password(data)
    email=ensure_email(data.get("email"))
    if settings.production_like and not email:
        raise AppError(422,"VALIDATION_ERROR","Recovery email is required")
    if db.query(models.User).filter(models.User.phone==phone).first(): raise AppError(409,"CONFLICT","Phone number already registered")
    if email and db.query(models.User).filter(models.User.email==email).first(): raise AppError(409,"CONFLICT","Email already registered")
    uid=new_id(); u=models.User(id=uid,name=name,phone=phone,email=email,password_hash=hash_password(password),role=role,center_id=uid)
    db.add(u); db.flush()
    db.add(models.CenterProfile(user_id=uid,center_name=req_str({'center_name':data.get('center_name') or name},'center_name',2,160),
        city=req_str(data,'city',0,80) if data.get('city') is not None else None,
        address=req_str(data,'address',0,2000) if data.get('address') is not None else None,
        registration_number=req_str(data,'registration_number',0,80) if data.get('registration_number') is not None else None,status='pending'))
    db.flush()
    if settings.production_like:
        _verification_email(db,u)
        return {"user":user_dict(u),"verificationRequired":True,"centreStatus":"pending"}
    tokens=_tokens(db,u,request); return _auth_response(u,tokens,request,response)

@router.post("/login")
def login(request:Request,response:Response,data:dict=Body(...),db:Session=Depends(get_db,scope="function")):
    raw_phone=str(data.get('phone') or '')
    try:phone=ensure_phone(raw_phone)
    except AppError:phone=None
    password=str(data.get("password") or "")
    _limit(request,db,"login")
    ip=getattr(request.state,'client_ip',None) or (request.client.host if request.client else 'unknown')
    pair=f'auth:login:account-ip:{phone or raw_phone[:40]}:{ip}'
    global_key=f'auth:login:account:{phone or raw_phone[:40]}'
    check(db,pair,10);check(db,global_key,50)
    if not phone or not 8<=len(password)<=128:
        consume(db,pair,10);consume(db,global_key,50)
        raise AppError(401,"UNAUTHORIZED","Invalid phone or password")
    u=db.query(models.User).filter(models.User.phone==phone,models.User.deleted_at.is_(None)).first()
    if not u or not verify_password(password,u.password_hash):
        consume(db,pair,10);consume(db,global_key,50)
        raise AppError(401,"UNAUTHORIZED","Invalid phone or password")
    if settings.production_like and u.role=="center_head" and not u.is_verified:
        raise AppError(403,"EMAIL_UNVERIFIED","Verify your email before signing in. Use the verification link or request a new one.")
    return _auth_response(u,_tokens(db,u,request),request,response)

@router.post("/refresh")
def refresh(request:Request,response:Response,data:dict=Body(default={}),db:Session=Depends(get_db,scope="function")):
    token=request.cookies.get("ns_refresh") if request.headers.get("x-naivisense-client")=="web" else data.get("refreshToken") or data.get("refresh_token")
    if not isinstance(token,str): raise AppError(401 if request.headers.get("x-naivisense-client")=="web" else 422,"UNAUTHORIZED","Refresh session is required")
    payload=decode_token(token,refresh=True)
    if payload.get("type")!="refresh": raise AppError(401,"UNAUTHORIZED","Invalid token type")
    rid=payload.get("jti")
    row=db.query(models.RefreshSession).filter(models.RefreshSession.id==rid).with_for_update().first()
    if not row or row.token_hash!=_hash_token(token) or row.revoked_at is not None or _aware(row.expires_at) < datetime.now(timezone.utc): raise AppError(401,"UNAUTHORIZED","Refresh token invalid or already used")
    u=db.get(models.User,payload.get("sub"))
    if not u or u.deleted_at is not None: raise AppError(401,"UNAUTHORIZED","User not found")
    if not hmac.compare_digest(str(payload.get("pv","")),hashlib.sha256(u.password_hash.encode()).hexdigest()): raise AppError(401,"UNAUTHORIZED","Session expired; sign in again")
    new_rid=new_id(); new_refresh=issue_refresh(u,new_rid); now=datetime.now(timezone.utc)
    row.revoked_at=now; row.replaced_by=new_rid
    db.add(models.RefreshSession(id=new_rid,user_id=u.id,token_hash=_hash_token(new_refresh),expires_at=now+timedelta(days=settings.refresh_ttl_days),user_agent=request.headers.get("user-agent"),ip_address=request.client.host if request.client else None)); db.commit()
    t={"accessToken":issue_access(u,new_rid),"refreshToken":new_refresh}; return _auth_response(u,t,request,response)

@router.post("/logout",status_code=204)
def logout(request:Request,response:Response,user:models.User=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    now=datetime.now(timezone.utc); db.query(models.RefreshSession).filter(models.RefreshSession.id==request.state.session_id,models.RefreshSession.user_id==user.id,models.RefreshSession.revoked_at.is_(None)).update({"revoked_at":now}); db.commit()
    response.delete_cookie("ns_access",path="/"); response.delete_cookie("ns_refresh",path="/api/v1/auth")
    return None

@router.post('/logout-all',status_code=204)
def logout_all(response:Response,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    db.query(models.RefreshSession).filter_by(user_id=user.id,revoked_at=None).update({'revoked_at':datetime.now(timezone.utc)})
    db.commit();response.delete_cookie('ns_access',path='/');response.delete_cookie('ns_refresh',path='/api/v1/auth')

@router.get("/me")
def me(user:models.User=Depends(get_current_user)): return user_dict(user)

@router.post("/forgot-password",status_code=202)
def forgot_password(request:Request,data:dict=Body(...),db:Session=Depends(get_db,scope="function")):
    email=ensure_email(data.get("email"))
    if not email: raise AppError(422,"VALIDATION_ERROR","Email is required")
    _limit(request,db,"recovery",email)
    if not settings.public_app_url or not all((settings.recovery_smtp_host,settings.recovery_smtp_user,settings.recovery_smtp_password,settings.recovery_smtp_from)):
        raise AppError(503,"RECOVERY_UNAVAILABLE","Password recovery email is not configured. Contact your center administrator or service operator.")
    if settings.production_like and not settings.public_app_url.startswith("https://"):
        raise AppError(503,"RECOVERY_UNAVAILABLE","Password recovery is not configured for secure delivery")
    u=db.query(models.User).filter(models.User.email==email,models.User.deleted_at.is_(None)).first()
    if u:
        now=datetime.now(timezone.utc)
        recent=db.query(models.PasswordReset).filter(models.PasswordReset.user_id==u.id,models.PasswordReset.created_at>now-timedelta(minutes=1)).first()
        if not recent:
            token=secrets.token_urlsafe(32)
            db.query(models.PasswordReset).filter(models.PasswordReset.user_id==u.id,models.PasswordReset.used_at.is_(None)).delete()
            db.add(models.PasswordReset(token_hash=_hash_token(token),user_id=u.id,expires_at=now+timedelta(minutes=30)))
            link=settings.public_app_url.rstrip("/")+"/#/reset-password?token="+quote(token,safe="")
            enqueue(db,'account_email',{'user_id':u.id,'purpose':'reset','token_hash':_hash_token(token),'to':email,
                'subject':'Reset your NaiviSense password','body':'Use this one-time link to reset your password. It expires in 30 minutes.\n\n'+link},'reset-email:'+_hash_token(token))
            db.commit()
    return {"message":"If this email is registered, a reset link will arrive shortly."}

@router.post("/reset-password")
def reset_password(request:Request,data:dict=Body(...),db:Session=Depends(get_db,scope="function")):
    _limit(request,db,"reset")
    token=req_str(data,"token",20,256)
    password=_password(data)
    row=db.query(models.PasswordReset).filter(models.PasswordReset.token_hash==_hash_token(token)).with_for_update().first()
    now=datetime.now(timezone.utc)
    if not row or row.used_at is not None or _aware(row.expires_at)<=now:
        raise AppError(400,"INVALID_RESET_TOKEN","This reset link is invalid or expired. Request a new one.")
    u=db.get(models.User,row.user_id)
    if not u or u.deleted_at is not None:
        raise AppError(400,"INVALID_RESET_TOKEN","This reset link is invalid or expired. Request a new one.")
    u.password_hash=hash_password(password);u.must_change_password=False
    row.used_at=now
    db.query(models.RefreshSession).filter(models.RefreshSession.user_id==u.id,models.RefreshSession.revoked_at.is_(None)).update({"revoked_at":now})
    db.commit()
    return {"message":"Password updated. Sign in with the new password."}

def _verification_email(db,u):
    now=datetime.now(timezone.utc)
    token=secrets.token_urlsafe(32)
    db.query(models.EmailVerification).filter_by(user_id=u.id,used_at=None).delete()
    db.add(models.EmailVerification(token_hash=_hash_token(token),user_id=u.id,expires_at=now+timedelta(minutes=30)))
    link=settings.public_app_url.rstrip("/")+"/#/verify-email?token="+quote(token,safe="")
    enqueue(db,'account_email',{'user_id':u.id,'purpose':'verify','token_hash':_hash_token(token),'to':u.email,
        'subject':'Verify your NaiviSense email','body':'Confirm your email using this one-time link. It expires in 30 minutes.\n\n'+link},'verify-email:'+_hash_token(token))
    db.commit()

@router.post("/verify-email")
def verify_email(request:Request,data:dict=Body(...),db:Session=Depends(get_db,scope="function")):
    _limit(request,db,"verify")
    token=req_str(data,"token",20,256); now=datetime.now(timezone.utc)
    row=db.query(models.EmailVerification).filter_by(token_hash=_hash_token(token)).with_for_update().first()
    if not row or row.used_at is not None or _aware(row.expires_at)<=now:
        raise AppError(400,"INVALID_VERIFICATION_TOKEN","This verification link is invalid or expired. Request a new one.")
    u=db.get(models.User,row.user_id)
    if not u or u.deleted_at is not None: raise AppError(400,"INVALID_VERIFICATION_TOKEN","This verification link is invalid or expired")
    u.is_verified=True; row.used_at=now
    db.add(models.AuditEvent(actor_id=u.id,center_id=u.center_id,action="account.email_verified",target_id=u.id,details={}))
    db.commit(); return {"message":"Email verified. You can now sign in."}

@router.post("/resend-verification",status_code=202)
def resend_verification(request:Request,data:dict=Body(...),db:Session=Depends(get_db,scope="function")):
    email=ensure_email(data.get("email"))
    if not email: raise AppError(422,"VALIDATION_ERROR","Email is required")
    _limit(request,db,"resend",email)
    if not settings.public_app_url or not all((settings.recovery_smtp_host,settings.recovery_smtp_user,settings.recovery_smtp_password,settings.recovery_smtp_from)): raise AppError(503,"RECOVERY_UNAVAILABLE","Account email delivery is not configured")
    u=db.query(models.User).filter_by(email=email,deleted_at=None,is_verified=False,role="center_head").first()
    if u:
        recent=db.query(models.EmailVerification).filter(models.EmailVerification.user_id==u.id,models.EmailVerification.created_at>datetime.now(timezone.utc)-timedelta(minutes=1)).first()
        if not recent: _verification_email(db,u)
    return {"message":"If this account needs verification, an email will arrive shortly."}

@router.post('/accept-invite')
def accept_invite(request:Request,response:Response,data:dict=Body(...),db:Session=Depends(get_db,scope="function")):
    _limit(request,db,'accept-invite')
    token=req_str(data,'token',20,256);password=_password(data)
    row=db.query(models.Invitation).filter_by(token_hash=_hash_token(token)).first()
    if not row:raise AppError(400,'INVALID_INVITATION','Invitation is expired, revoked or already used')
    # Use the same user-first lock order as resend/password change.
    user=db.query(models.User).filter_by(id=row.user_id,deleted_at=None).with_for_update().populate_existing().first()
    row=db.query(models.Invitation).filter_by(token_hash=_hash_token(token)).with_for_update().populate_existing().first()
    now=datetime.now(timezone.utc)
    if not row or row.used_at is not None or _aware(row.expires_at)<=now:
        raise AppError(400,'INVALID_INVITATION','Invitation is expired, revoked or already used')
    if not user or user.password_hash!='!invite':raise AppError(400,'INVALID_INVITATION','Invitation is no longer valid')
    from ..services.centre_access import require_active_centre
    require_active_centre(db,user)
    user.password_hash=hash_password(password);user.must_change_password=False;user.is_verified=True;row.used_at=now
    db.query(models.Invitation).filter_by(user_id=user.id,used_at=None).update({'used_at':now})
    db.add(models.AuditEvent(actor_id=user.id,center_id=user.center_id,action='invitation.accepted',target_id=user.id,details={}))
    return _auth_response(user,_tokens(db,user,request),request,response)

@router.post('/change-password')
def change_password(request:Request,response:Response,data:dict=Body(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    _limit(request,db,'change-password',user.id)
    current=req_str(data,'current_password',1,128)
    password=_password({'password':data.get('new_password')})
    user=db.query(models.User).filter_by(id=user.id).with_for_update().populate_existing().one()
    if not verify_password(current,user.password_hash):raise AppError(403,'WRONG_PASSWORD','Current password is incorrect')
    if hmac.compare_digest(current,password):raise AppError(422,'PASSWORD_UNCHANGED','Choose a different password')
    user.password_hash=hash_password(password);user.must_change_password=False
    now=datetime.now(timezone.utc)
    db.query(models.RefreshSession).filter_by(user_id=user.id,revoked_at=None).update({'revoked_at':now})
    db.query(models.PasswordReset).filter_by(user_id=user.id,used_at=None).update({'used_at':now})
    db.query(models.Invitation).filter_by(user_id=user.id,used_at=None).update({'used_at':now})
    db.add(models.AuditEvent(actor_id=user.id,center_id=user.center_id,action='password.changed',target_id=user.id,details={}))
    return _auth_response(user,_tokens(db,user,request),request,response)
