"""NaiviSense Digital Parent Consent & Permission Management Service.

Handles granular consent categories (clinical_service, data_processing, photo_video,
ai_processing, communications, data_sharing), version-controlled policy documents,
guardian authority verification, non-destructive withdrawal workflows, and backend enforcement.
"""
from __future__ import annotations
import hashlib
import json
from datetime import datetime, timezone
from typing import Any
from sqlalchemy.orm import Session
from .. import models
from ..errors import AppError
from ..tenancy import get_child, center_id_for
from ..serializers import iso, model_dict
from .audit import record_audit

DEFAULT_CONSENT_DOCUMENTS = [
    {
        "category": "clinical_service",
        "version": "v1.0",
        "title": "Clinical Therapy & Assessment Participation",
        "summary": "Authorization for child to participate in prescribed pediatric therapy sessions and developmental assessments.",
        "body": "Under this consent, your child will participate in clinical therapy sessions (speech, occupational, behavioral) and standardized pediatric assessments administered by qualified healthcare professionals. Clinicians will record session milestones, therapeutic observations, and objective assessment metrics strictly for direct clinical care.",
        "is_required": True,
    },
    {
        "category": "data_processing",
        "version": "v1.0",
        "title": "Personal & Clinical Data Processing",
        "summary": "Collection, storage, and processing of developmental records, intake documentation, and therapeutic session data.",
        "body": "NaiviSense securely stores and processes your child's demographic, medical intake, therapeutic progress, and goal tracking records in accordance with Indian healthcare data standards and clinical confidentiality protocols. Data is encrypted in transit and at rest.",
        "is_required": True,
    },
    {
        "category": "photo_video",
        "version": "v1.0",
        "title": "Clinical Observation Photos & Video Recordings",
        "summary": "Permission to capture and store clinical therapy session videos, photos, and milestones for therapist evaluation and supervision.",
        "body": "Enables therapists to record short observation video segments or take milestone photographs during in-clinic or teletherapy sessions. These media recordings are used solely for multidisciplinary case reviews, supervisory review by Lead Therapists, and objective motor/speech progress evaluation.",
        "is_required": False,
    },
    {
        "category": "ai_processing",
        "version": "v1.0",
        "title": "AI-Assisted Clinical Documentation & Insights",
        "summary": "Permission to utilize secure AI services to assist clinicians in drafting therapy notes, home plan suggestions, and dietary drafts.",
        "body": "Authorizes clinician-supervised processing of therapeutic context through NaiviSense's integrated clinical intelligence models. The AI drafts clinical notes, home activity ideas, and diet plan recommendations which are always reviewed, modified, and approved by a human clinician prior to publication.",
        "is_required": False,
    },
    {
        "category": "communications",
        "version": "v1.0",
        "title": "Care Communications & Reminders",
        "summary": "Authorization to receive appointment notifications, care plan reminders, and progress notices via SMS, email, and mobile push.",
        "body": "Allows the centre to send scheduled therapy appointment reminders, attendance confirmation requests, homework notifications, and centre announcements directly to your verified phone and email.",
        "is_required": False,
    },
    {
        "category": "data_sharing",
        "version": "v1.0",
        "title": "Multidisciplinary Clinical Referral Sharing",
        "summary": "Permission to share relevant clinical progress summaries with designated external pediatricians, schools, or specialist consultants.",
        "body": "Permits the clinic to securely export authorized clinical assessment summaries or developmental progress reports to approved external professionals (such as your child's primary pediatrician or special education school) upon your explicit referral request.",
        "is_required": False,
    },
]

VALID_CATEGORIES = {d["category"] for d in DEFAULT_CONSENT_DOCUMENTS}
REQUIRED_CATEGORIES = {d["category"] for d in DEFAULT_CONSENT_DOCUMENTS if d["is_required"]}


def get_or_seed_policies(db: Session, center_id: str | None = None) -> list[models.ConsentDocument]:
    """Ensures active consent policy documents exist in the database."""
    docs = db.query(models.ConsentDocument).filter_by(is_active=True).all()
    if not docs:
        for item in DEFAULT_CONSENT_DOCUMENTS:
            doc = models.ConsentDocument(
                version=item["version"],
                category=item["category"],
                title=item["title"],
                summary=item["summary"],
                body=item["body"],
                is_required=item["is_required"],
                effective_date=datetime.now(timezone.utc),
                is_active=True,
            )
            db.add(doc)
        db.commit()
        docs = db.query(models.ConsentDocument).filter_by(is_active=True).all()
    return docs


