"""Compare private draft revisions while the parent session row is locked."""
from .. import models
from ..errors import AppError
from ..serializers import iso


def draft_for(db, session_id, actor_id):
    return db.query(models.SessionNoteDraft).filter_by(session_id=session_id, actor_id=actor_id).first()


def draft_version(row):
    return iso(row.updated_at) if row else 'none'


def require_draft_version(row, expected):
    if expected != draft_version(row):
        raise AppError(409, 'DRAFT_CONFLICT', 'Your draft changed in another editor. Keep this editor open and compare the newer draft before saving or discarding.')
