"""HTTP contract checks for the complete v1 surface and a real CRUD journey."""
from __future__ import annotations

import re

from app.main import app
from app.db import SessionLocal
from app import models
from test_backend import admin_headers


METHODS = {"get", "post", "put", "patch", "delete"}
PUBLIC_VALIDATION_ROUTES = {
    ("POST", "/api/v1/auth/join-requests"),
    ("POST", "/api/v1/auth/join-status"),
    ("POST", "/api/v1/auth/accept-invite"),
    ("POST", "/api/v1/auth/refresh"),
    ("POST", "/api/v1/auth/forgot-password"),
    ("POST", "/api/v1/auth/reset-password"),
    ("POST", "/api/v1/auth/verify-email"),
    ("POST", "/api/v1/auth/resend-verification"),
    ("GET", "/api/v1/google/callback"),
}


def _operations():
    for path, operations in app.openapi()["paths"].items():
        if path.startswith("/api/v1"):
            for method in operations:
                if method in METHODS:
                    yield method.upper(), path


def _url(path: str) -> str:
    return re.sub(r"\{[^}]+\}", "missing", path)


def _request(client, method: str, path: str, headers=None):
    return client.request(
        method,
        _url(path),
        headers=headers,
        json={} if method in {"POST", "PUT", "PATCH"} else None,
    )


def _center(client, suffix: str):
    response = client.post(
        "/api/v1/users/center-heads",
        headers=admin_headers(client),
        json={
            "name": "Connection Audit Center",
            "phone": f"+919800000{suffix}01",
            "password": "AuditPass123!",
            "role": "center_head",
            "center_name": "Connection Audit Center",
        },
    )
    assert response.status_code == 201, response.text
    result=response.json()
    result.update(client.post("/api/v1/auth/login",json={"phone":f"+919800000{suffix}01","password":"AuditPass123!"}).json())
    with SessionLocal() as db:
        db.get(models.CenterProfile,result["user"]["_id"]).status="active"
        db.get(models.User,result["user"]["_id"]).must_change_password=False;db.commit()
    return result


def _headers(token: str):
    return {"Authorization": f"Bearer {token}"}


def test_every_v1_method_has_the_expected_unauthenticated_boundary(client):
    operations = sorted(_operations(),key=lambda op: '/auth/logout' in op[1])
    assert operations
    problems = []
    for method, path in operations:
        response = _request(client, method, path)
        expected = 400 if path=='/api/v1/google/callback' else 422 if (method, path) in PUBLIC_VALIDATION_ROUTES else 401
        if response.status_code != expected:
            problems.append((method, path, expected, response.status_code, response.text[:160]))
    assert not problems, problems


def test_all_roles_can_reach_v1_methods_without_payment_or_server_errors(client):
    center = _center(client, "1")
    tokens = {"center_head": center["accessToken"]}
    center_headers = _headers(center["accessToken"])
    roles = ("therapist", "lead_therapist", "parent", "dietician", "clinical_psychologist")
    for index, role in enumerate(roles, start=2):
        phone = f"+9198000001{index:02d}"
        endpoint = (
            "/api/v1/users/parents" if role == "parent"
            else "/api/v1/users/therapists" if role == "therapist"
            else "/api/v1/users/staff"
        )
        created = client.post(
            endpoint,
            headers=center_headers,
            json={"name": f"Audit {role}", "phone": phone, "password": "AuditPass123!", "role": role},
        )
        assert created.status_code == 201, (role, created.text)
        login = client.post("/api/v1/auth/login", json={"phone": phone, "password": "AuditPass123!"})
        assert login.status_code == 200, (role, login.text)
        changed=client.post("/api/v1/auth/change-password",headers=_headers(login.json()["accessToken"]),json={"current_password":"AuditPass123!","new_password":"OwnAuditPass456!"})
        assert changed.status_code==200,changed.text
        tokens[role] = changed.json()["accessToken"]

    problems = []
    operations = sorted(_operations(),key=lambda op: '/auth/logout' in op[1])
    for role, token in tokens.items():
        headers = _headers(token)
        for method, path in operations:
            if path=='/api/v1/auth/logout-all':continue  # Tested separately; would revoke the harness's current token.
            response = _request(client, method, path, headers)
            if response.status_code in {402, 405} or response.status_code >= 500 and response.status_code != 503:
                problems.append((role, method, path, response.status_code, response.text[:160]))
            if response.status_code == 401 and (method, path) != ("POST", "/api/v1/auth/login"):
                problems.append((role, method, path, response.status_code, response.text[:160]))
    assert not problems, problems


def test_v1_create_read_delete_flow_and_role_permissions(client):
    center = _center(client, "2")
    head = _headers(center["accessToken"])
    therapist = client.post(
        "/api/v1/users/therapists", headers=head,
        json={"name": "Audit Therapist", "phone": "+919800112002", "password": "AuditPass123!"},
    )
    parent = client.post(
        "/api/v1/users/parents", headers=head,
        json={"name": "Audit Parent", "phone": "+919800112003", "password": "AuditPass123!"},
    )
    assert therapist.status_code == parent.status_code == 201
    therapist_id = therapist.json()["_id"]
    parent_id = parent.json()["_id"]
    child = client.post(
        "/api/v1/children", headers=head,
        json={
            "name": "Synthetic Child", "dob": "2020-01-01T00:00:00Z", "gender": "boy",
            "diagnosis": ["speech delay"], "therapy_targets": ["speech"], "severity": "mild",
            "parent_id": parent_id,
            "therapists": [{
                "therapist_id": therapist_id,
                "therapy_type": "speech",
                "schedule": [{"enrollment_mode": "offline", "days": [1], "from_time": "10:00", "to_time": "11:00"}],
            }],
        },
    )
    assert child.status_code == 201, child.text
    child_id = child.json()["_id"]
    logged_in = client.post(
        "/api/v1/auth/login", json={"phone": "+919800112002", "password": "AuditPass123!"},
    )
    assert logged_in.status_code == 200, logged_in.text
    changed=client.post("/api/v1/auth/change-password",headers=_headers(logged_in.json()["accessToken"]),json={"current_password":"AuditPass123!","new_password":"OwnAuditPass456!"})
    assert changed.status_code==200,changed.text
    therapist_headers = _headers(changed.json()["accessToken"])
    session = client.post(
        "/api/v1/sessions", headers=therapist_headers,
        json={
            "child_id": child_id, "scheduled_at": "2030-03-01T10:00:00Z",
            "duration_min": 45, "type": "speech", "mode": "offline",
        },
    )
    assert session.status_code == 201, session.text
    session_id = session.json()["_id"]

    assert client.get("/api/v1/auth/me", headers=head).status_code == 200
    assert client.get("/api/v1/children", headers=head).status_code == 200
    assert client.get(f"/api/v1/children/{child_id}", headers=head).status_code == 200
    assert client.get("/api/v1/sessions", headers=therapist_headers).status_code == 200
    assert client.delete(f"/api/v1/children/{child_id}", headers=therapist_headers).status_code == 403

    cancelled = client.delete(f"/api/v1/sessions/{session_id}", headers=therapist_headers)
    assert cancelled.status_code == 200 and cancelled.json()["status"] == "cancelled", cancelled.text
    removed_child = client.delete(f"/api/v1/children/{child_id}", headers=head)
    assert removed_child.status_code == 200 and removed_child.json()["success"] is True
    assert client.get(f"/api/v1/children/{child_id}", headers=head).status_code == 404
    removed_therapist = client.delete(f"/api/v1/users/{therapist_id}", headers=head)
    assert removed_therapist.status_code == 200 and removed_therapist.json()["success"] is True
