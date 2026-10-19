"""Centre admission and password gates shared by HTTP and realtime."""
from .. import models
from ..errors import AppError

def require_active_centre(db,user,request=None):
    if user.role=='platform_admin':return
    center_id=user.id if user.role=='center_head' else user.center_id
    profile=db.get(models.CenterProfile,center_id) if center_id else None
    status=profile.status if profile else 'pending'
    if request:
        request.state.centre_status=status
        path=request.url.path.rstrip('/')
        if path.startswith('/api/v1/auth/') or (request.method=='GET' and path=='/api/v1/users/me'):
            return
        if user.role=='center_head' and ((path=='/api/v1/centre' and request.method in {'GET','PATCH'}) or
                (path=='/api/v1/centre/registration-doc' and request.method=='POST')):
            return
        # Pending applicants can review their own proof without clinical access.
        if (user.role=='center_head' and request.method=='GET' and profile and
                path==profile.registration_doc_url and path.startswith('/api/v1/media/documents/')):
            return
    if status!='active':
        raise AppError(403,'CENTRE_NOT_ACTIVE','Your centre is not active',details={'status':status,'reason':profile.status_reason if profile else None})

def require_password_change(user,request=None):
    if not user.must_change_password:return
    if request:
        path=request.url.path.rstrip('/')
        if path.startswith('/api/v1/auth/') or (request.method=='GET' and path=='/api/v1/users/me'):return
    raise AppError(403,'PASSWORD_CHANGE_REQUIRED','Change your temporary password before continuing')
