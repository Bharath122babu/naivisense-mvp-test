"""Regression tests for Prompt 2: Backend Reliability, Security Hardening & Data-Integrity."""
from __future__ import annotations
import asyncio
from datetime import datetime, timedelta, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import pytest
from app import models
from app.config import get_settings, Settings, _bool
from app.db import SessionLocal
from app.services.gemini import GeminiClient
from app.services.media_links import signed_url, valid_link
from app.services import jobs
from test_backend import bootstrap, auth, _counter
from test_account_access import admin, pending_centre


@pytest.fixture
def family(client):
    return bootstrap(client, "Prompt2 Hardening")


def test_task_a_config_lifecycle_and_gemini_defaults(monkeypatch):
    # 1. Defaults verification
    s = get_settings()
    assert s.gemini_model == "gemini-2.5-flash"
    assert s.gemini_embedding_model == "text-embedding-004"

    # 2. Dynamic environment evaluation after cache clear
    monkeypatch.setenv("GEMINI_MODEL", "gemini-custom-model")
    monkeypatch.setenv("GEMINI_EMBEDDING_MODEL", "custom-embedding-model")
    get_settings.cache_clear()
    refreshed = get_settings()
    assert refreshed.gemini_model == "gemini-custom-model"
    assert refreshed.gemini_embedding_model == "custom-embedding-model"

    client = GeminiClient()
    assert client.model == "gemini-custom-model"

    # Reset cache
    monkeypatch.delenv("GEMINI_MODEL", raising=False)
    monkeypatch.delenv("GEMINI_EMBEDDING_MODEL", raising=False)
    get_settings.cache_clear()
    assert get_settings().gemini_model == "gemini-2.5-flash"

    # 3. Boolean parsing test
    for val in ("1", "true", "True", "YES", "on"):
        monkeypatch.setenv("TEST_FLAG", val)
        assert _bool("TEST_FLAG") is True
    for val in ("0", "false", "False", "no", "off", "anything_else"):
        monkeypatch.setenv("TEST_FLAG", val)
        assert _bool("TEST_FLAG") is False


def test_task_b_evidence_media_access(client, family):
    # Setup home plan and task log with evidence
    child_id = family["child"]["_id"]
    from app.services.storage import save_upload_sync, SAFE_DOC
    dummy_pdf = io.BytesIO(b"%PDF-1.4\nsynthetic evidence content")
    dummy_pdf.content_type = "application/pdf"
    from fastapi import UploadFile
    up = UploadFile(file=dummy_pdf, filename="evidence.pdf", headers={"content-type": "application/pdf"})
    path, url = save_upload_sync(up, category="evidence", allowed=SAFE_DOC)

    with SessionLocal() as db:
        c = db.get(models.Child, child_id)
        plan = models.HomePlan(
            center_id=c.center_id,
            child_id=c.id,
            therapist_id=family["therapist"]["_id"],
            title="Home Plan for Evidence",
            start_date=datetime.now(timezone.utc),
            end_date=datetime.now(timezone.utc) + timedelta(days=30),
            is_active=True,
        )
        db.add(plan)
        db.flush()
        log = models.HomeTaskLog(
            center_id=c.center_id,
            child_id=c.id,
            home_plan_id=plan.id,
            task_id="t1",
            logged_by=family["parent"]["_id"],
            status="completed",
            evidence_url=url,
            logged_at=datetime.now(timezone.utc),
        )
        db.add(log)
        db.commit()

    # 1. Signed URL test
    s_url = signed_url(url)
    assert s_url is not None
    assert "expires=" in s_url and "signature=" in s_url
    assert valid_link(url, int(s_url.split("expires=")[1].split("&")[0]), s_url.split("signature=")[1]) is True
    res = client.get(s_url)
    assert res.status_code == 200, res.text

    # 2. Expired / tampered signature rejected
    tampered = s_url[:-4] + "dead"
    assert client.get(tampered).status_code == 401 # No auth and invalid signature

    # 3. Authenticated parent access to own child's evidence
    assert client.get(url, headers=family["P"]).status_code == 200

    # 4. Authenticated therapist access to assigned child's evidence
    assert client.get(url, headers=family["T"]).status_code == 200

    # 5. Create a second family in a separate centre
    family2 = bootstrap(client, "Second centre")
    # Unassigned therapist from other centre cannot view evidence
    assert client.get(url, headers=family2["T"]).status_code == 404

    # 6. Path traversal rejected
    assert client.get("/api/v1/media/evidence/..%2f..%2fconfig.py", headers=family["P"]).status_code == 404


