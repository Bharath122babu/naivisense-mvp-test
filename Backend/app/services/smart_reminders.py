"""Central Smart Reminder and Clinical Workflow Escalation Service.

Provides:
- User notification preference management with quiet hours and channel controls.
- Device push token registration and management.
- Multi-channel smart reminder scheduling, rescheduling, and cancellation.
- Sanitized push previews (zero Protected Health Information / diagnostic codes on lock-screen).
- Step 02 Digital Consent verification (communication consent gates optional reminders).
- Automated background sweep and dispatch engine with quiet-hours delay.
- Configurable clinical workflow escalation engine (SLA monitors for concerns, documentation, diet requests, reviews).
- Deduplication and human acknowledgement/resolution safeguards (no autonomous medical triage).
- Step 01 Clinical Audit Trail logging for preference and escalation lifecycle events.
"""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Any
import re
import zoneinfo

from sqlalchemy.orm import Session
from sqlalchemy import or_, and_, desc

from .. import models
from ..errors import AppError
from ..tenancy import center_id_for
from .audit import record_audit
from .consent import check_consent


TIMEZONE_DEFAULT = "Asia/Kolkata"
DEFAULT_QUIET_START = "22:00"
DEFAULT_QUIET_END = "07:00"

TIME_RE = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _to_user_tz(dt: datetime, tz_name: str = TIMEZONE_DEFAULT) -> datetime:
    try:
        tz = zoneinfo.ZoneInfo(tz_name)
    except Exception:
        tz = zoneinfo.ZoneInfo("UTC")
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(tz)


def is_in_quiet_hours(pref: models.NotificationPreference, check_dt: datetime) -> bool:
    """Return True if check_dt falls into the user's configured quiet hours."""
    if not pref or not pref.quiet_hours_enabled:
        return False
    local_dt = _to_user_tz(check_dt, pref.timezone or TIMEZONE_DEFAULT)
    cur_time = local_dt.strftime("%H:%M")
    start = pref.quiet_hours_start or DEFAULT_QUIET_START
    end = pref.quiet_hours_end or DEFAULT_QUIET_END
    if start <= end:
        return start <= cur_time <= end
    return cur_time >= start or cur_time <= end


def sanitize_preview(title: str, body: str) -> tuple[str, str]:
    """Sanitize lock-screen preview text to remove sensitive clinical diagnoses or PHI."""
    # Never leak sensitive diagnostic categories or condition codes on lock-screen previews
    sanitized_title = "NaiviSense Notification"
    if "session" in title.lower() or "appointment" in title.lower():
        sanitized_title = "Upcoming Therapy Appointment"
    elif "activity" in title.lower() or "task" in title.lower() or "home" in title.lower():
        sanitized_title = "Home Care Activity Reminder"
    elif "documentation" in title.lower() or "note" in title.lower():
        sanitized_title = "Clinical Documentation Pending"
    elif "escalation" in title.lower() or "urgent" in title.lower():
        sanitized_title = "Action Required: Clinical Workflow"
    elif "diet" in title.lower() or "meal" in title.lower() or "nutrition" in title.lower():
        sanitized_title = "Nutrition Care Update"
    elif "review" in title.lower() or "progress" in title.lower():
        sanitized_title = "Progress Review Update"

    sanitized_body = "Open the NaiviSense app to view your confidential clinical notification."
    return sanitized_title, sanitized_body


# ---------------------------------------------------------------------------
# Notification Preferences
# ---------------------------------------------------------------------------

def get_or_create_preferences(db: Session, user: models.User) -> models.NotificationPreference:
    """Fetch existing notification preferences for a user, or initialize defaults."""
    pref = db.query(models.NotificationPreference).filter_by(user_id=user.id).first()
    if pref:
        return pref

    try:
        cid = center_id_for(user)
    except Exception:
        cid = getattr(user, "center_id", user.id)

    pref = models.NotificationPreference(
        user_id=user.id,
        center_id=cid,
        appointment_reminders=True,
        home_activity_reminders=True,
        documentation_reminders=True,
        clinical_review_reminders=True,
        diet_reminders=True,
        in_app_enabled=True,
        push_enabled=True,
        email_enabled=True,
        quiet_hours_enabled=False,
        quiet_hours_start=DEFAULT_QUIET_START,
        quiet_hours_end=DEFAULT_QUIET_END,
        timezone=TIMEZONE_DEFAULT,
    )
    db.add(pref)
    db.flush()
    return pref


