"""FastAPI Router for Smart Reminders, Notification Preferences, and Clinical Workflow Escalation."""
from __future__ import annotations

from datetime import datetime, timezone
from typing import Any
from fastapi import APIRouter, Depends, Body, Query
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from sqlalchemy import desc

from .. import models
from ..db import get_db
from ..errors import AppError
from ..security import require_roles
from ..tenancy import center_id_for
from ..serializers import model_dict, iso
from ..services.smart_reminders import (
    get_or_create_preferences,
    update_preferences,
    register_device_token,
    unregister_device_token,
    list_device_tokens,
    schedule_reminder,
    reschedule_reminder,
    cancel_reminders_for,
    sweep_and_dispatch_reminders,
    ensure_default_escalation_policies,
    evaluate_clinical_escalations,
    acknowledge_escalation,
    resolve_escalation,
)

router = APIRouter(prefix="/reminders", tags=["reminders"])

ALL_ROLES = (
    "parent",
    "therapist",
    "lead_therapist",
    "dietician",
    "clinical_psychologist",
    "center_head",
    "platform_admin",
)

STAFF_ROLES = (
    "therapist",
    "lead_therapist",
    "dietician",
    "clinical_psychologist",
    "center_head",
    "platform_admin",
)


def _rem_dict(obj: Any) -> dict[str, Any]:
    """Serialize model object ensuring both 'id' and '_id' keys are present."""
    if obj is None:
        return {}
    d = model_dict(obj)
    if "_id" in d and "id" not in d:
        d["id"] = d["_id"]
    elif "id" in d and "_id" not in d:
        d["_id"] = d["id"]
    return d


class UpdatePreferencesPayload(BaseModel):
    appointment_reminders: bool | None = None
    home_activity_reminders: bool | None = None
    documentation_reminders: bool | None = None
    clinical_review_reminders: bool | None = None
    diet_reminders: bool | None = None
    in_app_enabled: bool | None = None
    push_enabled: bool | None = None
    email_enabled: bool | None = None
    quiet_hours_enabled: bool | None = None
    quiet_hours_start: str | None = Field(None, pattern=r"^([01]\d|2[0-3]):[0-5]\d$")
    quiet_hours_end: str | None = Field(None, pattern=r"^([01]\d|2[0-3]):[0-5]\d$")
    timezone: str | None = Field(None, max_length=50)


class RegisterTokenPayload(BaseModel):
    token: str = Field(..., min_length=1, max_length=255)
    platform: str = Field("android", max_length=20)
    device_name: str | None = Field(None, max_length=100)


class UnregisterTokenPayload(BaseModel):
    token: str = Field(..., min_length=1, max_length=255)


class RescheduleReminderPayload(BaseModel):
    scheduled_at: datetime


class AcknowledgeEscalationPayload(BaseModel):
    notes: str | None = Field(None, max_length=500)


class ResolveEscalationPayload(BaseModel):
    resolution_notes: str = Field(..., min_length=3, max_length=1000)


class UpdatePolicyPayload(BaseModel):
    policy_type: str = Field(..., max_length=50)
    threshold_hours: int = Field(..., ge=1, le=720)
    target_role: str | None = Field(None, max_length=40)
    escalate_to_role: str | None = Field(None, max_length=40)
    business_hours_only: bool | None = None
    is_active: bool | None = None


# ---------------------------------------------------------------------------
# Preferences & Push Tokens
# ---------------------------------------------------------------------------

@router.get("/preferences")
def get_preferences(
    user: models.User = Depends(require_roles(*ALL_ROLES)),
    db: Session = Depends(get_db),
):
    """Retrieve the current user's notification preferences."""
    pref = get_or_create_preferences(db, user)
    db.commit()
    return _rem_dict(pref)


@router.put("/preferences")
def save_preferences(
    payload: UpdatePreferencesPayload,
    user: models.User = Depends(require_roles(*ALL_ROLES)),
    db: Session = Depends(get_db),
):
    """Update the current user's notification preferences and quiet hours."""
    data = payload.model_dump(exclude_unset=True)
    pref = update_preferences(db, user, data)
    db.commit()
    return _rem_dict(pref)


