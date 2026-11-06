from __future__ import annotations
import base64, hashlib, hmac, os, secrets
from datetime import datetime, timedelta, timezone
from typing import Any
import jwt
from cryptography.fernet import Fernet, InvalidToken
from fastapi import Depends, Header, Request
from sqlalchemy.orm import Session
from .config import get_settings
from .db import get_db
from .errors import AppError
from . import models

settings=get_settings()

def new_id() -> str:
    return secrets.token_hex(12)

def _scrypt(password:str, salt:bytes) -> bytes:
    return hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1, dklen=32)

def hash_password(password:str) -> str:
    if len(password) < 8 or len(password) > 128:
        raise AppError(422,"WEAK_PASSWORD","Password must be 8-128 characters")
    salt=os.urandom(16); digest=_scrypt(password,salt)
    return "scrypt$"+base64.urlsafe_b64encode(salt).decode()+"$"+base64.urlsafe_b64encode(digest).decode()

def verify_password(password:str, encoded:str) -> bool:
    try:
        scheme,salt_s,digest_s=encoded.split("$",2)
        if scheme!="scrypt": return False
        salt=base64.urlsafe_b64decode(salt_s); expected=base64.urlsafe_b64decode(digest_s)
        return hmac.compare_digest(_scrypt(password,salt), expected)
    except Exception:
        return False

def _now(): return datetime.now(timezone.utc)

def issue_access(user:models.User, session_id:str) -> str:
    now=_now(); payload={"sub":user.id,"sid":session_id,"role":user.role,"center_id":user.center_id,"pv":hashlib.sha256(user.password_hash.encode()).hexdigest(),"type":"access","iss":settings.jwt_issuer,"aud":settings.jwt_audience,"iat":now,"exp":now+timedelta(minutes=settings.access_ttl_minutes),"jti":new_id()}
    return jwt.encode(payload, settings.jwt_access_secret, algorithm="HS256")

def issue_refresh(user:models.User, token_id:str) -> str:
    now=_now(); payload={"sub":user.id,"role":user.role,"center_id":user.center_id,"pv":hashlib.sha256(user.password_hash.encode()).hexdigest(),"type":"refresh","iss":settings.jwt_issuer,"aud":settings.jwt_audience,"iat":now,"exp":now+timedelta(days=settings.refresh_ttl_days),"jti":token_id}
    return jwt.encode(payload, settings.jwt_refresh_secret, algorithm="HS256")

def decode_token(token:str, refresh:bool=False) -> dict[str,Any]:
    try:
        return jwt.decode(token, settings.jwt_refresh_secret if refresh else settings.jwt_access_secret, algorithms=["HS256"], audience=settings.jwt_audience, issuer=settings.jwt_issuer)
    except jwt.PyJWTError:
        raise AppError(401,"UNAUTHORIZED","Token invalid or expired")

def authenticate_access(token:str, db:Session) -> models.User:
    payload=decode_token(token)
    if payload.get("type")!="access": raise AppError(401,"UNAUTHORIZED","Invalid token type")
    user=db.get(models.User, payload.get("sub"))
    if not user or user.deleted_at is not None: raise AppError(401,"UNAUTHORIZED","User not found or inactive")
    if not hmac.compare_digest(str(payload.get("pv","")),hashlib.sha256(user.password_hash.encode()).hexdigest()): raise AppError(401,"UNAUTHORIZED","Session expired; sign in again")
    row=db.get(models.RefreshSession,payload.get("sid")) if payload.get("sid") else None
    if not row or row.user_id!=user.id or row.revoked_at is not None:
        raise AppError(401,"UNAUTHORIZED","Session revoked; sign in again")
    expires=row.expires_at if row.expires_at.tzinfo else row.expires_at.replace(tzinfo=timezone.utc)
    if expires<=_now(): raise AppError(401,"UNAUTHORIZED","Session expired; sign in again")
    return user

def get_current_user(request:Request, authorization:str|None=Header(default=None), db:Session=Depends(get_db,scope="function")) -> models.User:
    token=authorization.split(" ",1)[1] if authorization and authorization.lower().startswith("bearer ") else request.cookies.get("ns_access")
    if not token: raise AppError(401,"UNAUTHORIZED","Authentication required")
    user=authenticate_access(token,db)
    db.info["actor_id"]=user.id
    db.info["access_session_id"]=decode_token(token).get("sid")
    request.state.actor_id=user.id
    request.state.session_id=decode_token(token).get('sid')
    request.state.center_id=user.id if user.role=="center_head" else user.center_id
    from .services.centre_access import require_active_centre,require_password_change
    require_active_centre(db,user,request)
    require_password_change(user,request)
    return user

def require_roles(*roles:str):
    def dep(user:models.User=Depends(get_current_user)):
        if user.role not in roles: raise AppError(403,"FORBIDDEN","Insufficient permissions")
        return user
    return dep

def _fernet() -> Fernet:
    raw=settings.field_encryption_key.encode() if settings.field_encryption_key else hashlib.sha256((settings.jwt_refresh_secret+"|fields").encode()).digest()
    if len(raw)!=44 or not raw.endswith(b"="):
        raw=base64.urlsafe_b64encode(hashlib.sha256(raw).digest())
    return Fernet(raw)

def encrypt_secret(value:str|None) -> str|None:
    if not value: return None
    return _fernet().encrypt(value.encode()).decode()

def decrypt_secret(value:str|None) -> str|None:
    if not value: return None
    try: return _fernet().decrypt(value.encode()).decode()
    except InvalidToken: raise AppError(500,"CREDENTIAL_DECRYPTION_FAILED","Stored credential could not be decrypted")