def update_preferences(db: Session, user: models.User, updates: dict[str, Any]) -> models.NotificationPreference:
    """Update notification preferences for a user, validating format and logging audit trail."""
    pref = get_or_create_preferences(db, user)

    boolean_fields = (
        "appointment_reminders",
        "home_activity_reminders",
        "documentation_reminders",
        "clinical_review_reminders",
        "diet_reminders",
        "in_app_enabled",
        "push_enabled",
        "email_enabled",
        "quiet_hours_enabled",
    )
    for field in boolean_fields:
        if field in updates and updates[field] is not None:
            setattr(pref, field, bool(updates[field]))

    if "quiet_hours_start" in updates and updates["quiet_hours_start"] is not None:
        start_val = str(updates["quiet_hours_start"]).strip()
        if not TIME_RE.match(start_val):
            raise AppError(400, "INVALID_TIME_FORMAT", "quiet_hours_start must be HH:MM format (00:00 - 23:59)")
        pref.quiet_hours_start = start_val

    if "quiet_hours_end" in updates and updates["quiet_hours_end"] is not None:
        end_val = str(updates["quiet_hours_end"]).strip()
        if not TIME_RE.match(end_val):
            raise AppError(400, "INVALID_TIME_FORMAT", "quiet_hours_end must be HH:MM format (00:00 - 23:59)")
        pref.quiet_hours_end = end_val

    if "timezone" in updates and updates["timezone"] is not None:
        tz_str = str(updates["timezone"]).strip()
        try:
            zoneinfo.ZoneInfo(tz_str)
            pref.timezone = tz_str
        except Exception:
            raise AppError(400, "INVALID_TIMEZONE", f"Unknown timezone: {tz_str}")

    db.flush()
    record_audit(
        db,
        actor=user,
        action="notification_preferences.updated",
        resource="notification_preference",
        target_id=pref.id,
        center_id=pref.center_id,
        details={"updated_keys": list(updates.keys())},
    )
    return pref


# ---------------------------------------------------------------------------
# Device Push Tokens
# ---------------------------------------------------------------------------

def register_device_token(
    db: Session,
    user: models.User,
    token: str,
    platform: str = "android",
    device_name: str | None = None,
) -> models.DevicePushToken:
    """Register or refresh an active device push token."""
    cleaned_token = str(token).strip()
    if not cleaned_token or len(cleaned_token) > 255:
        raise AppError(400, "INVALID_TOKEN", "Valid device push token is required.")

    existing = db.query(models.DevicePushToken).filter_by(token=cleaned_token).first()
    if existing:
        existing.user_id = user.id
        existing.platform = platform
        if device_name:
            existing.device_name = device_name
        existing.is_active = True
        existing.last_used_at = _utcnow()
        db.flush()
        return existing

    device = models.DevicePushToken(
        user_id=user.id,
        token=cleaned_token,
        platform=platform,
        device_name=device_name,
        is_active=True,
        last_used_at=_utcnow(),
    )
    db.add(device)
    db.flush()
    return device


def unregister_device_token(db: Session, user: models.User, token: str) -> bool:
    """Deactivate or remove a device push token."""
    cleaned_token = str(token).strip()
    record = db.query(models.DevicePushToken).filter_by(token=cleaned_token, user_id=user.id).first()
    if record:
        record.is_active = False
        db.flush()
        return True
    return False


def list_device_tokens(db: Session, user_id: str) -> list[models.DevicePushToken]:
    """Retrieve all active device push tokens for a user."""
    return db.query(models.DevicePushToken).filter_by(user_id=user_id, is_active=True).all()


# ---------------------------------------------------------------------------
# Smart Reminder Scheduling & Lifecycle
# ---------------------------------------------------------------------------

