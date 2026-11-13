"""Private encrypted form drafts, separate from submitted care records."""
import json
import re
from datetime import datetime, timezone, timedelta
from typing import Optional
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

router = APIRouter(prefix='/form-drafts', tags=['private drafts'])


def _scope(db: Session, user, key: str) -> str:
    if not re.fullmatch(r'[a-z0-9:_-]{1,120}', key):
        raise AppError(422, 'VALIDATION_ERROR', 'Invalid draft identifier')

    if key.startswith(('child-enrollment:', 'staff-enrollment:')):
        if user.role != 'center_head':
            raise AppError(403, 'FORBIDDEN', 'Only centre heads can keep enrollment drafts')
        suffix = key.split(':', 1)[1]
        if suffix != 'new':
            if key.startswith('child-enrollment:'):
                get_child(db, user, suffix, True)
            else:
                from ..tenancy import ensure_same_center_user
                ensure_same_center_user(db, user, suffix, {'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'})

    elif key.startswith('assessment:'):
        parts = key.split(':')
        if len(parts) != 3 or parts[2] not in {'initial', 'monthly', 'quarterly'}:
            raise AppError(422, 'VALIDATION_ERROR', 'Invalid assessment draft')
        if user.role not in {'therapist', 'lead_therapist', 'clinical_psychologist'}:
            raise AppError(403, 'FORBIDDEN', 'Clinical access required')
        get_child(db, user, parts[1], True)

    elif key.startswith('session-notes:'):
        parts = key.split(':', 1)
        if len(parts) != 2 or not parts[1]:
            raise AppError(422, 'VALIDATION_ERROR', 'Invalid session draft identifier')
        if user.role not in {'therapist', 'lead_therapist', 'clinical_psychologist', 'center_head'}:
            raise AppError(403, 'FORBIDDEN', 'Therapy note access required')
        sess = db.query(models.Session).filter_by(id=parts[1]).first()
        if not sess or sess.center_id != center_id_for(user):
            raise AppError(404, 'NOT_FOUND', 'Session not found in this centre')

    elif key.startswith('home-plan:'):
        suffix = key.split(':', 1)[1]
        if user.role not in {'therapist', 'lead_therapist', 'center_head'}:
            raise AppError(403, 'FORBIDDEN', 'Therapist or clinical lead access required')
        if suffix != 'new':
            get_child(db, user, suffix, True)

    elif key.startswith('diet-plan:'):
        suffix = key.split(':', 1)[1]
        if user.role not in {'dietician', 'lead_therapist', 'center_head'}:
            raise AppError(403, 'FORBIDDEN', 'Dietician or clinical lead access required')
        if suffix != 'new':
            get_child(db, user, suffix, True)

    elif key.startswith('parent-alert:'):
        suffix = key.split(':', 1)[1]
        if user.role not in {'parent', 'therapist', 'center_head'}:
            raise AppError(403, 'FORBIDDEN', 'Parent or clinical access required')
        if suffix != 'new':
            get_child(db, user, suffix, True)

    elif key.startswith('concern:'):
        suffix = key.split(':', 1)[1]
        if user.role not in {'parent', 'therapist', 'lead_therapist', 'clinical_psychologist', 'center_head'}:
            raise AppError(403, 'FORBIDDEN', 'Access required')
        if suffix != 'new':
            get_child(db, user, suffix, True)

    elif key.startswith('clinical-observation:'):
        suffix = key.split(':', 1)[1]
        if user.role not in {'therapist', 'lead_therapist', 'clinical_psychologist'}:
            raise AppError(403, 'FORBIDDEN', 'Clinical access required')
        if suffix != 'new':
            get_child(db, user, suffix, True)

    else:
        raise AppError(422, 'VALIDATION_ERROR', 'Unsupported draft type')

    return center_id_for(user)


@router.get('')
def list_drafts(user=Depends(get_current_user), db: Session = Depends(get_db, scope='function')):
    """List manifest of encrypted drafts for the authenticated account."""
    center = center_id_for(user)
    rows = (
        db.query(models.FormDraft)
        .filter_by(actor_id=user.id, center_id=center)
        .order_by(models.FormDraft.updated_at.desc())
        .all()
    )
    items = []
    for r in rows:
        updated = r.updated_at.replace(tzinfo=timezone.utc) if r.updated_at.tzinfo is None else r.updated_at
        created = r.created_at.replace(tzinfo=timezone.utc) if r.created_at.tzinfo is None else r.created_at
        items.append({
            'id': r.id,
            'draft_key': r.draft_key,
            'actor_role': r.actor_role,
            'created_at': created.isoformat(),
            'updated_at': updated.isoformat(),
        })
    return {'items': items, 'total': len(items)}