def verify_guardian_authority(db: Session, user: models.User, child_id: str) -> models.GuardianVerification:
    """Verifies that the authenticated parent is an authorized, non-disputed legal guardian for the child."""
    child = db.get(models.Child, child_id)
    if not child:
        raise AppError(404, "NOT_FOUND", "Child record not found")

    if user.role != "parent" and user.role != "center_head":
        raise AppError(403, "FORBIDDEN", "Only verified parents or centre heads can manage or verify guardianship")

    gv = db.query(models.GuardianVerification).filter_by(child_id=child.id, guardian_id=user.id).first()
    if not gv:
        if child.parent_id == user.id:
            # Primary enrolled guardian is automatically recognized unless flagged
            gv = models.GuardianVerification(
                center_id=child.center_id,
                child_id=child.id,
                guardian_id=user.id,
                relationship="parent",
                verification_status="verified",
                verified_by=child.center_id,
                verified_at=datetime.now(timezone.utc),
            )
            db.add(gv)
            db.commit()
        elif user.role == "parent":
            raise AppError(403, "UNAUTHORIZED_GUARDIAN", "You are not an authorized legal guardian for this child")

    if gv and gv.verification_status == "disputed":
        raise AppError(403, "GUARDIANSHIP_DISPUTED", "Guardianship for this child is currently disputed and flagged for centre administrator review")
    if gv and gv.verification_status == "rejected":
        raise AppError(403, "GUARDIANSHIP_REJECTED", "User has been marked as an unauthorized or revoked guardian for this child")

    return gv


def get_child_consent_overview(db: Session, user: models.User, child_id: str) -> dict[str, Any]:
    """Retrieves full consent status across all categories for a child."""
    child = get_child(db, user, child_id)
    policies = {p.category: p for p in get_or_seed_policies(db, center_id_for(user))}
    consents = {c.category: c for c in db.query(models.ChildConsent).filter_by(child_id=child.id).all()}

    guardian_user = db.get(models.User, child.parent_id)
    guardian_name = guardian_user.name if guardian_user else "Enrolled Guardian"

    gv = db.query(models.GuardianVerification).filter_by(child_id=child.id, guardian_id=child.parent_id).first()
    guardian_status = gv.verification_status if gv else "verified"

    legacy_record = child.consent_record or {}
    legacy_confirmed = bool(legacy_record.get("confirmed"))
    legacy_ai = bool(legacy_record.get("allow_external_ai"))

    permissions = []
    pending_required = 0

    for cat_meta in DEFAULT_CONSENT_DOCUMENTS:
        cat = cat_meta["category"]
        policy = policies.get(cat)
        c_record = consents.get(cat)

        if c_record:
            status = c_record.status
            policy_version = c_record.policy_version
            granted_at = iso(c_record.granted_at)
            withdrawn_at = iso(c_record.withdrawn_at)
            revocation_reason = c_record.revocation_reason
        else:
            # Check legacy baseline backfill
            if legacy_confirmed and cat_meta["is_required"]:
                status = "granted"
                policy_version = "v1.0"
                granted_at = iso(child.created_at)
                withdrawn_at = None
                revocation_reason = None
            elif cat == "ai_processing" and legacy_ai:
                status = "granted"
                policy_version = "v1.0"
                granted_at = iso(child.created_at)
                withdrawn_at = None
                revocation_reason = None
            else:
                status = "pending"
                policy_version = policy.version if policy else "v1.0"
                granted_at = None
                withdrawn_at = None
                revocation_reason = None

        is_req = cat_meta["is_required"]
        if is_req and status != "granted":
            pending_required += 1

        permissions.append({
            "category": cat,
            "title": policy.title if policy else cat_meta["title"],
            "summary": policy.summary if policy else cat_meta["summary"],
            "body": policy.body if policy else cat_meta["body"],
            "is_required": is_req,
            "status": status,
            "policy_version": policy_version,
            "granted_at": granted_at,
            "withdrawn_at": withdrawn_at,
            "revocation_reason": revocation_reason,
            "can_grant": status != "granted",
            "can_decline": not is_req and status != "declined",
            "can_withdraw": status == "granted",
        })

    overall_status = "compliant" if pending_required == 0 else "action_required"

    return {
        "child_id": child.id,
        "child_name": child.name,
        "center_id": child.center_id,
        "guardian_id": child.parent_id,
        "guardian_name": guardian_name,
        "guardian_status": guardian_status,
        "overall_status": overall_status,
        "pending_required_count": pending_required,
        "permissions": permissions,
        "last_updated": iso(datetime.now(timezone.utc)),
    }