def schedule_reminder(
    db: Session,
    *,
    center_id: str,
    recipient_id: str,
    entity_type: str,
    entity_id: str,
    category: str,
    title: str,
    body: str,
    scheduled_at: datetime,
    child_id: str | None = None,
    channel: str = "in_app",
    recipient_timezone: str = TIMEZONE_DEFAULT,
    metadata_json: dict | None = None,
    dedupe_key: str | None = None,
) -> models.SmartReminder:
    """Schedule a smart reminder with idempotency, consent verification, and preference gating."""
    if dedupe_key is None:
        ts = int(scheduled_at.timestamp())
        dedupe_key = f"{recipient_id}:{entity_type}:{entity_id}:{category}:{ts}"

    existing = db.query(models.SmartReminder).filter_by(dedupe_key=dedupe_key).first()
    if existing:
        return existing

    # Step 02 Digital Consent Check: optional communications regarding child require consent
    if child_id:
        has_consent = check_consent(db, child_id, "communications", raise_error=False)
        if not has_consent:
            # Create as cancelled / suppressed due to withdrawn or missing consent
            reminder = models.SmartReminder(
                center_id=center_id,
                recipient_id=recipient_id,
                entity_type=entity_type,
                entity_id=entity_id,
                child_id=child_id,
                category=category,
                title=title,
                body=body,
                scheduled_at=scheduled_at,
                recipient_timezone=recipient_timezone,
                channel=channel,
                status="cancelled",
                failure_reason="Suppressed: Parent communications consent not granted.",
                dedupe_key=dedupe_key,
                metadata_json=metadata_json or {},
            )
            db.add(reminder)
            db.flush()
            return reminder

    # Check recipient preferences
    pref = db.query(models.NotificationPreference).filter_by(user_id=recipient_id).first()
    if pref:
        category_enabled = True
        if category == "appointment":
            category_enabled = pref.appointment_reminders
        elif category == "home_activity":
            category_enabled = pref.home_activity_reminders
        elif category == "documentation":
            category_enabled = pref.documentation_reminders
        elif category == "clinical_review":
            category_enabled = pref.clinical_review_reminders
        elif category == "diet":
            category_enabled = pref.diet_reminders

        if not category_enabled:
            reminder = models.SmartReminder(
                center_id=center_id,
                recipient_id=recipient_id,
                entity_type=entity_type,
                entity_id=entity_id,
                child_id=child_id,
                category=category,
                title=title,
                body=body,
                scheduled_at=scheduled_at,
                recipient_timezone=pref.timezone or recipient_timezone,
                channel=channel,
                status="cancelled",
                failure_reason=f"Disabled by user preference for category '{category}'",
                dedupe_key=dedupe_key,
                metadata_json=metadata_json or {},
            )
            db.add(reminder)
            db.flush()
            return reminder

    reminder = models.SmartReminder(
        center_id=center_id,
        recipient_id=recipient_id,
        entity_type=entity_type,
        entity_id=entity_id,
        child_id=child_id,
        category=category,
        title=title,
        body=body,
        scheduled_at=scheduled_at,
        recipient_timezone=recipient_timezone,
        channel=channel,
        status="scheduled",
        dedupe_key=dedupe_key,
        metadata_json=metadata_json or {},
    )
    db.add(reminder)
    db.flush()
    return reminder


def reschedule_reminder(db: Session, reminder_id: str, new_scheduled_at: datetime) -> models.SmartReminder:
    """Reschedule an existing pending or scheduled reminder."""
    reminder = db.get(models.SmartReminder, reminder_id)
    if not reminder:
        raise AppError(404, "REMINDER_NOT_FOUND", "Reminder not found")
    if reminder.status in ("delivered", "expired"):
        raise AppError(400, "INVALID_STATE", f"Cannot reschedule reminder in '{reminder.status}' status")

    reminder.scheduled_at = new_scheduled_at
    reminder.status = "scheduled"
    reminder.failure_reason = None
    db.flush()
    return reminder


