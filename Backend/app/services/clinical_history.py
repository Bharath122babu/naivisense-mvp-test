"""Clinical revisions are private encrypted records, committed with business writes."""
import json
from datetime import datetime, date, timezone
from sqlalchemy import event, inspect
from sqlalchemy.types import DateTime, Date
from typing import Any
from .. import models
from ..db import SessionLocal
from ..errors import AppError
from ..security import encrypt_secret, decrypt_secret
from ..tenancy import center_id_for, visible_children, get_child
from ..serializers import model_dict, iso

TRACKED = {
    models.Child, models.Session, models.Assessment, models.Goal, models.Review,
    models.HomePlan, models.DietPlan, models.Alert, models.Concern, models.Payment, models.Verification
}
IGNORED = {'created_at', 'updated_at'}
IMMUTABLE_RESTORE_FIELDS = {'id', 'center_id', 'created_at', 'updated_at'}

RESOURCE_MAP: dict[str, Any] = {
    'children': models.Child,
    'child': models.Child,
    'sessions': models.Session,
    'session': models.Session,
    'assessments': models.Assessment,
    'assessment': models.Assessment,
    'goals': models.Goal,
    'goal': models.Goal,
    'reviews': models.Review,
    'review': models.Review,
    'home_plans': models.HomePlan,
    'home_plan': models.HomePlan,
    'diet_plans': models.DietPlan,
    'diet_plan': models.DietPlan,
    'alerts': models.Alert,
    'alert': models.Alert,
    'concerns': models.Concern,
    'concern': models.Concern,
    'verifications': models.Verification,
    'verification': models.Verification,
    'payments': models.Payment,
    'payment': models.Payment,
}

RESTORATION_ROLES: dict[str, set[str]] = {
    'children': {'center_head'},
    'sessions': {'center_head', 'lead_therapist', 'therapist'},
    'assessments': {'center_head', 'lead_therapist', 'clinical_psychologist'},
    'goals': {'center_head', 'lead_therapist', 'therapist'},
    'reviews': {'center_head', 'lead_therapist', 'therapist'},
    'home_plans': {'center_head', 'lead_therapist', 'therapist'},
    'diet_plans': {'center_head', 'dietician', 'lead_therapist'},
    'alerts': {'center_head', 'lead_therapist', 'therapist'},
    'concerns': {'center_head', 'lead_therapist', 'therapist', 'clinical_psychologist'},
    'verifications': {'center_head', 'lead_therapist'},
    'payments': {'center_head'},
}


def require_version(row, expected):
    if expected is None:
        raise AppError(428, 'EDIT_VERSION_REQUIRED', 'Refresh this record before editing it.')
    if row.version != expected:
        raise AppError(409, 'EDIT_CONFLICT', 'This record changed after you opened it. Refresh and compare before saving.')


@event.listens_for(SessionLocal, 'before_flush')
def enforce_immutability(db, *_):
    """Ensure audit events and clinical revisions can NEVER be modified or deleted."""
    for instance in list(db.dirty) + list(db.deleted):
        if isinstance(instance, (models.AuditEvent, models.ClinicalRevision)):
            state = inspect(instance)
            if not state.transient and not state.pending:
                raise AppError(
                    403,
                    'IMMUTABLE_RECORD',
                    'Audit records and clinical revisions are immutable and cannot be modified or deleted.',
                )


@event.listens_for(SessionLocal, 'before_flush')
def record_changes(db, *_):
    for row in list(db.new) + list(db.dirty) + list(db.deleted):
        if type(row) not in TRACKED:
            continue
        state = inspect(row)
        operation = 'create' if row in db.new else 'delete' if row in db.deleted else 'update'
        changes = {}
        snapshot = {}
        for column in state.mapper.column_attrs:
            name = column.key
            if name in IGNORED:
                continue
            value = getattr(row, name)
            snapshot[name] = value
            history = state.attrs[name].history
            if history.has_changes():
                changes[name] = {'before': history.deleted[0] if history.deleted else None, 'after': value}
        if operation == 'update' and not changes:
            continue
        if not row.id:
            row.id = models.new_id()
            snapshot['id'] = row.id
        if isinstance(row, (models.Goal, models.Review)):
            # SQLAlchemy increments this during the flush, after before_flush.
            snapshot['version'] = (row.version or 1) + (1 if operation == 'update' else 0)
        center = getattr(row, 'center_id', None)
        if not center:
            continue
        content = json.dumps(
            {
                'record': snapshot,
                'changes': changes,
                'correction_reason': db.info.get('clinical_correction_reason'),
            },
            default=str,
            separators=(',', ':'),
        )
        db.add(
            models.ClinicalRevision(
                center_id=center,
                child_id=row.id if isinstance(row, models.Child) else getattr(row, 'child_id', None),
                actor_id=db.info.get('actor_id'),
                resource=row.__tablename__,
                resource_id=row.id,
                operation=operation,
                changed_fields=sorted(changes),
                snapshot_encrypted=encrypt_secret(content),
            )
        )