def grant_consent(
    db: Session,
    user: models.User,
    child_id: str,
    category: str,
    policy_version: str = "v1.0",
    method: str = "digital_app_auth",
    evidence_meta: dict | None = None,
) -> dict[str, Any]:
    """Records a parent/guardian decision to grant a specific consent category."""
    if category not in VALID_CATEGORIES:
        raise AppError(422, "INVALID_CATEGORY", f"Unknown consent category: {category}")

    child = get_child(db, user, child_id)
    verify_guardian_authority(db, user, child.id)

    cid = center_id_for(user)
    consent = db.query(models.ChildConsent).filter_by(child_id=child.id, category=category).first()
    now = datetime.now(timezone.utc)

    if not consent:
        consent = models.ChildConsent(
            center_id=child.center_id,
            child_id=child.id,
            guardian_id=user.id,
            category=category,
            status="granted",
            purpose=category,
            policy_version=policy_version,
            granted_at=now,
            effective_at=now,
            method=method,
            evidence_meta=evidence_meta or {"granted_by": user.id, "role": user.role},
        )
        db.add(consent)
    else:
        consent.status = "granted"
        consent.policy_version = policy_version
        consent.granted_at = now
        consent.effective_at = now
        consent.withdrawn_at = None
        consent.revocation_reason = None
        consent.method = method
        consent.evidence_meta = {**(consent.evidence_meta or {}), **(evidence_meta or {}), "granted_by": user.id}

    # Synchronize legacy AI consent if applicable
    if category == "ai_processing":
        child.consent_record = {
            **(child.consent_record or {}),
            "allow_external_ai": True,
            "external_ai_providers": ["gemini"],
            "confirmed": True,
            "given_by": user.id,
            "given_at": now.isoformat(),
        }

    # Append immutable ConsentEvent
    event_payload = {
        "category": category,
        "decision": "granted",
        "policy_version": policy_version,
        "child_id": child.id,
        "guardian_id": user.id,
        "granted_at": now.isoformat(),
    }
    db.add(
        models.ConsentEvent(
            center_id=child.center_id,
            child_id=child.id,
            recorded_by=user.id,
            guardian_id=user.id,
            purpose=category,
            decision="granted",
            authority="guardian_app_grant",
            policy_version=policy_version,
            providers=["gemini"] if category == "ai_processing" else [],
            effective_at=now,
            recorded_at=now,
            record_hash=hashlib.sha256(json.dumps(event_payload, sort_keys=True).encode()).hexdigest(),
        )
    )

    # Step 1 Audit Trail Integration
    record_audit(
        db,
        actor=user,
        action=f"consent.{category}.granted",
        resource="child_consents",
        target_id=child.id,
        center_id=child.center_id,
        details={
            "category": category,
            "policy_version": policy_version,
            "method": method,
            "decision": "granted",
        },
    )

    db.commit()
    return model_dict(consent)