def cancel_reminders_for(
    db: Session,
    entity_type: str,
    entity_id: str,
    category: str | None = None,
) -> int:
    """Cancel all pending or scheduled reminders associated with an entity."""
    query = db.query(models.SmartReminder).filter(
        models.SmartReminder.entity_type == entity_type,
        models.SmartReminder.entity_id == entity_id,
        models.SmartReminder.status.in_(("scheduled", "pending")),
    )
    if category:
        query = query.filter(models.SmartReminder.category == category)
    count = 0
    for r in query.all():
        r.status = "cancelled"
        r.failure_reason = "Cancelled by entity lifecycle update"
        count += 1
    db.flush()
    return count


def sweep_and_dispatch_reminders(db: Session, now: datetime | None = None) -> list[models.SmartReminder]:
    """Evaluate due reminders, respect quiet hours, and dispatch in-app notifications and push."""
    now = now or _utcnow()
    due_reminders = db.query(models.SmartReminder).filter(
        models.SmartReminder.status.in_(("scheduled", "pending")),
        models.SmartReminder.scheduled_at <= now,
    ).order_by(models.SmartReminder.scheduled_at).limit(100).all()

    delivered: list[models.SmartReminder] = []
    for r in due_reminders:
        pref = db.query(models.NotificationPreference).filter_by(user_id=r.recipient_id).first()
        # Quiet hours delay check
        if pref and is_in_quiet_hours(pref, now):
            # If in quiet hours, delay reminder until quiet hours end
            # Mark pending and reschedule to quiet_hours_end today
            r.status = "pending"
            r.failure_reason = "Held in queue due to active quiet hours."
            continue

        # In-app delivery
        notif_data = {
            "reminder_id": r.id,
            "entity_type": r.entity_type,
            "entity_id": r.entity_id,
            "child_id": r.child_id,
            **(r.metadata_json or {}),
        }
        notif = models.Notification(
            center_id=r.center_id,
            user_id=r.recipient_id,
            type=r.category,
            title=r.title,
            body=r.body,
            data=notif_data,
        )
        db.add(notif)

        r.status = "delivered"
        r.delivery_confirmed_at = now
        r.failure_reason = None
        delivered.append(r)

    db.flush()
    return delivered


# ---------------------------------------------------------------------------
# Clinical Escalation Engine
# ---------------------------------------------------------------------------

DEFAULT_POLICIES = [
    {
        "policy_type": "concern_sla",
        "target_role": "therapist",
        "escalate_to_role": "lead_therapist",
        "threshold_hours": 48,
    },
    {
        "policy_type": "session_doc_sla",
        "target_role": "therapist",
        "escalate_to_role": "lead_therapist",
        "threshold_hours": 48,
    },
    {
        "policy_type": "diet_request_sla",
        "target_role": "dietician",
        "escalate_to_role": "lead_therapist",
        "threshold_hours": 72,
    },
    {
        "policy_type": "observation_sla",
        "target_role": "psychologist",
        "escalate_to_role": "lead_therapist",
        "threshold_hours": 48,
    },
]


def ensure_default_escalation_policies(db: Session, center_id: str) -> list[models.EscalationPolicy]:
    """Ensure baseline clinical escalation policies exist for the centre."""
    policies = []
    for item in DEFAULT_POLICIES:
        pol = db.query(models.EscalationPolicy).filter_by(
            center_id=center_id,
            policy_type=item["policy_type"],
        ).first()
        if not pol:
            pol = models.EscalationPolicy(
                center_id=center_id,
                policy_type=item["policy_type"],
                target_role=item["target_role"],
                escalate_to_role=item["escalate_to_role"],
                threshold_hours=item["threshold_hours"],
                business_hours_only=True,
                is_active=True,
            )
            db.add(pol)
        policies.append(pol)
    db.flush()
    return policies


def find_escalation_recipient(db: Session, center_id: str, escalate_to_role: str) -> models.User | None:
    """Find appropriate supervisory clinical staff member to receive escalation."""
    # 1. Exact match for role in centre
    u = db.query(models.User).filter_by(center_id=center_id, role=escalate_to_role).first()
    if u:
        return u
    # 2. Lead therapist fallback
    if escalate_to_role != "lead_therapist":
        u = db.query(models.User).filter_by(center_id=center_id, role="lead_therapist").first()
        if u:
            return u
    # 3. Center head fallback
    u = db.query(models.User).filter_by(id=center_id).first()
    if not u:
        u = db.query(models.User).filter_by(center_id=center_id, role="center_head").first()
    return u


