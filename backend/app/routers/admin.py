"""Platform operations can review centres, never clinical records."""
from datetime import datetime,timezone
from fastapi import APIRouter,Body,Depends
from sqlalchemy.orm import Session
from pydantic import BaseModel,ConfigDict,Field
from typing import Literal
from .. import models
from ..db import get_db
from ..security import require_roles
from ..pagination import Page
from ..errors import AppError
from ..serializers import iso
from ..services.centre_codes import assign_code
from ..services.jobs import enqueue
from ..services.media_links import signed_url

router=APIRouter(prefix='/admin',tags=['platform administration'])

class Reason(BaseModel):
    model_config=ConfigDict(extra='forbid',str_strip_whitespace=True)
    reason:str=Field(min_length=5,max_length=1000)

def _dict(profile,head):
    return {'_id':profile.user_id,'head_name':head.name,'email':head.email,'phone':head.phone,
        'center_name':profile.center_name,'city':profile.city,'registration_number':profile.registration_number,
        'registration_doc_url':profile.registration_doc_url,'registration_doc_url_signed':signed_url(profile.registration_doc_url),
        'created_at':iso(profile.created_at),'status':profile.status,'status_reason':profile.status_reason,'centre_code':profile.centre_code}

@router.get('/centres')
def list_centres(status:Literal['pending','active','suspended','rejected']|None=None,
        actor=Depends(require_roles('platform_admin')),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    query=db.query(models.CenterProfile).join(models.User,models.User.id==models.CenterProfile.user_id).filter(models.User.deleted_at.is_(None))
    if status:query=query.filter(models.CenterProfile.status==status)
    rows=page.rows(query.order_by(models.CenterProfile.created_at,models.CenterProfile.user_id))
    return [_dict(row,db.get(models.User,row.user_id)) for row in rows]

def _transition(db,actor,centre_id,expected,target,reason=None):
    profile=db.query(models.CenterProfile).filter_by(user_id=centre_id).with_for_update().first()
    head=db.get(models.User,centre_id)
    if not profile or not head or head.deleted_at:raise AppError(404,'NOT_FOUND','Centre not found')
    if profile.status!=expected:raise AppError(409,'INVALID_CENTRE_STATE',f'Centre must be {expected} for this action')
    if target=='active':assign_code(db,profile)
    now=datetime.now(timezone.utc)
    profile.status=target;profile.status_reason=reason;profile.reviewed_by=actor.id;profile.reviewed_at=now
    action={'pending':'approved','active':'suspended','suspended':'reactivated'}[expected] if target!='rejected' else 'rejected'
    if target=='suspended':
        ids=db.query(models.User.id).filter((models.User.center_id==centre_id)|(models.User.id==centre_id))
        db.query(models.RefreshSession).filter(models.RefreshSession.user_id.in_(ids),models.RefreshSession.revoked_at.is_(None)).update({'revoked_at':now},synchronize_session=False)
    db.add(models.AuditEvent(actor_id=actor.id,center_id=centre_id,action='centre.'+action,target_id=centre_id,details={'status':target,'reason':reason}))
    if head.email:
        text=f'Your centre is {target}.'+(f' Centre ID: {profile.centre_code}.' if profile.centre_code else '')+(f' Reason: {reason}' if reason else '')
        enqueue(db,'account_email',{'user_id':head.id,'purpose':'notice','to':head.email,'subject':'NaiviSense centre '+action,'body':text},'centre-notice:'+models.new_id())
    db.commit();return _dict(profile,head)

@router.post('/centres/{centre_id}/approve')
def approve(centre_id:str,actor=Depends(require_roles('platform_admin')),db:Session=Depends(get_db,scope="function")):
    return _transition(db,actor,centre_id,'pending','active')

@router.post('/centres/{centre_id}/reject')
def reject(centre_id:str,data:Reason=Body(...),actor=Depends(require_roles('platform_admin')),db:Session=Depends(get_db,scope="function")):
    return _transition(db,actor,centre_id,'pending','rejected',data.reason)

@router.post('/centres/{centre_id}/suspend')
def suspend(centre_id:str,data:Reason=Body(...),actor=Depends(require_roles('platform_admin')),db:Session=Depends(get_db,scope="function")):
    return _transition(db,actor,centre_id,'active','suspended',data.reason)

@router.post('/centres/{centre_id}/reactivate')
def reactivate(centre_id:str,actor=Depends(require_roles('platform_admin')),db:Session=Depends(get_db,scope="function")):
    return _transition(db,actor,centre_id,'suspended','active')