def decline_consent(
    db: Session,
    user: models.User,
    child_id: str,
    category: str,
    policy_version: str = "v1.0",
) -> dict[str, Any]:
    """Records a parent/guardian decision to decline an optional consent category."""
    if category not in VALID_CATEGORIES:
        raise AppError(422, "INVALID_CATEGORY", f"Unknown consent category: {category}")
    if category in REQUIRED_CATEGORIES:
        raise AppError(422, "REQUIRED_CONSENT_MANDATORY", f"Required consent category '{category}' cannot be declined while enrolled.")

    child = get_child(db, user, child_id)
    verify_guardian_authority(db, user, child.id)

    consent = db.query(models.ChildConsent).filter_by(child_id=child.id, category=category).first()
    now = datetime.now(timezone.utc)

    if not consent:
        consent = models.ChildConsent(
            center_id=child.center_id,
            child_id=child.id,
            guardian_id=user.id,
            category=category,
            status="declined",
            purpose=category,
            policy_version=policy_version,
            effective_at=now,
            method="digital_app_auth",
            evidence_meta={"declined_by": user.id},
        )
        db.add(consent)
    else:
        consent.status = "declined"
        consent.policy_version = policy_version
        consent.effective_at = now

    if category == "ai_processing":
        child.consent_record = {
            **(child.consent_record or {}),
            "allow_external_ai": False,
            "external_ai_providers": [],
        }

    event_payload = {
        "category": category,
        "decision": "declined",
        "policy_version": policy_version,
        "child_id": child.id,
        "guardian_id": user.id,
        "declined_at": now.isoformat(),
    }
    db.add(
        models.ConsentEvent(
            center_id=child.center_id,
            child_id=child.id,
            recorded_by=user.id,
            guardian_id=user.id,
            purpose=category,
            decision="declined",
            authority="guardian_app_decline",
            policy_version=policy_version,
            providers=[],
            effective_at=now,
            recorded_at=now,
            record_hash=hashlib.sha256(json.dumps(event_payload, sort_keys=True).encode()).hexdigest(),
        )
    )

    record_audit(
        db,
        actor=user,
        action=f"consent.{category}.declined",
        resource="child_consents",
        target_id=child.id,
        center_id=child.center_id,
        details={"category": category, "policy_version": policy_version, "decision": "declined"},
    )

    db.commit()
    return model_dict(consent)


def withdraw_consent(
    db: Session,
    user: models.User,
    child_id: str,
    category: str,
    reason: str,
) -> dict[str, Any]:
    """Safely withdraws a previously granted consent with mandatory clinical/guardian reason."""
    if category not in VALID_CATEGORIES:
        raise AppError(422, "INVALID_CATEGORY", f"Unknown consent category: {category}")
    if not reason or len(reason.strip()) < 5:
        raise AppError(422, "VALIDATION_ERROR", "A withdrawal justification of at least 5 characters is mandatory.")

    child = get_child(db, user, child_id)
    verify_guardian_authority(db, user, child.id)

    consent = db.query(models.ChildConsent).filter_by(child_id=child.id, category=category).first()
    now = datetime.now(timezone.utc)

    if not consent or consent.status != "granted":
        raise AppError(400, "CONSENT_NOT_ACTIVE", f"No active granted consent found for category '{category}' to withdraw.")

    consent.status = "withdrawn"
    consent.withdrawn_at = now
    consent.revocation_reason = reason.strip()

    if category == "ai_processing":
        child.consent_record = {
            **(child.consent_record or {}),
            "allow_external_ai": False,
            "external_ai_providers": [],
            "revoked_due_to": "parent_withdrawal",
            "revocation_reason": reason.strip(),
            "revoked_at": now.isoformat(),
        }

    event_payload = {
        "category": category,
        "decision": "revoked",
        "child_id": child.id,
        "guardian_id": user.id,
        "revocation_reason": reason.strip(),
        "withdrawn_at": now.isoformat(),
    }
    db.add(
        models.ConsentEvent(
            center_id=child.center_id,
            child_id=child.id,
            recorded_by=user.id,
            guardian_id=user.id,
            purpose=category,
            decision="revoked",
            authority="guardian_app_withdrawal",
            policy_version=consent.policy_version,
            providers=[],
            effective_at=now,
            recorded_at=now,
            record_hash=hashlib.sha256(json.dumps(event_payload, sort_keys=True).encode()).hexdigest(),
        )
    )

    record_audit(
        db,
        actor=user,
        action=f"consent.{category}.withdrawn",
        resource="child_consents",
        target_id=child.id,
        center_id=child.center_id,
        details={"category": category, "reason": reason.strip(), "decision": "withdrawn"},
    )

    db.commit()
    return model_dict(consent)


