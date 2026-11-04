from __future__ import annotations
from sqlalchemy.orm import Session
from . import models
from .errors import AppError

def center_id_for(user:models.User)->str:
    if user.role=='platform_admin':raise AppError(403,'FORBIDDEN','Platform admins cannot access centre records')
    if user.role=="center_head": return user.id
    if not user.center_id: raise AppError(403,"TENANT_MISSING","User is not assigned to a center")
    return user.center_id

def visible_children(db:Session,user:models.User):
    q=db.query(models.Child).filter(models.Child.center_id==center_id_for(user),models.Child.deleted_at.is_(None))
    if user.role=="parent":
        q=q.filter(models.Child.parent_id==user.id)
    elif user.role=="therapist":
        q=q.filter(models.Child.id.in_(db.query(models.ChildTherapist.child_id).filter(models.ChildTherapist.therapist_id==user.id)))
    elif user.role not in {"center_head","lead_therapist","dietician","clinical_psychologist"}:
        raise AppError(403,"FORBIDDEN","Unsupported role")
    return q

def child_scope(db:Session,user:models.User,column):
    return column.in_(visible_children(db,user).with_entities(models.Child.id))

def get_child(db:Session,user:models.User,child_id:str,write:bool=False)->models.Child:
    if user.role not in {'parent','center_head','therapist','lead_therapist','dietician','clinical_psychologist'}:
        raise AppError(403,'FORBIDDEN','Unsupported clinical role')
    if not child_id: raise AppError(404,"NOT_FOUND","Child not found")
    c=db.query(models.Child).filter_by(id=child_id).populate_existing().with_for_update().first() if write else db.get(models.Child,child_id)
    if not c or c.deleted_at is not None: raise AppError(404,"NOT_FOUND","Child not found")
    if c.center_id!=center_id_for(user): raise AppError(403,"FORBIDDEN","Child belongs to another center")
    if user.role=="parent" and c.parent_id!=user.id: raise AppError(403,"FORBIDDEN","Child is not linked to this parent")
    if user.role in {"therapist","lead_therapist"}:
        exists=db.query(models.ChildTherapist).filter_by(child_id=c.id,therapist_id=user.id).first()
        if not exists and user.role!="lead_therapist": raise AppError(403,"FORBIDDEN","Child is not assigned to this therapist")
    return c

def ensure_same_center_user(db:Session,actor:models.User,user_id:str,roles:set[str]|None=None)->models.User:
    if not user_id: raise AppError(404,"NOT_FOUND","User not found")
    u=db.get(models.User,user_id)
    if not u or u.deleted_at is not None: raise AppError(404,"NOT_FOUND","User not found")
    if center_id_for(actor)!=(u.id if u.role=="center_head" else u.center_id): raise AppError(403,"FORBIDDEN","User belongs to another center")
    if roles and u.role not in roles: raise AppError(422,"VALIDATION_ERROR","User has an incompatible role")
    return u