def _resolve_model(resource_name: str):
    key = resource_name.lower().replace('-', '_')
    model = RESOURCE_MAP.get(key)
    if not model:
        raise AppError(404, 'UNKNOWN_RESOURCE', f'Resource {resource_name} is not version-tracked')
    return model


def _check_entity_access(db, user: models.User, model, record_id: str):
    if user.role == 'parent':
        raise AppError(403, 'FORBIDDEN', 'Parents do not have access to clinical revision history')
    if user.role == 'platform_admin':
        raise AppError(403, 'FORBIDDEN', 'Platform administrators cannot view private clinical revisions')

    cid = center_id_for(user)
    row = db.get(model, record_id)
    if not row or getattr(row, 'center_id', None) != cid:
        raise AppError(404, 'NOT_FOUND', f'{model.__name__} record not found')

    child_id = row.id if isinstance(row, models.Child) else getattr(row, 'child_id', None)
    if child_id and user.role == 'therapist':
        # Verify therapist has assignment to child
        assigned_ids = {c.id for c in visible_children(db, user).all()}
        if child_id not in assigned_ids:
            raise AppError(403, 'FORBIDDEN', 'You can only view revision history for assigned children')

    return row


def get_entity_revisions(db, user: models.User, resource_name: str, record_id: str, page=None) -> list[dict]:
    """Retrieve chronological revisions for an entity with decrypted snapshot data."""
    model = _resolve_model(resource_name)
    row = _check_entity_access(db, user, model, record_id)

    query = (
        db.query(models.ClinicalRevision)
        .filter_by(
            center_id=center_id_for(user),
            resource=model.__tablename__,
            resource_id=row.id,
        )
        .order_by(models.ClinicalRevision.created_at.desc(), models.ClinicalRevision.id.desc())
    )

    records = page.rows(query) if page else query.all()

    # Pre-load actor names
    actor_ids = {r.actor_id for r in records if r.actor_id}
    actors = {u.id: u for u in db.query(models.User).filter(models.User.id.in_(actor_ids)).all()} if actor_ids else {}

    results = []
    for item in records:
        try:
            content = json.loads(decrypt_secret(item.snapshot_encrypted))
        except Exception:
            content = {'error': 'Unable to decrypt historical snapshot'}

        act = actors.get(item.actor_id)
        results.append({
            'id': item.id,
            'resource': item.resource,
            'resource_id': item.resource_id,
            'child_id': item.child_id,
            'operation': item.operation,
            'changed_fields': item.changed_fields,
            'actor_id': item.actor_id,
            'actor_name': act.name if act else 'System',
            'actor_role': act.role if act else 'staff',
            'created_at': iso(item.created_at),
            'correction_reason': content.get('correction_reason'),
            'changes': content.get('changes', {}),
            'record_snapshot': content.get('record', {}),
        })
    return results


def get_revision_diff(db, user: models.User, resource_name: str, record_id: str, v1_id: str, v2_id: str | None = None) -> dict:
    """Compare two revisions or compare a revision against the live record."""
    model = _resolve_model(resource_name)
    row = _check_entity_access(db, user, model, record_id)
    cid = center_id_for(user)

    rev1 = db.get(models.ClinicalRevision, v1_id)
    if not rev1 or rev1.center_id != cid or rev1.resource_id != record_id:
        raise AppError(404, 'NOT_FOUND', 'Historical revision not found')

    content1 = json.loads(decrypt_secret(rev1.snapshot_encrypted))
    snap1 = content1.get('record', {})

    if v2_id:
        rev2 = db.get(models.ClinicalRevision, v2_id)
        if not rev2 or rev2.center_id != cid or rev2.resource_id != record_id:
            raise AppError(404, 'NOT_FOUND', 'Comparison revision not found')
        content2 = json.loads(decrypt_secret(rev2.snapshot_encrypted))
        snap2 = content2.get('record', {})
        v2_label = f"Revision {rev2.id[:8]} ({iso(rev2.created_at)})"
    else:
        # Compare against current live record
        snap2 = {c.key: getattr(row, c.key) for c in inspect(row).mapper.column_attrs if c.key not in IGNORED}
        v2_label = "Current live record"

    diff = {}
    all_keys = sorted(set(snap1.keys()) | set(snap2.keys()))
    for k in all_keys:
        val1 = snap1.get(k)
        val2 = snap2.get(k)
        if val1 != val2:
            diff[k] = {'before': val1, 'after': val2}

    return {
        'resource': model.__tablename__,
        'resource_id': record_id,
        'v1_id': rev1.id,
        'v1_label': f"Revision {rev1.id[:8]} ({iso(rev1.created_at)})",
        'v2_id': v2_id,
        'v2_label': v2_label,
        'changed_fields': list(diff.keys()),
        'diff': diff,
    }