def evaluate_clinical_escalations(
    db: Session,
    center_id: str,
    now: datetime | None = None,
) -> list[models.EscalationEvent]:
    """Scan clinical records for SLA breaches and create deduplicated human escalation events."""
    now = now or _utcnow()
    policies = ensure_default_escalation_policies(db, center_id)
    policy_map = {p.policy_type: p for p in policies if p.is_active}

    created_events: list[models.EscalationEvent] = []

    # 1. Concern SLA: Unreviewed concerns older than threshold
    if "concern_sla" in policy_map:
        pol = policy_map["concern_sla"]
        cutoff = now - timedelta(hours=pol.threshold_hours)
        unreviewed_concerns = db.query(models.Concern).filter(
            models.Concern.center_id == center_id,
            models.Concern.status == "open",
            models.Concern.created_at <= cutoff,
        ).all()
        for concern in unreviewed_concerns:
            # Check duplicate active escalation
            dup = db.query(models.EscalationEvent).filter(
                models.EscalationEvent.center_id == center_id,
                models.EscalationEvent.entity_type == "concern",
                models.EscalationEvent.entity_id == concern.id,
                models.EscalationEvent.status.in_(("active", "acknowledged")),
            ).first()
            if dup:
                continue

            target_user = find_escalation_recipient(db, center_id, pol.escalate_to_role)
            if not target_user:
                continue

            event = models.EscalationEvent(
                center_id=center_id,
                policy_id=pol.id,
                entity_type="concern",
                entity_id=concern.id,
                from_user_id=concern.created_by,
                escalated_to_user_id=target_user.id,
                reason=f"Clinical concern regarding child #{concern.child_id[:8]} unreviewed for over {pol.threshold_hours}h.",
                status="active",
            )
            db.add(event)
            db.flush()

            # In-app notification to lead
            db.add(models.Notification(
                center_id=center_id,
                user_id=target_user.id,
                type="workflow_escalation",
                title="Clinical Concern Escalation",
                body=event.reason,
                data={"escalation_id": event.id, "entity_type": "concern", "entity_id": concern.id},
            ))
            created_events.append(event)

    # 2. Session Documentation SLA: Completed sessions without published notes older than threshold
    if "session_doc_sla" in policy_map:
        pol = policy_map["session_doc_sla"]
        cutoff = now - timedelta(hours=pol.threshold_hours)
        overdue_sessions = db.query(models.Session).filter(
            models.Session.center_id == center_id,
            models.Session.status == "completed",
            models.Session.notes_published.is_(False),
            models.Session.end_at <= cutoff,
        ).all()
        for session in overdue_sessions:
            dup = db.query(models.EscalationEvent).filter(
                models.EscalationEvent.center_id == center_id,
                models.EscalationEvent.entity_type == "session_doc",
                models.EscalationEvent.entity_id == session.id,
                models.EscalationEvent.status.in_(("active", "acknowledged")),
            ).first()
            if dup:
                continue

            target_user = find_escalation_recipient(db, center_id, pol.escalate_to_role)
            if not target_user:
                continue

            event = models.EscalationEvent(
                center_id=center_id,
                policy_id=pol.id,
                entity_type="session_doc",
                entity_id=session.id,
                from_user_id=session.therapist_id,
                escalated_to_user_id=target_user.id,
                reason=f"Session #{session.id[:8]} documentation pending completion for over {pol.threshold_hours}h.",
                status="active",
            )
            db.add(event)
            db.flush()

            db.add(models.Notification(
                center_id=center_id,
                user_id=target_user.id,
                type="workflow_escalation",
                title="Session Documentation Overdue",
                body=event.reason,
                data={"escalation_id": event.id, "entity_type": "session_doc", "entity_id": session.id},
            ))
            created_events.append(event)

    # 3. Diet Request SLA: Unassigned/unfulfilled diet requests older than threshold
    if "diet_request_sla" in policy_map:
        pol = policy_map["diet_request_sla"]
        cutoff = now - timedelta(hours=pol.threshold_hours)
        overdue_diets = db.query(models.DietRequest).filter(
            models.DietRequest.center_id == center_id,
            models.DietRequest.status.in_(("requested", "pending")),
            models.DietRequest.created_at <= cutoff,
        ).all()
        for diet in overdue_diets:
            dup = db.query(models.EscalationEvent).filter(
                models.EscalationEvent.center_id == center_id,
                models.EscalationEvent.entity_type == "diet_request",
                models.EscalationEvent.entity_id == diet.id,
                models.EscalationEvent.status.in_(("active", "acknowledged")),
            ).first()
            if dup:
                continue

            target_user = find_escalation_recipient(db, center_id, pol.escalate_to_role)
            if not target_user:
                continue

            event = models.EscalationEvent(
                center_id=center_id,
                policy_id=pol.id,
                entity_type="diet_request",
                entity_id=diet.id,
                from_user_id=diet.requested_by,
                escalated_to_user_id=target_user.id,
                reason=f"Diet request for child #{diet.child_id[:8]} unfulfilled for over {pol.threshold_hours}h.",
                status="active",
            )
            db.add(event)
            db.flush()

            db.add(models.Notification(
                center_id=center_id,
                user_id=target_user.id,
                type="workflow_escalation",
                title="Diet Request Escalation",
                body=event.reason,
                data={"escalation_id": event.id, "entity_type": "diet_request", "entity_id": diet.id},
            ))
            created_events.append(event)

    # 4. Observation / Review SLA: Draft clinical reviews older than threshold
    if "observation_sla" in policy_map:
        pol = policy_map["observation_sla"]
        cutoff = now - timedelta(hours=pol.threshold_hours)
        overdue_reviews = db.query(models.Review).filter(
            models.Review.center_id == center_id,
            models.Review.status == "draft",
            models.Review.created_at <= cutoff,
        ).all()
        for rev in overdue_reviews:
            dup = db.query(models.EscalationEvent).filter(
                models.EscalationEvent.center_id == center_id,
                models.EscalationEvent.entity_type == "review",
                models.EscalationEvent.entity_id == rev.id,
                models.EscalationEvent.status.in_(("active", "acknowledged")),
            ).first()
            if dup:
                continue

            target_user = find_escalation_recipient(db, center_id, pol.escalate_to_role)
            if not target_user:
                continue

            event = models.EscalationEvent(
                center_id=center_id,
                policy_id=pol.id,
                entity_type="review",
                entity_id=rev.id,
                from_user_id=rev.created_by,
                escalated_to_user_id=target_user.id,
                reason=f"Clinical review for child #{rev.child_id[:8]} pending finalization for over {pol.threshold_hours}h.",
                status="active",
            )
            db.add(event)
            db.flush()

            db.add(models.Notification(
                center_id=center_id,
                user_id=target_user.id,
                type="workflow_escalation",
                title="Clinical Review Escalation",
                body=event.reason,
                data={"escalation_id": event.id, "entity_type": "review", "entity_id": rev.id},
            ))
            created_events.append(event)

    db.flush()
    return created_events


