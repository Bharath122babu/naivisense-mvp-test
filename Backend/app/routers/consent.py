"""FastAPI Router for Digital Parent Consent & Permission Management System."""
from __future__ import annotations
from typing import Any
from fastapi import APIRouter, Depends, Body, Query
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from .. import models
from ..db import get_db
from ..errors import AppError
from ..security import require_roles
from ..tenancy import get_child, center_id_for
from ..serializers import model_dict, iso
from ..services.consent import (
    get_or_seed_policies,
    get_child_consent_overview,
    grant_consent,
    decline_consent,
    withdraw_consent,
    verify_guardian_authority,
    dispute_guardianship,
    resolve_guardianship,
)

router = APIRouter(prefix="/consent", tags=["consent"])


class GrantConsentPayload(BaseModel):
    category: str = Field(..., min_length=2, max_length=40)
    policy_version: str = Field("v1.0", min_length=1, max_length=32)
    method: str = Field("digital_app_auth", max_length=40)
    evidence: dict[str, Any] = Field(default_factory=dict)


class DeclineConsentPayload(BaseModel):
    category: str = Field(..., min_length=2, max_length=40)
    policy_version: str = Field("v1.0", min_length=1, max_length=32)


class WithdrawConsentPayload(BaseModel):
    category: str = Field(..., min_length=2, max_length=40)
    reason: str = Field(..., min_length=5, max_length=500)


class GuardianshipDisputePayload(BaseModel):
    dispute_reason: str = Field(..., min_length=5, max_length=500)


class GuardianshipResolvePayload(BaseModel):
    guardian_id: str = Field(..., min_length=10, max_length=24)
    status: str = Field(..., pattern="^(verified|rejected|pending)$")
    notes: str | None = Field(None, max_length=500)


@router.get("/policies")
def list_policies(
    user: models.User = Depends(
        require_roles(
            "parent",
            "center_head",
            "lead_therapist",
            "therapist",
            "dietician",
            "clinical_psychologist",
            "platform_admin",
        )
    ),
    db: Session = Depends(get_db),
):
    """Retrieve all active version-controlled consent policies."""
    policies = get_or_seed_policies(db, center_id_for(user))
    return [model_dict(p) for p in policies]


@router.get("/children/{child_id}")
def get_consent_overview(
    child_id: str,
    user: models.User = Depends(
        require_roles(
            "parent",
            "center_head",
            "lead_therapist",
            "therapist",
            "dietician",
            "clinical_psychologist",
        )
    ),
    db: Session = Depends(get_db),
):
    """Retrieve comprehensive consent status across all categories for a specific child."""
    return get_child_consent_overview(db, user, child_id)


@router.post("/children/{child_id}/grant")
def handle_grant_consent(
    child_id: str,
    payload: GrantConsentPayload,
    user: models.User = Depends(require_roles("parent")),
    db: Session = Depends(get_db),
):
    """Parent/Guardian grant of permission for a specific category."""
    return grant_consent(
        db,
        user=user,
        child_id=child_id,
        category=payload.category,
        policy_version=payload.policy_version,
        method=payload.method,
        evidence_meta=payload.evidence,
    )


@router.post("/children/{child_id}/decline")
def handle_decline_consent(
    child_id: str,
    payload: DeclineConsentPayload,
    user: models.User = Depends(require_roles("parent")),
    db: Session = Depends(get_db),
):
    """Parent/Guardian decline of permission for an optional category."""
    return decline_consent(
        db,
        user=user,
        child_id=child_id,
        category=payload.category,
        policy_version=payload.policy_version,
    )


@router.post("/children/{child_id}/withdraw")
def handle_withdraw_consent(
    child_id: str,
    payload: WithdrawConsentPayload,
    user: models.User = Depends(require_roles("parent")),
    db: Session = Depends(get_db),
):
    """Parent/Guardian withdrawal of a previously granted consent."""
    return withdraw_consent(
        db,
        user=user,
        child_id=child_id,
        category=payload.category,
        reason=payload.reason,
    )


@router.get("/children/{child_id}/history")
def get_consent_history(
    child_id: str,
    user: models.User = Depends(require_roles("parent", "center_head", "lead_therapist")),
    db: Session = Depends(get_db),
):
    """Chronological append-only history of consent events for this child."""
    child = get_child(db, user, child_id)
    events = (
        db.query(models.ConsentEvent)
        .filter_by(child_id=child.id)
        .order_by(models.ConsentEvent.recorded_at.desc(), models.ConsentEvent.id.desc())
        .all()
    )
    return [model_dict(e) for e in events]


@router.get("/children/{child_id}/guardianship")
def get_guardianship_status(
    child_id: str,
    user: models.User = Depends(require_roles("parent", "center_head")),
    db: Session = Depends(get_db),
):
    """Inspect legal guardianship verification status."""
    gv = verify_guardian_authority(db, user, child_id)
    return model_dict(gv) if gv else {"status": "unverified"}


@router.post("/children/{child_id}/guardianship/dispute")
def handle_guardianship_dispute(
    child_id: str,
    payload: GuardianshipDisputePayload,
    user: models.User = Depends(require_roles("parent", "center_head")),
    db: Session = Depends(get_db),
):
    """File a formal dispute on child guardianship to trigger supervisory hold."""
    return dispute_guardianship(db, user, child_id, payload.dispute_reason)


@router.post("/children/{child_id}/guardianship/resolve")
def handle_guardianship_resolution(
    child_id: str,
    payload: GuardianshipResolvePayload,
    user: models.User = Depends(require_roles("center_head")),
    db: Session = Depends(get_db),
):
    """Centre Head review and resolution of guardianship verification."""
    return resolve_guardianship(
        db,
        user=user,
        child_id=child_id,
        guardian_id=payload.guardian_id,
        status=payload.status,
        notes=payload.notes,
    )
