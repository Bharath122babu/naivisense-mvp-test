#!/usr/bin/env python3
"""Create synthetic local-only login accounts through the real v1 API."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import secrets
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / ".local" / "demo_logins.json"


def call(base: str, method: str, path: str, body: dict | None = None, token: str | None = None):
    headers = {"Accept": "application/json"}
    if body is not None:
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = f"Bearer {token}"
    request = Request(
        base + path,
        data=json.dumps(body).encode() if body is not None else None,
        headers=headers,
        method=method,
    )
    try:
        with urlopen(request, timeout=15) as response:
            raw = response.read()
            return response.status, json.loads(raw) if raw else None
    except HTTPError as error:
        raise RuntimeError(f"{method} {path} returned {error.code}: {error.read().decode()}") from error
    except URLError as error:
        raise RuntimeError(f"Cannot reach the local API at {base}: {error.reason}") from error


def main():
    parser = argparse.ArgumentParser(description="Create and verify synthetic NaiviSense demo users.")
    parser.add_argument("--port", type=int, default=8000)
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        parser.error("port must be between 1 and 65535")
    if OUTPUT.exists():
        raise SystemExit(f"Demo logins already exist: {OUTPUT}")

    base = f"http://127.0.0.1:{args.port}"
    status, health = call(base, "GET", "/health")
    if status != 200 or health.get("status") != "ok":
        raise RuntimeError("The local API is not healthy")

    phone_seed = secrets.randbelow(100_000_000)
    roles = ("center_head", "therapist", "lead_therapist", "parent", "dietician", "clinical_psychologist")
    accounts = {
        role: {"phone": f"+919{phone_seed:08d}{index}", "password": secrets.token_urlsafe(18)}
        for index, role in enumerate(roles)
    }
    operator_token = os.environ.get("NAIVISENSE_OPERATOR_TOKEN")
    if not operator_token:
        raise SystemExit("Set NAIVISENSE_OPERATOR_TOKEN to a signed-in platform administrator token; public centre registration is disabled.")
    center = accounts["center_head"]
    _, registered = call(base, "POST", "/api/v1/users/center-heads", {
        "name": "Demo Center Head", "phone": center["phone"], "password": center["password"],
        "center_name": "NaiviSense Demo Center",
    }, operator_token)
    _, center_login = call(base, "POST", "/api/v1/auth/login", center)
    if center_login['user'].get('must_change_password') or center_login['user'].get('mustChangePassword'):
        password = secrets.token_urlsafe(18)
        _, center_login = call(base, 'POST', '/api/v1/auth/change-password', {
            'current_password': center['password'], 'new_password': password,
        }, center_login['accessToken'])
        center['password'] = password
    center_token = center_login["accessToken"]
    created = {"center_head": center_login["user"]["_id"]}

    for role in roles[1:]:
        endpoint = (
            "/api/v1/users/parents" if role == "parent"
            else "/api/v1/users/therapists" if role == "therapist"
            else "/api/v1/users/staff"
        )
        _, user = call(base, "POST", endpoint, {
            "name": f"Demo {role.replace('_', ' ').title()}",
            "phone": accounts[role]["phone"], "password": accounts[role]["password"], "role": role,
        }, center_token)
        created[role] = user["_id"]

    _, child = call(base, "POST", "/api/v1/children", {
        "name": "Synthetic Demo Child", "dob": "2020-01-01T00:00:00Z", "gender": "other",
        "diagnosis": ["demo only"], "severity": "mild", "therapy_targets": ["communication"],
        "parent_id": created["parent"],
        "therapists": [{
            "therapist_id": created["therapist"], "therapy_type": "speech",
            "schedule": [{"enrollment_mode": "offline", "days": [1], "from_time": "10:00", "to_time": "11:00"}],
        }],
    }, center_token)

    for role, credentials in accounts.items():
        status, login = call(base, "POST", "/api/v1/auth/login", credentials)
        if status != 200 or login["user"]["role"] != role:
            raise RuntimeError(f"Demo login verification failed for {role}")
        if login["user"].get("must_change_password"):
            password = secrets.token_urlsafe(18)
            _, login = call(base, "POST", "/api/v1/auth/change-password", {
                "current_password": credentials["password"], "new_password": password,
            }, login["accessToken"])
            credentials["password"] = password
        status, me = call(base, "GET", "/api/v1/auth/me", token=login["accessToken"])
        if status != 200 or me["role"] != role:
            raise RuntimeError(f"Authenticated v1 verification failed for {role}")

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps({
        "note": "Synthetic local-development accounts only; never use with real clinical data.",
        "created_at": datetime.now(timezone.utc).isoformat(),
        "base_url": base,
        "child_id": child["_id"],
        "accounts": accounts,
    }, indent=2))
    print(f"Created and verified {len(accounts)} role logins. Credentials: {OUTPUT}")


if __name__ == "__main__":
    main()