def check_consent(db: Session, child_id: str, category: str, raise_error: bool = False) -> bool:
    """Central consent validation service. Verifies active granted consent for a child operation."""
    child = db.get(models.Child, child_id)
    if not child:
        if raise_error:
            raise AppError(404, "NOT_FOUND", "Child record not found")
        return False

    consent = db.query(models.ChildConsent).filter_by(child_id=child.id, category=category).first()
    if consent:
        granted = (consent.status == "granted")
    else:
        # If no explicit decision recorded yet:
        # ai_processing requires explicit opt-in (checked via child.consent_record)
        # required categories and baseline care defaults to permitted until declined/withdrawn
        legacy = child.consent_record or {}
        if category == "ai_processing":
            granted = bool(legacy.get("allow_external_ai"))
        else:
            granted = True

    if not granted and raise_error:
        code_map = {
            "ai_processing": "AI_CONSENT_REQUIRED",
            "photo_video": "MEDIA_CONSENT_REQUIRED",
            "clinical_service": "CLINICAL_CONSENT_REQUIRED",
            "data_processing": "DATA_PROCESSING_CONSENT_REQUIRED",
            "data_sharing": "DATA_SHARING_CONSENT_REQUIRED",
            "communications": "COMMUNICATIONS_CONSENT_REQUIRED",
        }
        raise AppError(
            403,
            code_map.get(category, "CONSENT_REQUIRED"),
            f"Active parent/guardian consent for '{category}' is required before this operation can proceed.",
        )

    return granted


def dispute_guardianship(
    db: Session,
    user: models.User,
    child_id: str,
    dispute_reason: str,
) -> dict[str, Any]:
    """Flags a child's guardianship record as disputed for administrative supervision."""
    if not dispute_reason or len(dispute_reason.strip()) < 5:
        raise AppError(422, "VALIDATION_ERROR", "A dispute justification of at least 5 characters is required.")

    child = db.get(models.Child, child_id)
    if not child:
        raise AppError(404, "NOT_FOUND", "Child record not found")

    gv = db.query(models.GuardianVerification).filter_by(child_id=child.id, guardian_id=child.parent_id).first()
    if not gv:
        gv = models.GuardianVerification(
            center_id=child.center_id,
            child_id=child.id,
            guardian_id=child.parent_id,
            relationship="parent",
            verification_status="disputed",
            dispute_reason=dispute_reason.strip(),
        )
        db.add(gv)
    else:
        gv.verification_status = "disputed"
        gv.dispute_reason = dispute_reason.strip()

    record_audit(
        db,
        actor=user,
        action="guardian.guardianship_disputed",
        resource="guardian_verifications",
        target_id=child.id,
        center_id=child.center_id,
        details={"dispute_reason": dispute_reason.strip()},
    )
    db.commit()
    return model_dict(gv)


def resolve_guardianship(
    db: Session,
    user: models.User,
    child_id: str,
    guardian_id: str,
    status: str,
    notes: str | None = None,
) -> dict[str, Any]:
    """Centre Head review and resolution of guardianship verification or disputes."""
    if user.role != "center_head":
        raise AppError(403, "FORBIDDEN", "Only centre heads can review and resolve guardianship disputes")
    if status not in ("verified", "rejected", "pending"):
        raise AppError(422, "VALIDATION_ERROR", f"Invalid verification status: {status}")

    child = db.get(models.Child, child_id)
    if not child:
        raise AppError(404, "NOT_FOUND", "Child record not found")

    gv = db.query(models.GuardianVerification).filter_by(child_id=child.id, guardian_id=guardian_id).first()
    if not gv:
        gv = models.GuardianVerification(
            center_id=child.center_id,
            child_id=child.id,
            guardian_id=guardian_id,
            relationship="parent",
            verification_status=status,
            verified_by=user.id,
            verified_at=datetime.now(timezone.utc),
            notes=notes,
        )
        db.add(gv)
    else:
        gv.verification_status = status
        gv.verified_by = user.id
        gv.verified_at = datetime.now(timezone.utc)
        if notes:
            gv.notes = notes

    record_audit(
        db,
        actor=user,
        action=f"guardian.guardianship_{status}",
        resource="guardian_verifications",
        target_id=child.id,
        center_id=child.center_id,
        details={"status": status, "notes": notes},
    )
    db.commit()
    return model_dict(gv)
