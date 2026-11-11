"""Private encrypted form drafts, separate from submitted care records."""
import json
import re
from datetime import datetime, timezone, timedelta
from fastapi import APIRouter, Body, Depends
from sqlalchemy.orm import Session
from sqlalchemy import false
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from .. import models
from ..db import get_db
from ..errors import AppError
from ..security import get_current_user, encrypt_secret, decrypt_secret
from ..tenancy import center_id_for, get_child
from ..validation import parse_dt

router=APIRouter(prefix='/form-drafts',tags=['private drafts'])


def _scope(db,user,key):
    if not re.fullmatch(r'[a-z0-9:_-]{1,120}',key):raise AppError(422,'VALIDATION_ERROR','Invalid draft identifier')
    if key.startswith(('child-enrollment:', 'staff-enrollment:')):
        if user.role!='center_head':raise AppError(403,'FORBIDDEN','Only centre heads can keep enrollment drafts')
        suffix=key.split(':',1)[1]
        if suffix!='new':
            if key.startswith('child-enrollment:'):get_child(db,user,suffix,True)
            else:
                from ..tenancy import ensure_same_center_user
                ensure_same_center_user(db,user,suffix,{'therapist','lead_therapist','dietician','clinical_psychologist'})
    elif key.startswith('assessment:'):
        parts=key.split(':')
        if len(parts)!=3 or parts[2] not in {'initial','monthly','quarterly'}:raise AppError(422,'VALIDATION_ERROR','Invalid assessment draft')
        if user.role not in {'therapist','lead_therapist'}:raise AppError(403,'FORBIDDEN','Clinical access required')
        get_child(db,user,parts[1],True)
    else:raise AppError(422,'VALIDATION_ERROR','Unsupported draft type')
    return center_id_for(user)


@router.get('/{key}')
def read(key:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope='function')):
    center=_scope(db,user,key)
    row=db.query(models.FormDraft).filter_by(actor_id=user.id,center_id=center,draft_key=key,actor_role=user.role).first()
    if not row:return {'content':None}
    updated=row.updated_at.replace(tzinfo=timezone.utc) if row.updated_at.tzinfo is None else row.updated_at
    if updated<datetime.now(timezone.utc)-timedelta(days=30):
        db.delete(row);db.commit()
        return {'content':None}
    return {'content':json.loads(decrypt_secret(row.content_encrypted)),'updated_at':updated.isoformat()}


@router.put('/{key}')
def save(key:str,data:dict=Body(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope='function')):
    center=_scope(db,user,key)
    content=data.get('content')
    if not isinstance(content,dict):raise AppError(422,'VALIDATION_ERROR','Draft content must be an object')
    encoded=json.dumps(content,ensure_ascii=False,separators=(',',':'))
    if len(encoded.encode())>250000:raise AppError(413,'DRAFT_TOO_LARGE','This draft is too large to save')
    insert=pg_insert if db.bind.dialect.name=='postgresql' else sqlite_insert
    encrypted=encrypt_secret(encoded)
    stmt=insert(models.FormDraft).values(actor_id=user.id,center_id=center,actor_role=user.role,draft_key=key,content_encrypted=encrypted)
    provided=data.get('expected_edit_version')
    condition=models.FormDraft.updated_at==parse_dt(provided,'expected_edit_version') if provided else false()
    saved=db.execute(stmt.on_conflict_do_update(index_elements=['actor_id','draft_key'],set_={
        'content_encrypted':encrypted,'actor_role':user.role,'center_id':center,'updated_at':datetime.now(timezone.utc)},where=condition).returning(models.FormDraft.id)).scalar_one_or_none()
    if saved is None:raise AppError(409,'EDIT_CONFLICT','Another form saved this draft. Continue editing here; reopen the other saved draft before replacing it.')
    db.commit()
    return {'saved':True}


@router.delete('/{key}',status_code=204)
def discard(key:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope='function')):
    _scope(db,user,key)
    db.query(models.FormDraft).filter_by(actor_id=user.id,draft_key=key).delete()
    db.commit()