def test_task_b_registration_doc_access(client, admin):
    data, head = pending_centre(client)
    uploaded = client.post(
        "/api/v1/centre/registration-doc",
        headers=head,
        files={"document": ("reg.pdf", b"%PDF-1.4\nsynthetic doc", "application/pdf")},
    )
    assert uploaded.status_code == 200, uploaded.text
    doc_url = uploaded.json()["registration_doc_url"]

    # Platform admin can access center registration doc
    assert client.get(doc_url, headers=admin).status_code == 200

    # Platform admin cannot access photos or other categories
    assert client.get("/api/v1/media/photos/000000000000000000000000.jpg", headers=admin).status_code == 403


def test_task_c_cors_and_middleware_order(client):
    origin = "http://localhost:3000"

    # 1. Normal response has CORS headers for allowed origin
    r1 = client.get("/health", headers={"Origin": origin})
    assert r1.status_code == 200
    assert r1.headers.get("access-control-allow-origin") == origin

    # 2. CSRF rejection has CORS headers
    r2 = client.post(
        "/api/v1/auth/login",
        headers={"Origin": origin, "x-naivisense-client": "web", "sec-fetch-site": "cross-site"},
        json={"phone": "9999999999", "password": "pass"},
    )
    assert r2.status_code == 403
    assert r2.headers.get("access-control-allow-origin") == origin

    # 3. Preflight OPTIONS
    r3 = client.options(
        "/api/v1/auth/login",
        headers={"Origin": origin, "Access-Control-Request-Method": "POST"},
    )
    assert r3.status_code == 200
    assert r3.headers.get("access-control-allow-origin") == origin

    # 4. Disallowed origin does NOT receive CORS header
    r4 = client.get("/health", headers={"Origin": "http://evil-attacker.com"})
    assert r4.status_code == 200
    assert "access-control-allow-origin" not in r4.headers


def test_task_d_upload_idempotency(client, family):
    concern = client.post(
        "/api/v1/concerns",
        headers=family["P"],
        json={"child_id": family["child"]["_id"], "category": "behavior", "description": "Prompt 2 Idemp"},
    ).json()

    h = family["P"] | {"Idempotency-Key": "prompt2-video-idemp-1"}
    data = {"title": "Evidence Video", "child_id": family["child"]["_id"], "linked_concern_id": concern["_id"]}
    files = {"video": ("test.mp4", b"\x00\x00\x00\x18ftypisom" + b"\x00" * 40, "video/mp4")}

    first = client.post("/api/v1/videos", headers=h, data=data, files=files)
    assert first.status_code == 200, first.text

    # Replay returns cached response with Idempotency-Replayed header
    second = client.post("/api/v1/videos", headers=h, data=data, files=files)
    assert second.status_code == 200
    assert second.headers.get("Idempotency-Replayed") == "true"
    assert second.json()["_id"] == first.json()["_id"]

    # Reusing same key with different payload returns 409 IDEMPOTENCY_CONFLICT
    conflict = client.post("/api/v1/videos", headers=h, data=data | {"title": "Different Title"}, files=files)
    assert conflict.status_code == 409
    assert conflict.json()["error"]["code"] == "IDEMPOTENCY_CONFLICT"


