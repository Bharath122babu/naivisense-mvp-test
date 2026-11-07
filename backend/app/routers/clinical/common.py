from __future__ import annotations
import json, re
from ... import models
from ...tenancy import get_child, center_id_for
from ...serializers import model_dict
from ...errors import AppError

def _item(db, cls, user, i):
    if not i:
        raise AppError(404, "NOT_FOUND", "Record not found")
    x = db.get(cls, i)
    if not x or getattr(x, "center_id", None) != center_id_for(user):
        raise AppError(404, "NOT_FOUND", "Record not found")
    if getattr(x, "child_id", None):
        get_child(db, user, x.child_id)
    return x

def _revision_history(db, user, cls, record_id, page):
    from ...security import decrypt_secret
    row = _item(db, cls, user, record_id)
    records = page.rows(db.query(models.ClinicalRevision).filter_by(
        center_id=center_id_for(user), resource=cls.__tablename__, resource_id=row.id
    ).order_by(models.ClinicalRevision.created_at.desc()))
    return [{**model_dict(item, omit=('snapshot_encrypted',)),
             'content': json.loads(decrypt_secret(item.snapshot_encrypted))} for item in records]

def _child_param(data, query=None):
    return (data or {}).get("child_id") or (data or {}).get("childId") or query

def _query_alias(current, legacy, name):
    if current is not None and legacy is not None and current != legacy:
        raise AppError(422, 'CONFLICTING_FILTERS', f'Supply one consistent {name} filter')
    return current if current is not None else legacy

def _notify_team(db, child, user, kind):
    if user.role != 'parent':
        return
    ids = {child.center_id}
    ids.update(uid for (uid,) in db.query(models.ChildTherapist.therapist_id).filter_by(child_id=child.id))
    for (uid,) in db.query(models.User.id).filter(models.User.id.in_(ids), models.User.deleted_at.is_(None)):
        db.add(models.Notification(
            center_id=child.center_id,
            user_id=uid,
            type=kind,
            title='New parent ' + kind,
            body='A parent has raised an item for clinical review.',
            data={'child_id': child.id}
        ))

def _setting_key(key):
    if not re.fullmatch(r'[a-z0-9_.-]{1,120}', key):
        raise AppError(422, 'VALIDATION_ERROR', 'Invalid setting key')
