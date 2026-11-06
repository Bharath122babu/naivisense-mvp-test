"""Read, release, call provider, then authorize again before publishing a result."""
from dataclasses import dataclass
from datetime import datetime, timezone
import hashlib,json
from .. import models
from ..errors import AppError
from ..tenancy import center_id_for, get_child
from .centre_access import require_active_centre, require_password_change


def release_read(db):
    if db.new or db.dirty or db.deleted:
        raise RuntimeError('Provider boundary cannot discard pending writes')
    # Preserve already-read scalar values for DTO construction without implicit
    # refreshes starting another transaction during provider I/O.
    db.expunge_all()
    db.rollback()


def _versions(db, center, child):
    rows = db.query(models.ResourceRevision.child_id, models.ResourceRevision.resource, models.ResourceRevision.revision).filter(
        models.ResourceRevision.center_id == center,
        models.ResourceRevision.child_id.in_(['', child] if child else [''])).all()
    corpus=db.query(models.KnowledgeDocument.id,models.KnowledgeDocument.updated_at,
                    models.KnowledgeDocument.metadata_json).filter(
        (models.KnowledgeDocument.center_id==center)|(models.KnowledgeDocument.center_id.is_(None))).all()
    lineage=[('@corpus',ident,hashlib.sha256(json.dumps([str(at),metadata],sort_keys=True,default=str).encode()).hexdigest()) for ident,at,metadata in corpus]
    return tuple(sorted([tuple(row) for row in rows]+lineage))


@dataclass(frozen=True)
class ProviderGuard:
    actor_id: str
    password_hash: str
    role: str
    center_id: str
    session_id: str | None
    child_id: str | None
    revisions: tuple

    @classmethod
    def capture(cls, db, actor, child=None):
        center = center_id_for(actor)
        return cls(actor.id, actor.password_hash, actor.role, center, db.info.get('access_session_id'),
                   child.id if child else None, _versions(db, center, child.id if child else None))

    def revalidate(self, db):
        db.expire_all()
        actor = db.get(models.User, self.actor_id)
        if not actor or actor.deleted_at is not None or actor.password_hash != self.password_hash:
            raise AppError(401, 'UNAUTHORIZED', 'Your access changed. Sign in again.')
        if actor.role != self.role or center_id_for(actor) != self.center_id:
            raise AppError(403, 'FORBIDDEN', 'Your access changed while this request was processing.')
        require_active_centre(db, actor)
        require_password_change(actor)
        if self.session_id:
            session = db.get(models.RefreshSession, self.session_id)
            expiry = session.expires_at if session else None
            if expiry and expiry.tzinfo is None:
                expiry = expiry.replace(tzinfo=timezone.utc)
            if not session or session.user_id != actor.id or session.revoked_at or expiry <= datetime.now(timezone.utc):
                raise AppError(401, 'UNAUTHORIZED', 'Session revoked. Sign in again.')
        child = get_child(db, actor, self.child_id, True) if self.child_id else None
        if _versions(db, self.center_id, self.child_id) != self.revisions:
            raise AppError(409, 'AI_CONTEXT_CHANGED', 'The care records changed while AI was processing. Refresh and ask again.', retryable=True)
        db.info['actor_id'] = actor.id
        return actor, child