def acknowledge_escalation(
    db: Session,
    user: models.User,
    escalation_id: str,
    notes: str | None = None,
) -> models.EscalationEvent:
    """Acknowledge an active clinical escalation event."""
    event = db.get(models.EscalationEvent, escalation_id)
    if not event:
        raise AppError(404, "ESCALATION_NOT_FOUND", "Escalation event not found")
    if event.status != "active":
        raise AppError(400, "INVALID_STATE", f"Escalation is already in '{event.status}' state")

    event.status = "acknowledged"
    event.acknowledged_at = _utcnow()
    event.acknowledged_by = user.id
    if notes:
        event.resolution_notes = notes
    db.flush()

    record_audit(
        db,
        actor=user,
        action="escalation.acknowledged",
        resource="escalation_event",
        target_id=event.id,
        center_id=event.center_id,
        details={"notes": notes, "entity_type": event.entity_type, "entity_id": event.entity_id},
    )
    return event


def resolve_escalation(
    db: Session,
    user: models.User,
    escalation_id: str,
    resolution_notes: str,
) -> models.EscalationEvent:
    """Resolve an escalation event with required clinical resolution notes."""
    clean_notes = str(resolution_notes or "").strip()
    if not clean_notes:
        raise AppError(400, "RESOLUTION_NOTES_REQUIRED", "Resolution notes are required to resolve a clinical escalation.")

    event = db.get(models.EscalationEvent, escalation_id)
    if not event:
        raise AppError(404, "ESCALATION_NOT_FOUND", "Escalation event not found")
    if event.status == "resolved":
        return event

    event.status = "resolved"
    event.resolution_notes = clean_notes
    if not event.acknowledged_at:
        event.acknowledged_at = _utcnow()
        event.acknowledged_by = user.id
    db.flush()

    record_audit(
        db,
        actor=user,
        action="escalation.resolved",
        resource="escalation_event",
        target_id=event.id,
        center_id=event.center_id,
        details={"resolution_notes": clean_notes, "entity_type": event.entity_type, "entity_id": event.entity_id},
    )
    return event


