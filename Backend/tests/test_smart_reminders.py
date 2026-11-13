"""Comprehensive tests for NaiviSense Smart Reminders, Notification Preferences, and Clinical Workflow Escalation."""
from datetime import datetime, timedelta, timezone
import pytest
from app import models
from app.db import SessionLocal
from app.services.consent import grant_consent, withdraw_consent
from app.services.smart_reminders import (
    schedule_reminder,
    sweep_and_dispatch_reminders,
    evaluate_clinical_escalations,
    ensure_default_escalation_policies,
    is_in_quiet_hours,
)
from test_backend import bootstrap


def test_notification_preferences_defaults_and_updates(client):
    x = bootstrap(client, "RemPref1")
    parent_h = x["P"]

    # 1. Fetch default preferences
    res = client.get("/api/v1/reminders/preferences", headers=parent_h)
    assert res.status_code == 200, res.text
    pref = res.json()
    assert pref["appointment_reminders"] is True
    assert pref["in_app_enabled"] is True
    assert pref["push_enabled"] is True
    assert pref["quiet_hours_enabled"] is False
    assert pref["quiet_hours_start"] == "22:00"
    assert pref["quiet_hours_end"] == "07:00"
    assert pref["timezone"] == "Asia/Kolkata"

    # 2. Update preferences
    update_res = client.put(
        "/api/v1/reminders/preferences",
        headers=parent_h,
        json={
            "appointment_reminders": False,
            "quiet_hours_enabled": True,
            "quiet_hours_start": "23:00",
            "quiet_hours_end": "06:30",
            "timezone": "Asia/Kolkata",
        },
    )
    assert update_res.status_code == 200, update_res.text
    updated = update_res.json()
    assert updated["appointment_reminders"] is False
    assert updated["quiet_hours_enabled"] is True
    assert updated["quiet_hours_start"] == "23:00"
    assert updated["quiet_hours_end"] == "06:30"

    # 3. Test invalid quiet hours validation
    bad_time = client.put(
        "/api/v1/reminders/preferences",
        headers=parent_h,
        json={"quiet_hours_start": "25:99"},
    )
    assert bad_time.status_code in (400, 422)

    # 4. Verify audit event
    with SessionLocal() as db:
        audit = db.query(models.AuditEvent).filter_by(
            action="notification_preferences.updated",
        ).first()
        assert audit is not None


def test_device_push_token_registration_and_unregistration(client):
    x = bootstrap(client, "RemPush1")
    parent_h = x["P"]

    # 1. Register token
    res = client.post(
        "/api/v1/reminders/device-token",
        headers=parent_h,
        json={
            "token": "fcm_token_device_abc_123",
            "platform": "android",
            "device_name": "Pixel 7 Pro",
        },
    )
    assert res.status_code == 200, res.text
    device = res.json()
    assert device["token"] == "fcm_token_device_abc_123"
    assert device["platform"] == "android"
    assert device["is_active"] is True

    # 2. Re-register same token (idempotency)
    res2 = client.post(
        "/api/v1/reminders/device-token",
        headers=parent_h,
        json={
            "token": "fcm_token_device_abc_123",
            "platform": "android",
            "device_name": "Pixel 8 Pro",
        },
    )
    assert res2.status_code == 200
    assert res2.json()["device_name"] == "Pixel 8 Pro"

    # 3. Unregister token
    unreg = client.delete(
        "/api/v1/reminders/device-token/fcm_token_device_abc_123",
        headers=parent_h,
    )
    assert unreg.status_code == 200
    assert unreg.json()["success"] is True

    with SessionLocal() as db:
        tok = db.query(models.DevicePushToken).filter_by(token="fcm_token_device_abc_123").first()
        assert tok is not None
        assert tok.is_active is False


