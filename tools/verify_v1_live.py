#!/usr/bin/env python3
"""Exercise three real GET, POST, and DELETE v1 flows against localhost."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import secrets

from seed_demo import OUTPUT as DEMO_LOGINS, call

ROOT = Path(__file__).resolve().parents[1]
RESULT = ROOT / ".local" / "v1_connection_result.json"


def main():
    parser = argparse.ArgumentParser(description="Verify authenticated v1 read/create/delete connections.")
    parser.add_argument("--port", type=int, default=8000)
    args = parser.parse_args()
    if not DEMO_LOGINS.is_file():
        raise SystemExit("Run python tools/seed_demo.py first.")
    credentials = json.loads(DEMO_LOGINS.read_text())["accounts"]
    base = f"http://127.0.0.1:{args.port}"
    _, center_login = call(base, "POST", "/api/v1/auth/login", credentials["center_head"])
    try:
        _, therapist_login = call(base, "POST", "/api/v1/auth/login", credentials["therapist"])
    except RuntimeError:
        creds = dict(credentials["therapist"], password=credentials["therapist"]["password"] + "!")
        _, therapist_login = call(base, "POST", "/api/v1/auth/login", creds)
        credentials["therapist"]["password"] = creds["password"]
    center_token = center_login["accessToken"]
    therapist_token = therapist_login["accessToken"]
    if therapist_login["user"].get("must_change_password") or therapist_login["user"].get("mustChangePassword"):
        new_pass = credentials["therapist"]["password"] + "!"
        _, changed = call(base, "POST", "/api/v1/auth/change-password", {
            "current_password": credentials["therapist"]["password"],
            "new_password": new_pass,
        }, token=therapist_token)
        therapist_token = changed["accessToken"]
        credentials["therapist"]["password"] = new_pass
    therapist_id = therapist_login["user"]["_id"]
    suffix = secrets.randbelow(100_000_000)
    checks = []

    def checked(method, path, expected, body=None, token=None):
        status, response = call(base, method, path, body, token)
        if status != expected:
            raise RuntimeError(f"{method} {path}: expected {expected}, received {status}")
        checks.append({"method": method, "path": path, "status": status})
        return response

    # Create a separate synthetic family; the standing demo accounts remain usable.
    parent = checked("POST", "/api/v1/users/parents", 201, {
        "name": "Temporary Audit Parent", "phone": f"+919{suffix:08d}0",
        "password": secrets.token_urlsafe(18),
    }, center_token)
    child = checked("POST", "/api/v1/children", 201, {
        "name": "Temporary Audit Child", "dob": "2020-01-01T00:00:00Z", "gender": "other",
        "diagnosis": ["demo only"], "severity": "mild", "therapy_targets": ["communication"],
        "parent_id": parent["_id"],
        "therapists": [{
            "therapist_id": therapist_id, "therapy_type": "speech",
            "schedule": [{"enrollment_mode": "offline", "days": [1], "from_time": "10:00", "to_time": "11:00"}],
        }],
    }, center_token)
    session = checked("POST", "/api/v1/sessions", 201, {
        "child_id": child["_id"], "scheduled_at": "2030-03-01T10:00:00Z",
        "duration_min": 45, "type": "speech", "mode": "offline",
    }, therapist_token)

    me = checked("GET", "/api/v1/auth/me", 200, token=center_token)
    children = checked("GET", "/api/v1/children", 200, token=center_token)
    sessions = checked("GET", "/api/v1/sessions", 200, token=therapist_token)
    if me["role"] != "center_head" or not any(c["_id"] == child["_id"] for c in children):
        raise RuntimeError("Authenticated GET results did not include the created child")
    if not any(s["_id"] == session["_id"] for s in sessions):
        raise RuntimeError("Authenticated GET results did not include the created session")

    cancelled = checked("DELETE", f"/api/v1/sessions/{session['_id']}", 200, token=therapist_token)
    if cancelled["status"] != "cancelled":
        raise RuntimeError("DELETE session did not cancel the session")
    checked("DELETE", f"/api/v1/children/{child['_id']}", 200, token=center_token)
    checked("DELETE", f"/api/v1/users/{parent['_id']}", 200, token=center_token)
    remaining = checked("GET", "/api/v1/children", 200, token=center_token)
    if any(c["_id"] == child["_id"] for c in remaining):
        raise RuntimeError("Deleted child is still visible in the active list")

    RESULT.write_text(json.dumps({
        "checked_at": datetime.now(timezone.utc).isoformat(),
        "base_url": base,
        "checks": checks,
        "summary": {method: sum(c["method"] == method for c in checks) for method in ("GET", "POST", "DELETE")},
    }, indent=2))
    print(f"Live v1 connections passed: 4 GET, 3 POST, 3 DELETE. Result: {RESULT}")


if __name__ == "__main__":
    main()