@router.post('/batch-sync')
def batch_sync(payload: dict = Body(...), user=Depends(get_current_user), db: Session = Depends(get_db, scope='function')):
    """Atomically reconcile multiple local drafts with server revision conflict detection."""
    center = center_id_for(user)
    drafts = payload.get('drafts')
    if not isinstance(drafts, list):
        raise AppError(422, 'VALIDATION_ERROR', 'Drafts must be a list')
    if len(drafts) > 50:
        raise AppError(422, 'VALIDATION_ERROR', 'Batch cannot exceed 50 drafts')

    results = []
    insert = pg_insert if db.bind.dialect.name == 'postgresql' else sqlite_insert

    for item in drafts:
        if not isinstance(item, dict):
            continue
        key = item.get('draft_key')
        content = item.get('content')
        expected_version = item.get('expected_edit_version')
        local_id = item.get('local_draft_id')

        if not key or not isinstance(content, dict):
            results.append({
                'local_draft_id': local_id,
                'draft_key': key,
                'status': 'error',
                'message': 'Invalid draft structure',
            })
            continue

        try:
            _scope(db, user, key)
            encoded = json.dumps(content, ensure_ascii=False, separators=(',', ':'))
            if len(encoded.encode()) > 250000:
                results.append({
                    'local_draft_id': local_id,
                    'draft_key': key,
                    'status': 'error',
                    'message': 'This draft is too large to save',
                })
                continue

            # Check existing draft concurrency
            existing = db.query(models.FormDraft).filter_by(actor_id=user.id, draft_key=key).first()
            if existing:
                existing_updated = existing.updated_at.replace(tzinfo=timezone.utc) if existing.updated_at.tzinfo is None else existing.updated_at
                existing_iso = existing_updated.isoformat()
                if expected_version and existing_iso != expected_version:
                    server_content = None
                    try:
                        server_content = json.loads(decrypt_secret(existing.content_encrypted))
                    except Exception:
                        pass
                    results.append({
                        'local_draft_id': local_id,
                        'draft_key': key,
                        'status': 'conflict',
                        'server_version': existing_iso,
                        'server_content': server_content,
                        'message': 'Another session saved this draft. Reopen to compare before overwriting.',
                    })
                    continue

            encrypted = encrypt_secret(encoded)
            now_dt = datetime.now(timezone.utc)
            stmt = insert(models.FormDraft).values(
                actor_id=user.id,
                center_id=center,
                actor_role=user.role,
                draft_key=key,
                content_encrypted=encrypted,
            )

            condition = (
                models.FormDraft.updated_at == parse_dt(expected_version, 'expected_edit_version')
                if expected_version
                else false()
            )

            db.execute(
                stmt.on_conflict_do_update(
                    index_elements=['actor_id', 'draft_key'],
                    set_={
                        'content_encrypted': encrypted,
                        'actor_role': user.role,
                        'center_id': center,
                        'updated_at': now_dt,
                    },
                    where=condition if expected_version else None,
                )
            )
            db.commit()

            saved_row = db.query(models.FormDraft).filter_by(actor_id=user.id, draft_key=key).first()
            saved_updated = (
                saved_row.updated_at.replace(tzinfo=timezone.utc)
                if saved_row.updated_at.tzinfo is None
                else saved_row.updated_at
            ).isoformat()

            results.append({
                'local_draft_id': local_id,
                'draft_key': key,
                'status': 'synced',
                'server_version': saved_updated,
                'updated_at': saved_updated,
            })
        except AppError as e:
            results.append({
                'local_draft_id': local_id,
                'draft_key': key,
                'status': 'error',
                'message': e.message,
                'code': e.code,
            })
        except Exception as e:
            results.append({
                'local_draft_id': local_id,
                'draft_key': key,
                'status': 'error',
                'message': str(e),
            })

    return {'results': results, 'total': len(results)}


@router.get('/{key}')
def read(key: str, user=Depends(get_current_user), db: Session = Depends(get_db, scope='function')):
    center = _scope(db, user, key)
    row = db.query(models.FormDraft).filter_by(actor_id=user.id, center_id=center, draft_key=key, actor_role=user.role).first()
    if not row:
        return {'content': None}
    updated = row.updated_at.replace(tzinfo=timezone.utc) if row.updated_at.tzinfo is None else row.updated_at
    if updated < datetime.now(timezone.utc) - timedelta(days=30):
        db.delete(row)
        db.commit()
        return {'content': None}
    return {'content': json.loads(decrypt_secret(row.content_encrypted)), 'updated_at': updated.isoformat()}


@router.put('/{key}')
def save(key: str, data: dict = Body(...), user=Depends(get_current_user), db: Session = Depends(get_db, scope='function')):
    center = _scope(db, user, key)
    content = data.get('content')
    if not isinstance(content, dict):
        raise AppError(422, 'VALIDATION_ERROR', 'Draft content must be an object')
    encoded = json.dumps(content, ensure_ascii=False, separators=(',', ':'))
    if len(encoded.encode()) > 250000:
        raise AppError(413, 'DRAFT_TOO_LARGE', 'This draft is too large to save')

    insert = pg_insert if db.bind.dialect.name == 'postgresql' else sqlite_insert
    encrypted = encrypt_secret(encoded)
    stmt = insert(models.FormDraft).values(actor_id=user.id, center_id=center, actor_role=user.role, draft_key=key, content_encrypted=encrypted)
    provided = data.get('expected_edit_version')
    condition = models.FormDraft.updated_at == parse_dt(provided, 'expected_edit_version') if provided else false()

    saved = db.execute(
        stmt.on_conflict_do_update(
            index_elements=['actor_id', 'draft_key'],
            set_={
                'content_encrypted': encrypted,
                'actor_role': user.role,
                'center_id': center,
                'updated_at': datetime.now(timezone.utc),
            },
            where=condition if provided else None,
        ).returning(models.FormDraft.id)
    ).scalar_one_or_none()

    if saved is None and provided:
        raise AppError(409, 'EDIT_CONFLICT', 'Another form saved this draft. Continue editing here; reopen the other saved draft before replacing it.')
    db.commit()
    return {'saved': True}


@router.delete('/{key}', status_code=204)
def discard(key: str, user=Depends(get_current_user), db: Session = Depends(get_db, scope='function')):
    _scope(db, user, key)
    db.query(models.FormDraft).filter_by(actor_id=user.id, draft_key=key).delete()
    db.commit()
