"""Centre-ID applications never authenticate or self-assign clinical privileges."""
import hashlib
import secrets
from datetime import datetime, timedelta, timezone
from typing import Annotated, Literal
from fastapi import APIRouter, Depends, Request
from pydantic import Field, StrictBool
from sqlalchemy import delete, update
from sqlalchemy.orm import Session
from .. import models
from ..contracts import WriteContract
from ..db import get_db
from ..errors import AppError
from ..pagination import Page
from ..security import require_roles
from ..services.rate_limits import consume
from ..validation import ensure_phone, ensure_email, req_str

router=APIRouter(tags=['membership'])

class JoinWrite(WriteContract):
    centre_code: Annotated[str,Field(min_length=5,max_length=20)]
    name: Annotated[str,Field(min_length=2,max_length=100)]
    phone: Annotated[str,Field(max_length=20)]
    email: Annotated[str,Field(max_length=254)] | None = None
    requested_role: Literal['parent','clinician']

class ReceiptWrite(WriteContract):
    receipt: Annotated[str,Field(min_length=32,max_length=128)]

class DecisionWrite(WriteContract):
    decision: Literal['approve','reject']
    identity_confirmed: StrictBool = False
    role: Literal['parent','therapist','lead_therapist','dietician','clinical_psychologist'] | None = None

def _ip(request):
    # The hardening middleware applies the configured trusted-proxy policy once.
    return getattr(request.state,'client_ip',None) or (request.client.host if request.client else 'unknown')

def _digest(value):return hashlib.sha256(value.encode()).hexdigest()

def _locked_centre(db,ident):
    # A write serializes SQLite transactions too; FOR UPDATE alone is ignored there.
    db.execute(update(models.CenterProfile.__table__).where(models.CenterProfile.user_id==ident).values(updated_at=models.CenterProfile.updated_at))
    profile=db.query(models.CenterProfile).filter_by(user_id=ident).with_for_update().populate_existing().first()
    head=db.get(models.User,ident)
    if not profile or profile.status!='active' or not head or head.deleted_at is not None:
        raise AppError(404,'CENTRE_UNAVAILABLE','Check the centre ID with your centre')
    return profile

@router.post('/auth/join-requests',status_code=202)
def submit(data:JoinWrite,request:Request,db:Session=Depends(get_db,scope="function")):
    phone=ensure_phone(data.phone);email=ensure_email(data.email)
    name=req_str({'name':data.name},'name',2,100)
    code=data.centre_code.strip().upper()
    consume(db,'join:ip:'+_ip(request),10,86400)
    consume(db,'join:phone:'+phone,3,86400)
    profile=db.query(models.CenterProfile).filter_by(centre_code=code,status='active').first()
    if not profile:raise AppError(404,'CENTRE_UNAVAILABLE','Check the centre ID with your centre')
    consume(db,'join:centre:'+profile.user_id,100,86400)
    now=datetime.now(timezone.utc)
    _locked_centre(db,profile.user_id)
    db.execute(delete(models.CentreJoinRequest).where(models.CentreJoinRequest.expires_at<now))
    q=db.query(models.CentreJoinRequest).filter_by(center_id=profile.user_id,status='pending')
    if q.count()>=100:
        raise AppError(429,'JOIN_QUEUE_FULL','This centre must review existing requests first',retryable=True)
    existing=db.query(models.User).filter(models.User.phone==phone).first()
    if existing or q.filter_by(phone=phone).first() or (email and db.query(models.User).filter_by(email=email).first()):
        raise AppError(409,'CONTACT_CENTRE','An account or request already uses these details. Sign in or contact your centre.')
    raw=secrets.token_urlsafe(32)
    row=models.CentreJoinRequest(center_id=profile.user_id,name=name,phone=phone,email=email,
        requested_role=data.requested_role,receipt_hash=_digest(raw),expires_at=now+timedelta(days=7))
    db.add(row);db.commit()
    return {'receipt':raw,'status':'pending','centre_name':profile.center_name,
        'message':'Your centre must verify your identity and approve. No account has been created. Keep your private receipt to check the result.'}

@router.post('/auth/join-status')
def status(data:ReceiptWrite,request:Request,db:Session=Depends(get_db,scope="function")):
    consume(db,'join-status:ip:'+_ip(request),30)
    row=db.query(models.CentreJoinRequest).filter_by(receipt_hash=_digest(data.receipt)).first()
    now=datetime.now(timezone.utc)
    if not row or _aware(row.expires_at)<=now:raise AppError(404,'REQUEST_UNAVAILABLE','Receipt is invalid or expired')
    # Never return identities, account IDs, invitation links or authentication tokens.
    return {'status':row.status,'message':{'pending':'Awaiting centre review.','approved':'Approved. Ask your centre for your private invitation to choose a password.','rejected':'Your centre did not approve this request. Contact the centre for help.'}[row.status]}

def _aware(value):return value if value.tzinfo else value.replace(tzinfo=timezone.utc)

@router.get('/centre/join-requests')
def queue(actor=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    rows=page.rows(db.query(models.CentreJoinRequest).filter_by(center_id=actor.id,status='pending')
        .filter(models.CentreJoinRequest.expires_at>datetime.now(timezone.utc)).order_by(models.CentreJoinRequest.created_at))
    return [{'_id':r.id,'name':r.name,'phone':r.phone,'email':r.email,'requested_role':r.requested_role,
        'created_at':r.created_at.isoformat(),'expires_at':r.expires_at.isoformat()} for r in rows]

@router.post('/centre/join-requests/{ident}/decision')
def decide(ident:str,data:DecisionWrite,request:Request,actor=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    consume(db,'join-decision:'+actor.id,30)
    if data.decision=='approve':
        from .users import _enrollment_limit
        _enrollment_limit(db,actor)
    _locked_centre(db,actor.id)
    row=db.query(models.CentreJoinRequest).filter_by(id=ident,center_id=actor.id).with_for_update().populate_existing().first()
    now=datetime.now(timezone.utc)
    if not row:raise AppError(404,'NOT_FOUND','Join request not found')
    if row.status!='pending' or _aware(row.expires_at)<=now:raise AppError(409,'REQUEST_CLOSED','This request is already decided or expired')
    result={}
    if data.decision=='approve':
        if not data.identity_confirmed:raise AppError(422,'IDENTITY_CHECK_REQUIRED','Verify the person and their contact details before approval')
        role=data.role or ('parent' if row.requested_role=='parent' else 'therapist')
        if (row.requested_role=='parent')!=(role=='parent'):
            raise AppError(422,'ROLE_MISMATCH','Approve a parent as parent or a clinician in a clinical role')
        from .users import _enroll_staff
        result=_enroll_staff(db,actor,{'name':row.name,'phone':row.phone,'email':row.email},role,request,commit=False)
        row.user_id=result['_id']
    row.status='approved' if data.decision=='approve' else 'rejected'
    row.reviewed_by=actor.id;row.reviewed_at=now;row.expires_at=now+timedelta(days=30)
    db.add(models.AuditEvent(actor_id=actor.id,center_id=actor.id,action='membership.'+row.status,target_id=row.id,
        details={'identity_confirmed':data.identity_confirmed,'role':result.get('role')}))
    db.commit()
    return {'status':row.status,**({'user_id':row.user_id,'invite_url':result['invite_url']} if result else {})}