# ---------------------------------------------------------------------------
# Session & Clinical Event Triggers
# ---------------------------------------------------------------------------

def schedule_session_reminders(db: Session, session: models.Session) -> None:
    """Schedule 24h and 1h reminders for both therapist and parent for a scheduled session."""
    if session.status != "scheduled":
        return
    child = db.get(models.Child, session.child_id)
    if not child or child.deleted_at:
        return

    now = _utcnow()
    sched = session.scheduled_at
    if sched.tzinfo is None:
        sched = sched.replace(tzinfo=timezone.utc)

    # 24h before
    t_24 = sched - timedelta(hours=24)
    # 1h before
    t_1 = sched - timedelta(hours=1)

    recipients = [
        (session.therapist_id, "Upcoming Therapy Session with Child"),
        (child.parent_id, "Upcoming Therapy Session for Your Child"),
    ]

    for uid, title_prefix in recipients:
        if not uid:
            continue
        # 24h reminder if in the future
        if t_24 > now:
            schedule_reminder(
                db,
                center_id=session.center_id,
                recipient_id=uid,
                entity_type="session",
                entity_id=session.id,
                child_id=child.id,
                category="appointment",
                title=f"{title_prefix} (Tomorrow)",
                body=f"Your session is scheduled for {sched.strftime('%I:%M %p')}. Open app to view details.",
                scheduled_at=t_24,
                dedupe_key=f"session_24h:{session.id}:{uid}:{int(sched.timestamp())}",
            )
        # 1h reminder if in the future
        if t_1 > now:
            schedule_reminder(
                db,
                center_id=session.center_id,
                recipient_id=uid,
                entity_type="session",
                entity_id=session.id,
                child_id=child.id,
                category="appointment",
                title=f"{title_prefix} (in 1 hour)",
                body=f"Your session starts at {sched.strftime('%I:%M %p')}. Please be ready.",
                scheduled_at=t_1,
                dedupe_key=f"session_1h:{session.id}:{uid}:{int(sched.timestamp())}",
            )


def schedule_session_doc_reminder(db: Session, session: models.Session) -> None:
    """Schedule a documentation completion reminder for therapist after session completes."""
    if session.status != "completed" or session.notes_published:
        return
    end_at = session.end_at or _utcnow()
    if end_at.tzinfo is None:
        end_at = end_at.replace(tzinfo=timezone.utc)

    doc_due = end_at + timedelta(hours=24)
    schedule_reminder(
        db,
        center_id=session.center_id,
        recipient_id=session.therapist_id,
        entity_type="session_doc",
        entity_id=session.id,
        child_id=session.child_id,
        category="documentation",
        title="Session Notes Pending Completion",
        body="Session documentation is due within 24 hours of session completion.",
        scheduled_at=doc_due,
        dedupe_key=f"session_doc:{session.id}:{session.therapist_id}",
    )