def test_task_e_clinical_chat_scoping(client, family, monkeypatch):
    # Mock GeminiClient.generate_text
    def mock_generate(self, system, prompt, **kwargs):
        return "Clinical recommendation for this child."
    monkeypatch.setattr(GeminiClient, "generate_text", mock_generate)

    child_name = family["child"]["name"]

    # 1. Therapist asking about assigned child
    r1 = client.post(
        "/api/v1/ai/chat",
        headers=family["T"],
        json={"message": f"How is {child_name} progressing with speech therapy?", "history": []},
    )
    assert r1.status_code == 200, r1.text
    assert r1.json()["child_id"] == family["child"]["_id"]

    # 2. Add a second therapist and a child assigned to that second therapist (unassigned to T1)
    n = next(_counter)
    t2_res = client.post(
        "/api/v1/users/therapists",
        headers=family["H"],
        json={"name": f"Therapist Two {n}", "phone": f"+91987155{n:04d}", "password": "strongpass123", "qualification": "MOT", "available_slots": []},
    )
    assert t2_res.status_code == 201, t2_res.text
    t2_id = t2_res.json()["_id"]

    secret_child = client.post(
        "/api/v1/children",
        headers=family["H"],
        json={
            "name": f"SecretChild {n}",
            "dob": "2020-01-01T00:00:00Z",
            "gender": "boy",
            "diagnosis": ["asd"],
            "severity": "mild",
            "therapy_targets": ["speech"],
            "parent_id": family["parent"]["_id"],
            "therapists": [{"therapist_id": t2_id, "therapy_type": "speech", "schedule": [{"enrollment_mode": "offline", "days": [1], "from_time": "10:00", "to_time": "11:00"}]}],
        },
    ).json()

    # Therapist T1 (unassigned to secret_child) querying about unassigned child returns 404 NOT FOUND (zero leakage)
    r2 = client.post(
        "/api/v1/ai/chat",
        headers=family["T"],
        json={"child_name": secret_child["name"], "message": f"How is {secret_child['name']} doing today?", "history": []},
    )
    assert r2.status_code == 404

    # 3. Multiple children mentioned in same message
    # Add a second child assigned to this therapist
    n = next(_counter)
    child2 = client.post(
        "/api/v1/children",
        headers=family["H"],
        json={
            "name": f"SecondChild {n}",
            "dob": "2020-01-01T00:00:00Z",
            "gender": "girl",
            "diagnosis": ["adhd"],
            "severity": "mild",
            "therapy_targets": ["focus"],
            "parent_id": family["parent"]["_id"],
            "therapists": [{"therapist_id": family["therapist"]["_id"], "therapy_type": "speech", "schedule": [{"enrollment_mode": "offline", "days": [1], "from_time": "10:00", "to_time": "11:00"}]}],
        },
    ).json()

    r3 = client.post(
        "/api/v1/ai/chat",
        headers=family["T"],
        json={"message": f"Compare {child_name} and {child2['name']}", "history": []},
    )
    assert r3.status_code == 422
    assert r3.json()["error"]["code"] == "MULTIPLE_CHILDREN"


def test_task_f_demo_seeding_active_centre(client):
    n = next(_counter)
    phone = f"+91987500{n:04d}"
    res = client.post(
        "/api/v1/users/center-heads",
        json={
            "name": f"Demo Head {n}",
            "phone": phone,
            "password": "strongpassword123",
            "center_name": f"Demo Seeded Center {n}",
        },
    )
    assert res.status_code == 201, res.text
    head_token = auth(
        client.post("/api/v1/auth/login", json={"phone": phone, "password": "strongpassword123"}).json()["accessToken"]
    )

    # Active center allows listing children immediately without 403 CENTRE_NOT_ACTIVE
    children_res = client.get("/api/v1/children", headers=head_token)
    assert children_res.status_code == 200