@router.post("/device-token")
def register_push_token(
    payload: RegisterTokenPayload,
    user: models.User = Depends(require_roles(*ALL_ROLES)),
    db: Session = Depends(get_db),
):
    """Register or refresh an active device push token."""
    device = register_device_token(
        db,
        user=user,
        token=payload.token,
        platform=payload.platform,
        device_name=payload.device_name,
    )
    db.commit()
    return _rem_dict(device)


@router.delete("/device-token/{token}")
def unregister_push_token(
    token: str,
    user: models.User = Depends(require_roles(*ALL_ROLES)),
    db: Session = Depends(get_db),
):
    """Deactivate a device push token."""
    success = unregister_device_token(db, user=user, token=token)
    db.commit()
    return {"success": success}


# ---------------------------------------------------------------------------
# Smart Reminders List & Management
# ---------------------------------------------------------------------------

@router.get("")
def list_reminders(
    category: str | None = Query(None),
    status: str | None = Query(None),
    limit: int = Query(50, ge=1, le=200),
    user: models.User = Depends(require_roles(*ALL_ROLES)),
    db: Session = Depends(get_db),
):
    """List reminders for the authenticated user."""
    query = db.query(models.SmartReminder).filter(models.SmartReminder.recipient_id == user.id)
    if category:
        query = query.filter(models.SmartReminder.category == category)
    if status:
        query = query.filter(models.SmartReminder.status == status)

    rows = query.order_by(desc(models.SmartReminder.scheduled_at)).limit(limit).all()
    return [_rem_dict(r) for r in rows]


@router.post("/{reminder_id}/reschedule")
def reschedule(
    reminder_id: str,
    payload: RescheduleReminderPayload,
    user: models.User = Depends(require_roles(*ALL_ROLES)),
    db: Session = Depends(get_db),
):
    """Reschedule an existing reminder."""
    reminder = db.get(models.SmartReminder, reminder_id)
    if not reminder:
        raise AppError(404, "NOT_FOUND", "Reminder not found")
    if reminder.recipient_id != user.id and user.role not in ("center_head", "platform_admin"):
        raise AppError(403, "FORBIDDEN", "Cannot reschedule reminders for other users")

    updated = reschedule_reminder(db, reminder_id, payload.scheduled_at)
    db.commit()
    return _rem_dict(updated)


@router.post("/{reminder_id}/cancel")
def cancel_reminder(
    reminder_id: str,
    user: models.User = Depends(require_roles(*ALL_ROLES)),
    db: Session = Depends(get_db),
):
    """Cancel a scheduled reminder."""
    reminder = db.get(models.SmartReminder, reminder_id)
    if not reminder:
        raise AppError(404, "NOT_FOUND", "Reminder not found")
    if reminder.recipient_id != user.id and user.role not in ("center_head", "platform_admin"):
        raise AppError(403, "FORBIDDEN", "Cannot cancel reminders for other users")

    reminder.status = "cancelled"
    reminder.failure_reason = f"Cancelled by user {user.id}"
    db.commit()
    return _rem_dict(reminder)


# ---------------------------------------------------------------------------
# Background Trigger / Dispatch Sweep
# ---------------------------------------------------------------------------

@router.post("/sweep")
def trigger_sweep(
    user: models.User = Depends(require_roles("center_head", "platform_admin")),
    db: Session = Depends(get_db),
):
    """Trigger background sweep of due reminders and clinical escalations."""
    try:
        cid = center_id_for(user)
    except Exception:
        cid = getattr(user, "center_id", user.id)

    delivered = sweep_and_dispatch_reminders(db)
    escalations = evaluate_clinical_escalations(db, center_id=cid)
    db.commit()
    return {
        "delivered_reminders_count": len(delivered),
        "escalations_created_count": len(escalations),
    }


# ---------------------------------------------------------------------------
# Clinical Workflow Escalations
# ---------------------------------------------------------------------------

