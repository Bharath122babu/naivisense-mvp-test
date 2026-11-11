"""Short-lived, session-bound media links; downloads still authorize the path."""
import hashlib,hmac,re,time
from datetime import datetime,timezone
from types import SimpleNamespace
from ..config import get_settings
from ..errors import AppError
from .. import models

PATTERN=re.compile(r'^/api/v1/media/(photos|videos|documents)/[a-f0-9]{24,64}\.[a-z0-9]+$')


def is_media_path(path):
    return isinstance(path,str) and bool(PATTERN.fullmatch(path))


def _signature(path,expires,actor,sid,password_hash):
    key=hashlib.sha256((get_settings().jwt_access_secret+'|media-session-v2').encode()).digest()
    version=hashlib.sha256(password_hash.encode()).hexdigest()
    return hmac.new(key,f'{path}\n{expires}\n{actor}\n{sid}\n{version}'.encode(),hashlib.sha256).hexdigest()


def _active_session(db,actor,sid):
    seen=set()
    for _ in range(32):
        if not isinstance(sid,str) or sid in seen:break
        seen.add(sid)
        row=db.get(models.RefreshSession,sid,populate_existing=True)
        if not row or row.user_id!=actor:break
        if row.revoked_at is not None:
            if not row.replaced_by:break
            sid=row.replaced_by
            continue
        expires=row.expires_at
        if expires.tzinfo is None:expires=expires.replace(tzinfo=timezone.utc)
        if expires<=datetime.now(timezone.utc):break
        return row
    raise AppError(401,'MEDIA_SESSION_EXPIRED','This media link is no longer authorized. Refresh and sign in again.')


def signed_url(path, *, db=None):
    if not is_media_path(path) or path.startswith('/api/v1/media/videos/') or db is None:return None
    actor=db.info.get('actor_id');sid=db.info.get('access_session_id')
    if not actor or not sid:return None
    user=db.get(models.User,actor)
    if not user or user.deleted_at is not None:return None
    try:session=_active_session(db,actor,sid)
    except AppError:return None
    expires=int(time.time())+3600
    signature=_signature(path,expires,actor,session.id,user.password_hash)
    return f'{path}?expires={expires}&actor={actor}&sid={session.id}&signature={signature}'


def signed_actor(db,path,expires,signature,actor,sid):
    if (not is_media_path(path) or path.startswith('/api/v1/media/videos/')
            or not isinstance(expires,int) or isinstance(expires,bool)
            or not int(time.time())<=expires<=int(time.time())+3600
            or not isinstance(signature,str) or not re.fullmatch(r'[a-f0-9]{64}',signature)
            or not isinstance(actor,str) or not re.fullmatch(r'[a-f0-9]{24}',actor)
            or not isinstance(sid,str) or not re.fullmatch(r'[a-f0-9]{24}',sid)):
        raise AppError(401,'INVALID_MEDIA_LINK','This media link is invalid or expired. Refresh to request a new link.')
    user=db.get(models.User,actor,populate_existing=True)
    if not user or user.deleted_at is not None or not hmac.compare_digest(signature,_signature(path,expires,actor,sid,user.password_hash)):
        raise AppError(401,'INVALID_MEDIA_LINK','This media link is invalid or expired. Refresh to request a new link.')
    session=_active_session(db,actor,sid)
    from .centre_access import require_active_centre,require_password_change
    # Preserve the existing pending-head exception for their registration proof.
    request=SimpleNamespace(method='GET',url=SimpleNamespace(path=path),state=SimpleNamespace())
    require_active_centre(db,user,request)
    require_password_change(user)
    db.info['actor_id']=user.id
    db.info['access_session_id']=session.id
    return user
