"""FastAPI router for clinical audit logs, record revisions, diffs, and restorations."""
from __future__ import annotations
from datetime import datetime
from fastapi import APIRouter, Depends, Query, Body
from pydantic import BaseModel, Field, ConfigDict
from sqlalchemy.orm import Session
from typing import Literal

from .. import models
from ..db import get_db
from ..security import get_current_user, require_roles
from ..pagination import Page
from ..errors import AppError
from ..tenancy import center_id_for
from ..serializers import iso
from ..services.audit import query_audit_logs
from ..services.clinical_history import (
    get_entity_revisions,
    get_revision_diff,
    restore_revision,
)

router = APIRouter(prefix="/audit", tags=["audit trail & version history"])


class RestoreRequest(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    revision_id: str = Field(min_length=12, max_length=24)
    reason: str = Field(min_length=5, max_length=1000)


@router.get("/logs")
def list_audit_logs(
    action: str | None = None,
    resource: str | None = None,
    actor_id: str | None = None,
    child_id: str | None = None,
    from_date: datetime | None = None,
    to_date: datetime | None = None,
    outcome: str | None = None,
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db, scope="function"),
    page: Page = Depends(),
):
    """Retrieve filtered, paginated audit events with strict role and centre isolation."""
    return query_audit_logs(
        db,
        user,
        action=action,
        resource=resource,
        actor_id=actor_id,
        child_id=child_id,
        from_date=from_date,
        to_date=to_date,
        outcome=outcome,
        page=page,
    )


@router.get("/logs/{log_id}")
def get_audit_log(
    log_id: str,
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db, scope="function"),
):
    """Retrieve a single audit event record."""
    if user.role == "parent":
        raise AppError(403, "FORBIDDEN", "Parents do not have access to administrative audit logs")

    event = db.get(models.AuditEvent, log_id)
    if not event:
        raise AppError(404, "NOT_FOUND", "Audit log record not found")

    if user.role != "platform_admin":
        cid = center_id_for(user)
        if event.center_id != cid:
            raise AppError(404, "NOT_FOUND", "Audit log record not found")

    act = db.get(models.User, event.actor_id) if event.actor_id else None
    return {
        "id": event.id,
        "actor_id": event.actor_id,
        "actor_name": act.name if act else "System",
        "actor_role": act.role if act else "system",
        "center_id": event.center_id,
        "action": event.action,
        "target_id": event.target_id,
        "details": event.details,
        "created_at": iso(event.created_at),
    }


@router.get("/history/{resource}/{resource_id}")
def get_history(
    resource: str,
    resource_id: str,
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db, scope="function"),
    page: Page = Depends(),
):
    """Retrieve chronological revision history for a clinical entity."""
    return get_entity_revisions(db, user, resource, resource_id, page)


@router.get("/history/{resource}/{resource_id}/diff")
def get_diff(
    resource: str,
    resource_id: str,
    v1: str = Query(..., description="Target historical revision ID"),
    v2: str | None = Query(None, description="Optional comparison revision ID (defaults to live record)"),
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db, scope="function"),
):
    """Compare two revisions or compare a revision against the live record."""
    return get_revision_diff(db, user, resource, resource_id, v1, v2)


@router.post("/history/{resource}/{resource_id}/restore")
def restore(
    resource: str,
    resource_id: str,
    data: RestoreRequest = Body(...),
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db, scope="function"),
):
    """Restore an entity to a historical revision, generating an auditable new version."""
    return restore_revision(db, user, resource, resource_id, data.revision_id, data.reason)