def restore_revision(db, user: models.User, resource_name: str, record_id: str, revision_id: str, reason: str) -> dict:
    """Safely restore a record to a historical revision with full auditing and version tracking."""
    if not reason or len(reason.strip()) < 5:
        raise AppError(422, 'VALIDATION_ERROR', 'A clinical restoration reason of at least 5 characters is required')

    model = _resolve_model(resource_name)
    allowed_roles = RESTORATION_ROLES.get(model.__tablename__, {'center_head'})
    if user.role not in allowed_roles:
        raise AppError(403, 'FORBIDDEN', f'Role {user.role} is not permitted to restore {model.__tablename__} records')

    cid = center_id_for(user)
    rev = db.get(models.ClinicalRevision, revision_id)
    if not rev or rev.center_id != cid or rev.resource_id != record_id or rev.resource != model.__tablename__:
        raise AppError(404, 'NOT_FOUND', 'Historical revision not found for this record')

    # Load live record with row lock
    row = db.query(model).filter_by(id=record_id, center_id=cid).with_for_update().first()
    if not row:
        raise AppError(404, 'NOT_FOUND', f'{model.__name__} record not found')

    snapshot_content = json.loads(decrypt_secret(rev.snapshot_encrypted))
    historical_record = snapshot_content.get('record', {})

    restored_fields = []
    mapper = inspect(model)
    for k, v in historical_record.items():
        if k in IMMUTABLE_RESTORE_FIELDS or not hasattr(row, k):
            continue
        current_val = getattr(row, k)

        val_to_set = v
        if k in mapper.columns and isinstance(v, str):
            col_type = mapper.columns[k].type
            if isinstance(col_type, DateTime):
                try:
                    val_to_set = datetime.fromisoformat(v)
                except Exception:
                    pass
            elif isinstance(col_type, Date):
                try:
                    val_to_set = datetime.fromisoformat(v).date() if ('T' in v or ' ' in v) else date.fromisoformat(v[:10])
                except Exception:
                    pass

        is_equal = False
        if current_val == val_to_set:
            is_equal = True
        elif isinstance(current_val, (datetime, date)) and isinstance(val_to_set, (datetime, date)):
            is_equal = str(current_val) == str(val_to_set)
        elif isinstance(current_val, (datetime, date)) and isinstance(v, str):
            is_equal = iso(current_val) == v or str(current_val) == v

        if not is_equal:
            setattr(row, k, val_to_set)
            restored_fields.append(k)

    if not restored_fields:
        return {
            'success': True,
            'message': 'Record is already identical to the requested historical revision',
            'restored_fields': [],
            'resource_id': record_id,
        }

    db.info['clinical_correction_reason'] = f"Restored from revision {revision_id}: {reason.strip()}"
    db.info['actor_id'] = user.id

    # Emit audit event for restoration
    db.add(
        models.AuditEvent(
            actor_id=user.id,
            center_id=cid,
            action=f"{model.__tablename__}.restored",
            target_id=record_id,
            details={
                'revision_id': revision_id,
                'reason': reason.strip(),
                'entity_type': model.__tablename__,
                'restored_fields': sorted(restored_fields),
                'outcome': 'success',
            },
        )
    )

    db.commit()

    return {
        'success': True,
        'message': f"Record restored from revision {revision_id}",
        'restored_fields': sorted(restored_fields),
        'resource': model.__tablename__,
        'resource_id': record_id,
        'revision_id': revision_id,
    }
