"""Single-use enrolment invitations; raw secrets exist only in links/jobs."""
import hashlib,secrets
from datetime import datetime,timedelta,timezone
from urllib.parse import quote
from .. import models
from ..config import get_settings
from .jobs import enqueue

def invitation_origin(request):
    settings=get_settings()
    if settings.production_like:return None  # Production requires PUBLIC_APP_URL.
    origin=request.headers.get('origin','').rstrip('/')
    return origin if origin in settings.origins else str(request.base_url).rstrip('/')

def issue_invitation(db,user,actor,app_origin=None):
    settings=get_settings()
    origin=settings.public_app_url.rstrip('/') or (app_origin or '').rstrip('/')
    if not origin:
        from ..errors import AppError
        raise AppError(503,'INVITATION_UNAVAILABLE','Configure PUBLIC_APP_URL before sending invitations')
    now=datetime.now(timezone.utc)
    db.query(models.Invitation).filter_by(user_id=user.id,used_at=None).update({'used_at':now})
    raw=secrets.token_urlsafe(32);digest=hashlib.sha256(raw.encode()).hexdigest()
    db.add(models.Invitation(token_hash=digest,user_id=user.id,created_by=actor.id,expires_at=now+timedelta(days=7)))
    link=origin+'/#/accept-invite?token='+quote(raw,safe='')
    if user.email:
        enqueue(db,'account_email',{'user_id':user.id,'purpose':'invite','token_hash':digest,'to':user.email,
            'subject':'Your NaiviSense invitation','body':'Choose your own password with this one-time link. It expires in seven days.\n\n'+link},'invite-email:'+digest)
    return link