def test_smart_reminder_lifecycle_and_idempotency(client):
    x = bootstrap(client, "RemLife1")
    therapist_h = x["T"]
    therapist_id = x["therapist"]["_id"]
    center_id = x["center"]["id"]

    now = datetime.now(timezone.utc)
    target_time = now + timedelta(hours=2)

    with SessionLocal() as db:
        rem1 = schedule_reminder(
            db,
            center_id=center_id,
            recipient_id=therapist_id,
            entity_type="session",
            entity_id="dummy_session_12345678",
            category="appointment",
            title="Session Reminder",
            body="You have a session in 2 hours.",
            scheduled_at=target_time,
            dedupe_key="session_test_rem_1",
        )
        db.commit()
        rem_id = rem1.id

        # Idempotency check
        rem2 = schedule_reminder(
            db,
            center_id=center_id,
            recipient_id=therapist_id,
            entity_type="session",
            entity_id="dummy_session_12345678",
            category="appointment",
            title="Session Reminder",
            body="You have a session in 2 hours.",
            scheduled_at=target_time,
            dedupe_key="session_test_rem_1",
        )
        assert rem2.id == rem_id

    # List reminders via API
    list_res = client.get("/api/v1/reminders?category=appointment", headers=therapist_h)
    assert list_res.status_code == 200
    items = list_res.json()
    assert any(r.get("id") == rem_id or r.get("_id") == rem_id for r in items)

    # Reschedule reminder
    new_time = (now + timedelta(hours=3)).isoformat()
    resched = client.post(
        f"/api/v1/reminders/{rem_id}/reschedule",
        headers=therapist_h,
        json={"scheduled_at": new_time},
    )
    assert resched.status_code == 200, resched.text

    # Cancel reminder
    cancel = client.post(f"/api/v1/reminders/{rem_id}/cancel", headers=therapist_h)
    assert cancel.status_code == 200
    assert cancel.json()["status"] == "cancelled"


def test_consent_and_preference_suppression(client):
    x = bootstrap(client, "RemConsent1")
    parent_id = x["parent"]["_id"]
    child_id = x["child"]["_id"]
    center_id = x["center"]["id"]

    now = datetime.now(timezone.utc)
    target_time = now + timedelta(hours=1)

    with SessionLocal() as db:
        parent = db.get(models.User, parent_id)
        # 1. Grant communications consent first
        grant_consent(db, parent, child_id, "communications", "v1.0", "app_auth")
        db.commit()

        # Scheduling optional reminder succeeds
        rem_ok = schedule_reminder(
            db,
            center_id=center_id,
            recipient_id=parent_id,
            entity_type="session",
            entity_id="sess_suppress_1",
            child_id=child_id,
            category="appointment",
            title="Appointment Reminder",
            body="Test appointment body",
            scheduled_at=target_time,
            dedupe_key="rem_consent_ok_1",
        )
        db.commit()
        assert rem_ok.status == "scheduled"

        # 2. Withdraw communications consent
        withdraw_consent(db, parent, child_id, "communications", "Parent opted out of non-critical communications")
        db.commit()

        # Scheduling optional reminder should now be suppressed
        rem_suppressed = schedule_reminder(
            db,
            center_id=center_id,
            recipient_id=parent_id,
            entity_type="session",
            entity_id="sess_suppress_2",
            child_id=child_id,
            category="appointment",
            title="Appointment Reminder",
            body="Test appointment body",
            scheduled_at=target_time,
            dedupe_key="rem_consent_suppress_2",
        )
        db.commit()
        assert rem_suppressed.status == "cancelled"
        assert "communications consent" in rem_suppressed.failure_reason.lower()


def test_quiet_hours_and_sweep_delivery(client):
    x = bootstrap(client, "RemSweep1")
    therapist_id = x["therapist"]["_id"]
    center_id = x["center"]["id"]
    head_h = x["H"]

    now = datetime.now(timezone.utc)
    past_due = now - timedelta(minutes=5)

    with SessionLocal() as db:
        rem = schedule_reminder(
            db,
            center_id=center_id,
            recipient_id=therapist_id,
            entity_type="session_doc",
            entity_id="doc_sess_1",
            category="documentation",
            title="Documentation Due",
            body="Please complete session notes.",
            scheduled_at=past_due,
            dedupe_key="rem_sweep_doc_1",
        )
        db.commit()
        assert rem.status == "scheduled"

    # Trigger sweep via API
    sweep_res = client.post("/api/v1/reminders/sweep", headers=head_h)
    assert sweep_res.status_code == 200, sweep_res.text
    result = sweep_res.json()
    assert result["delivered_reminders_count"] >= 1

    with SessionLocal() as db:
        updated_rem = db.query(models.SmartReminder).filter_by(dedupe_key="rem_sweep_doc_1").first()
        assert updated_rem.status == "delivered"
        assert updated_rem.delivery_confirmed_at is not None

        # Verify in-app notification was created
        notif = db.query(models.Notification).filter_by(
            user_id=therapist_id,
            type="documentation",
        ).first()
        assert notif is not None
        assert notif.title == "Documentation Due"