def test_task_g_google_calendar_consistency(client, family, monkeypatch):
    from app.security import encrypt_secret
    with SessionLocal() as db:
        p = db.get(models.CenterProfile, family["center"]["id"])
        p.google_refresh_token_encrypted = encrypt_secret("synthetic-google-refresh-token")
        db.commit()

    # 1. Schedule a session
    now = datetime.now(timezone.utc) + timedelta(days=1)
    s_res = client.post(
        "/api/v1/sessions",
        headers=family["T"],
        json={
            "child_id": family["child"]["_id"],
            "type": "speech",
            "mode": "online",
            "scheduled_at": now.isoformat(),
            "duration_min": 45,
        },
    )
    assert s_res.status_code == 201, s_res.text
    session_id = s_res.json()["_id"]

    # 2. Mock google event creation
    import app.routers.google as google_router
    def mock_create_event(*args, **kwargs):
        return {"id": "g-meet-event-456", "hangoutLink": "https://meet.google.com/abc-defg-hij"}
    monkeypatch.setattr(google_router, "create_event", mock_create_event)

    meet_res = client.post(
        "/api/v1/google/meet",
        headers=family["T"],
        json={"session_id": session_id},
    )
    assert meet_res.status_code == 200
    assert meet_res.json()["meeting_link"] == "https://meet.google.com/abc-defg-hij"

    # Verify session fields in database
    with SessionLocal() as db:
        session = db.get(models.Session, session_id)
        assert session.calendar_sync_status == "synced"
        assert session.calendar_event_id == "g-meet-event-456"
        assert session.meeting_link == "https://meet.google.com/abc-defg-hij"
        assert session.calendar_synced_at is not None

    # 3. Mock delete event and delete
    def mock_delete_event(*args, **kwargs):
        pass
    monkeypatch.setattr(google_router, "delete_event", mock_delete_event)

    del_res = client.delete("/api/v1/google/calendar/g-meet-event-456", headers=family["T"])
    assert del_res.status_code == 204

    # Verify session cleared in database
    with SessionLocal() as db:
        session = db.get(models.Session, session_id)
        assert session.calendar_event_id is None
        assert session.meeting_link is None
        assert session.calendar_sync_status == "disabled"


def test_task_h_cleanup_jobs_and_payment_access(client, family):
    now = datetime.now(timezone.utc)

    # 1. Cleanup expired operations & rate buckets
    with SessionLocal() as db:
        expired_op = models.Operation(
            id="expired_op_1",
            actor_id=family["parent"]["_id"],
            fingerprint="fp1",
            owner="own1",
            status="done",
            lease_until=now - timedelta(days=2),
            expires_at=now - timedelta(days=2),
        )
        active_op = models.Operation(
            id="active_op_2",
            actor_id=family["parent"]["_id"],
            fingerprint="fp2",
            owner="own2",
            status="processing",
            lease_until=now + timedelta(minutes=5),
            expires_at=now + timedelta(days=1),
        )
        expired_bucket = models.RateBucket(
            key="test_expired_key",
            window=int(now.timestamp()) // 60 - 5000,
            count=10,
        )
        db.add_all([expired_op, active_op, expired_bucket])
        db.commit()

    jobs.cleanup(batch_size=500)

    with SessionLocal() as db:
        assert db.get(models.Operation, "expired_op_1") is None
        assert db.get(models.Operation, "active_op_2") is not None
        assert db.get(models.RateBucket, ("test_expired_key", int(now.timestamp()) // 60 - 5000)) is None
        # Clean up active_op_2
        db.query(models.Operation).filter_by(id="active_op_2").delete()
        db.commit()

    # 2. Settings validation on null value
    put_res = client.put(
        "/api/v1/settings/test_null_key",
        headers=family["H"],
        json={"value": None},
    )
    assert put_res.status_code == 422
    assert put_res.json()["error"]["code"] == "VALIDATION_ERROR"

    # 3. Payment route access: therapist rejected
    pay_res = client.get("/api/v1/payments", headers=family["T"])
    assert pay_res.status_code == 403

    # 4. Payment route with cross-centre parentId rejected
    family2 = bootstrap(client, "Cross centre payment")
    pay_cross = client.get(
        "/api/v1/payments",
        headers=family["H"],
        params={"parentId": family2["parent"]["_id"]},
    )
    assert pay_cross.status_code == 403
