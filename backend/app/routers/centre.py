from fastapi import APIRouter,Body,Depends,File,UploadFile,Request
from sqlalchemy.orm import Session
from zoneinfo import ZoneInfo,ZoneInfoNotFoundError
from ..db import get_db
from .. import models
from ..security import get_current_user,require_roles
from ..tenancy import center_id_for
from ..errors import AppError
from ..contracts import CentreUpdate
from ..validation import ensure_phone,ensure_email,req_str

router=APIRouter(prefix='/centre',tags=['centre'])

def profile_dict(profile,user):
    fields=['center_name','address','city','contact_phone','contact_email','timezone','centre_code','status','status_reason']
    if user.role=='center_head':fields+=['latitude','longitude','geofence_m','registration_number','registration_doc_url']
    out={key:getattr(profile,key) for key in fields}
    if user.role=='center_head':
        from ..services.media_links import signed_url
        from sqlalchemy.orm import object_session
        out['registration_doc_url_signed']=signed_url(profile.registration_doc_url,db=object_session(profile))
    return out

@router.get('')
def get(user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    profile=db.get(models.CenterProfile,center_id_for(user))
    if not profile:raise AppError(404,'NOT_FOUND','Centre profile not found')
    return profile_dict(profile,user)

@router.patch('')
def update(data:CentreUpdate=Body(...),user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    profile=db.get(models.CenterProfile,user.id)
    if not profile:raise AppError(404,'NOT_FOUND','Centre profile not found')
    changes=data.model_dump(exclude_unset=True)
    if any(changes.get(key) is None for key in {'center_name','timezone','geofence_m'}&changes.keys()):raise AppError(422,'VALIDATION_ERROR','Centre name, timezone and radius cannot be empty')
    if 'center_name' in changes:changes['center_name']=req_str(changes,'center_name',2,160)
    if 'timezone' in changes:
        try:ZoneInfo(changes['timezone'])
        except (ZoneInfoNotFoundError,ValueError):raise AppError(422,'VALIDATION_ERROR','Invalid centre timezone')
    if ('latitude' in changes)!=('longitude' in changes) or ((changes.get('latitude') is None)!=(changes.get('longitude') is None)):
        raise AppError(422,'VALIDATION_ERROR','Latitude and longitude must be supplied together')
    if 'contact_phone' in changes and changes['contact_phone']:changes['contact_phone']=ensure_phone(changes['contact_phone'])
    if 'contact_email' in changes:changes['contact_email']=ensure_email(changes['contact_email'])
    for key,value in changes.items():setattr(profile,key,value.strip() if isinstance(value,str) else value)
    db.add(models.AuditEvent(actor_id=user.id,center_id=user.id,action='centre.updated',target_id=user.id,details={'fields':sorted(changes)}))
    db.commit();return profile_dict(profile,user)

@router.post('/registration-doc')
def registration_document(request:Request,document:UploadFile=File(...),user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    from ..services.storage import save_upload_sync,SAFE_DOC,commit_upload,enqueue_replaced_media
    profile=db.get(models.CenterProfile,user.id)
    if not profile:raise AppError(404,'NOT_FOUND','Centre profile not found')
    old=profile.registration_doc_url
    db.rollback()
    path,url=save_upload_sync(document,category='documents',allowed=SAFE_DOC)
    user=get_current_user(request,request.headers.get('authorization'),db)
    if user.role!='center_head':raise AppError(403,'FORBIDDEN','Centre approval is required')
    profile=db.query(models.CenterProfile).filter_by(user_id=user.id).populate_existing().with_for_update().one_or_none()
    if not profile:raise AppError(404,'NOT_FOUND','Centre profile not found')
    if profile.registration_doc_url!=old:raise AppError(409,'DOCUMENT_CHANGED','Registration proof changed during upload; refresh before trying again')
    profile.registration_doc_url=url
    db.add(models.AuditEvent(actor_id=user.id,center_id=user.id,action='centre.registration_document_updated',target_id=user.id,details={}))
    enqueue_replaced_media(db,old)
    return commit_upload(db,path,lambda:profile_dict(profile,user))
