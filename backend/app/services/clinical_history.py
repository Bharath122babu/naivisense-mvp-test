"""Clinical revisions are private encrypted records, committed with business writes."""
import json
from sqlalchemy import event, inspect
from .. import models
from ..db import SessionLocal
from ..errors import AppError
from ..security import encrypt_secret

TRACKED = {models.Child, models.Session, models.Assessment, models.Goal, models.Review,
           models.HomePlan, models.DietPlan, models.Alert, models.Concern,models.Payment,models.Verification}
IGNORED = {'created_at', 'updated_at'}


def require_version(row, expected):
    if expected is None:
        raise AppError(428, 'EDIT_VERSION_REQUIRED', 'Refresh this record before editing it.')
    if row.version != expected:
        raise AppError(409, 'EDIT_CONFLICT', 'This record changed after you opened it. Refresh and compare before saving.')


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
        content = json.dumps({'record': snapshot, 'changes': changes,'correction_reason':db.info.get('clinical_correction_reason')}, default=str, separators=(',', ':'))
        db.add(models.ClinicalRevision(center_id=center, child_id=row.id if isinstance(row, models.Child) else getattr(row, 'child_id', None),
            actor_id=db.info.get('actor_id'), resource=row.__tablename__, resource_id=row.id,
            operation=operation, changed_fields=sorted(changes), snapshot_encrypted=encrypt_secret(content)))
