"""Central append-only audit logging service for NaiviSense.

Records operational, clinical, and security actions with automatic sensitive-data redaction,
transaction coordination, role scoping, and cross-centre isolation.
"""
from __future__ import annotations
from datetime import datetime, timezone
import re
from typing import Any
from sqlalchemy.orm import Session
from sqlalchemy import or_

from .. import models
from ..errors import AppError
from ..tenancy import center_id_for, visible_children
from ..pagination import Page
from ..serializers import iso

SENSITIVE_KEYS = frozenset({
    'password', 'password_hash', 'smtp_password', 'token', 'access_token',
    'refresh_token', 'jwt', 'secret', 'authorization', 'cookie', 'bearer',
    'encryption_key', 'private_key', 'api_key', 'client_secret', 'state_secret'
})

CLINICAL_ACTIONS = frozenset({
    'child.created', 'child.updated', 'child.deleted', 'child.restored',
    'assessment.created', 'assessment.updated',
    'session.created', 'session.updated', 'session.cancelled', 'session.outcome', 'session.notes_recorded',
    'goal.created', 'goal.updated', 'review.created', 'review.updated',
    'home_plan.created', 'home_plan.updated', 'diet_plan.created', 'diet_plan.updated',
    'alert.created', 'alert.updated', 'concern.created', 'concern.updated',
    'attendance.recorded', 'attendance.corrected', 'verification.reviewed',
})


def redact_sensitive(val: Any) -> Any:
    """Recursively strip credentials, tokens, and secrets from audit details."""
    if isinstance(val, dict):
        cleaned = {}
        for k, v in val.items():
            k_lower = str(k).lower()
            if any(s in k_lower for s in SENSITIVE_KEYS):
                cleaned[k] = '[REDACTED]'
            else:
                cleaned[k] = redact_sensitive(v)
        return cleaned
    if isinstance(val, list):
        return [redact_sensitive(item) for item in val]
    return val


def record_audit(
    db: Session,
    *,
    actor: models.User | str | None,
    action: str,
    resource: str | None = None,
    target_id: str | None = None,
    center_id: str | None = None,
    details: dict | None = None,
    request_id: str | None = None,
    outcome: str = 'success',
) -> models.AuditEvent:
    """Write an append-only audit event in the caller's active database transaction."""
    actor_id: str | None = actor.id if isinstance(actor, models.User) else actor
    actor_role: str | None = actor.role if isinstance(actor, models.User) else None

    if not center_id and isinstance(actor, models.User) and actor.role != 'platform_admin':
        try:
            center_id = center_id_for(actor)
        except Exception:
            center_id = getattr(actor, 'center_id', None)

    raw_details = dict(details or {})
    clean_details = redact_sensitive(raw_details)

    clean_details.setdefault('outcome', outcome)
    if resource:
        clean_details.setdefault('entity_type', resource)
    if request_id:
        clean_details.setdefault('request_id', request_id)
    if actor_role:
        clean_details.setdefault('actor_role', actor_role)

    event = models.AuditEvent(
        actor_id=actor_id,
        center_id=center_id,
        action=action[:80],
        target_id=target_id[:24] if target_id else None,
        details=clean_details,
    )
    db.add(event)
    return event


def query_audit_logs(
    db: Session,
    user: models.User,
    *,
    action: str | None = None,
    resource: str | None = None,
    actor_id: str | None = None,
    child_id: str | None = None,
    from_date: datetime | None = None,
    to_date: datetime | None = None,
    outcome: str | None = None,
    page: Page | None = None,
) -> list[dict[str, Any]]:
    """Retrieve filtered, role-scoped audit logs with tenant isolation."""
    if user.role == 'parent':
        raise AppError(403, 'FORBIDDEN', 'Parents do not have access to administrative audit logs')

    query = db.query(models.AuditEvent)

    if user.role == 'platform_admin':
        # Platform admin accesses system-level metadata, excluding private clinical event details
        query = query.filter(
            or_(
                models.AuditEvent.center_id.is_(None),
                models.AuditEvent.action.like('centre.%'),
                models.AuditEvent.action.like('job.%'),
                models.AuditEvent.action.like('admin.%'),
                models.AuditEvent.action.like('membership.%'),
            )
        )
    else:
        cid = center_id_for(user)
        query = query.filter(models.AuditEvent.center_id == cid)

        if user.role == 'therapist':
            # Therapists see actions on assigned children or their own actions
            assigned_ids = [c.id for c in visible_children(db, user).all()]
            query = query.filter(
                or_(
                    models.AuditEvent.actor_id == user.id,
                    models.AuditEvent.target_id.in_(assigned_ids),
                )
            )
        elif user.role == 'dietician':
            query = query.filter(
                or_(
                    models.AuditEvent.actor_id == user.id,
                    models.AuditEvent.action.like('diet%'),
                    models.AuditEvent.action.like('nutrition%'),
                )
            )
        elif user.role == 'clinical_psychologist':
            query = query.filter(
                or_(
                    models.AuditEvent.actor_id == user.id,
                    models.AuditEvent.action.like('assessment%'),
                    models.AuditEvent.action.like('concern%'),
                    models.AuditEvent.action.like('review%'),
                )
            )

    if action:
        query = query.filter(models.AuditEvent.action.ilike(f'%{action}%'))
    if actor_id:
        query = query.filter(models.AuditEvent.actor_id == actor_id)
    if child_id:
        query = query.filter(models.AuditEvent.target_id == child_id)
    if from_date:
        query = query.filter(models.AuditEvent.created_at >= from_date)
    if to_date:
        query = query.filter(models.AuditEvent.created_at <= to_date)

    query = query.order_by(models.AuditEvent.created_at.desc(), models.AuditEvent.id.desc())

    rows = page.rows(query) if page else query.limit(50).all()

    # Batch load actors for human-readable labels
    actor_ids = {r.actor_id for r in rows if r.actor_id}
    actors = {u.id: u for u in db.query(models.User).filter(models.User.id.in_(actor_ids)).all()} if actor_ids else {}

    result = []
    for r in rows:
        act = actors.get(r.actor_id)
        d = dict(r.details or {})
        if user.role == 'platform_admin' and r.action in CLINICAL_ACTIONS:
            d = {'note': '[Clinical Content Protected]'}

        result.append({
            'id': r.id,
            'actor_id': r.actor_id,
            'actor_name': act.name if act else 'System',
            'actor_role': act.role if act else d.get('actor_role', 'system'),
            'center_id': r.center_id,
            'action': r.action,
            'target_id': r.target_id,
            'entity_type': d.get('entity_type'),
            'outcome': d.get('outcome', 'success'),
            'details': d,
            'created_at': iso(r.created_at),
        })
    return result