def test_clinical_workflow_escalations(client):
    x = bootstrap(client, "RemEsc1")
    head_h = x["H"]
    therapist_h = x["T"]
    therapist_id = x["therapist"]["_id"]
    center_id = x["center"]["id"]
    child_id = x["child"]["_id"]

    now = datetime.now(timezone.utc)
    breach_time = now - timedelta(hours=50)

    # 1. Create a clinical concern older than 48h SLA
    with SessionLocal() as db:
        ensure_default_escalation_policies(db, center_id)
        concern = models.Concern(
            center_id=center_id,
            child_id=child_id,
            created_by=therapist_id,
            created_by_role="therapist",
            category="behavior",
            description="Child demonstrated significant sensory dysregulation during transition.",
            status="open",
            created_at=breach_time,
        )
        db.add(concern)
        db.commit()
        concern_id = concern.id

    # 2. Evaluate escalations via sweep
    with SessionLocal() as db:
        events = evaluate_clinical_escalations(db, center_id, now=now)
        db.commit()
        assert len(events) >= 1
        esc_event = next(e for e in events if e.entity_type == "concern" and e.entity_id == concern_id)
        assert esc_event.status == "active"
        event_id = esc_event.id

        # Deduplication test: Running evaluation again should NOT create duplicate
        events_dup = evaluate_clinical_escalations(db, center_id, now=now)
        db.commit()
        assert not any(e.entity_type == "concern" and e.entity_id == concern_id for e in events_dup)

    # 3. Staff lists escalations via API
    list_res = client.get("/api/v1/reminders/escalations", headers=head_h)
    assert list_res.status_code == 200, list_res.text
    esc_list = list_res.json()
    assert any(e.get("id") == event_id or e.get("_id") == event_id for e in esc_list)

    # 4. Acknowledge escalation
    ack_res = client.post(
        f"/api/v1/reminders/escalations/{event_id}/acknowledge",
        headers=head_h,
        json={"notes": "Reviewed with supervising therapist. Setting up review call."},
    )
    assert ack_res.status_code == 200, ack_res.text
    assert ack_res.json()["status"] == "acknowledged"

    # 5. Resolve escalation with resolution notes
    res_res = client.post(
        f"/api/v1/reminders/escalations/{event_id}/resolve",
        headers=head_h,
        json={"resolution_notes": "Clinical intervention plan adjusted and parent notified."},
    )
    assert res_res.status_code == 200, res_res.text
    assert res_res.json()["status"] == "resolved"

    # 6. Verify audit logging
    with SessionLocal() as db:
        ack_audit = db.query(models.AuditEvent).filter_by(
            action="escalation.acknowledged",
            target_id=event_id,
        ).first()
        assert ack_audit is not None
        res_audit = db.query(models.AuditEvent).filter_by(
            action="escalation.resolved",
            target_id=event_id,
        ).first()
        assert res_audit is not None


def test_escalation_policies_api(client):
    x = bootstrap(client, "RemPol1")
    head_h = x["H"]
    therapist_h = x["T"]

    # 1. Fetch policies
    res = client.get("/api/v1/reminders/escalations/policies", headers=therapist_h)
    assert res.status_code == 200, res.text
    policies = res.json()
    assert len(policies) >= 4
    policy_types = {p["policy_type"] for p in policies}
    assert "concern_sla" in policy_types
    assert "session_doc_sla" in policy_types

    # 2. Update policy threshold hours
    update_res = client.put(
        "/api/v1/reminders/escalations/policies",
        headers=head_h,
        json={
            "policy_type": "concern_sla",
            "threshold_hours": 36,
            "business_hours_only": True,
        },
    )
    assert update_res.status_code == 200, update_res.text
    assert update_res.json()["threshold_hours"] == 36