@router.get("/escalations")
def list_escalations(
    status: str | None = Query(None),
    limit: int = Query(50, ge=1, le=200),
    user: models.User = Depends(require_roles(*STAFF_ROLES)),
    db: Session = Depends(get_db),
):
    """List clinical workflow escalation events for the centre or supervisor."""
    try:
        cid = center_id_for(user)
    except Exception:
        cid = getattr(user, "center_id", user.id)

    query = db.query(models.EscalationEvent).filter(models.EscalationEvent.center_id == cid)
    if user.role in ("therapist", "dietician", "clinical_psychologist"):
        # Clinicians see escalations targeted to them or originating from them
        query = query.filter(
            (models.EscalationEvent.escalated_to_user_id == user.id) |
            (models.EscalationEvent.from_user_id == user.id)
        )
    if status:
        query = query.filter(models.EscalationEvent.status == status)

    events = query.order_by(desc(models.EscalationEvent.created_at)).limit(limit).all()
    return [_rem_dict(e) for e in events]


@router.post("/escalations/{escalation_id}/acknowledge")
def acknowledge(
    escalation_id: str,
    payload: AcknowledgeEscalationPayload,
    user: models.User = Depends(require_roles(*STAFF_ROLES)),
    db: Session = Depends(get_db),
):
    """Acknowledge an active clinical escalation."""
    event = db.get(models.EscalationEvent, escalation_id)
    if not event:
        raise AppError(404, "NOT_FOUND", "Escalation event not found")
    try:
        cid = center_id_for(user)
    except Exception:
        cid = getattr(user, "center_id", user.id)
    if event.center_id != cid and user.role != "platform_admin":
        raise AppError(403, "FORBIDDEN", "Escalation event belongs to another center")

    ack = acknowledge_escalation(db, user, escalation_id, payload.notes)
    db.commit()
    return _rem_dict(ack)


@router.post("/escalations/{escalation_id}/resolve")
def resolve(
    escalation_id: str,
    payload: ResolveEscalationPayload,
    user: models.User = Depends(require_roles(*STAFF_ROLES)),
    db: Session = Depends(get_db),
):
    """Resolve an escalation event with clinical resolution notes."""
    event = db.get(models.EscalationEvent, escalation_id)
    if not event:
        raise AppError(404, "NOT_FOUND", "Escalation event not found")
    try:
        cid = center_id_for(user)
    except Exception:
        cid = getattr(user, "center_id", user.id)
    if event.center_id != cid and user.role != "platform_admin":
        raise AppError(403, "FORBIDDEN", "Escalation event belongs to another center")

    res = resolve_escalation(db, user, escalation_id, payload.resolution_notes)
    db.commit()
    return _rem_dict(res)


# ---------------------------------------------------------------------------
# Escalation Policies
# ---------------------------------------------------------------------------

@router.get("/escalations/policies")
def get_policies(
    user: models.User = Depends(require_roles(*STAFF_ROLES)),
    db: Session = Depends(get_db),
):
    """List configured clinical escalation policies for the centre."""
    try:
        cid = center_id_for(user)
    except Exception:
        cid = getattr(user, "center_id", user.id)

    policies = ensure_default_escalation_policies(db, cid)
    db.commit()
    return [_rem_dict(p) for p in policies]


@router.put("/escalations/policies")
def update_policy(
    payload: UpdatePolicyPayload,
    user: models.User = Depends(require_roles("center_head", "lead_therapist", "platform_admin")),
    db: Session = Depends(get_db),
):
    """Update threshold hours or configuration for an escalation policy."""
    try:
        cid = center_id_for(user)
    except Exception:
        cid = getattr(user, "center_id", user.id)

    ensure_default_escalation_policies(db, cid)
    pol = db.query(models.EscalationPolicy).filter_by(
        center_id=cid,
        policy_type=payload.policy_type,
    ).first()
    if not pol:
        raise AppError(404, "NOT_FOUND", f"Policy {payload.policy_type} not found")

    pol.threshold_hours = payload.threshold_hours
    if payload.target_role is not None:
        pol.target_role = payload.target_role
    if payload.escalate_to_role is not None:
        pol.escalate_to_role = payload.escalate_to_role
    if payload.business_hours_only is not None:
        pol.business_hours_only = payload.business_hours_only
    if payload.is_active is not None:
        pol.is_active = payload.is_active

    db.commit()
    return _rem_dict(pol)
