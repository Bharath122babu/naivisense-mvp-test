#!/usr/bin/env python3
"""Execute post-deployment synthetic smoke tests against the running API."""
import json
import secrets
import sys
import time
from pathlib import Path
import httpx

ROOT = Path(__file__).resolve().parents[1]
DEMO_FILE = ROOT / ".local" / "demo_logins.json"

def run_smoke_tests(base_url="http://127.0.0.1:8000"):
    print(f"=== Starting NaiviSense Post-Deployment Smoke Tests against {base_url} ===")
    results = []

    def record(name, status, passed, latency_ms, details=None):
        results.append({
            "name": name,
            "status": status,
            "passed": passed,
            "latency_ms": round(latency_ms, 2),
            "details": details or ""
        })
        mark = "PASS" if passed else "FAIL"
        print(f"[{mark}] {name} ({status}) - {latency_ms:.1f}ms - {details or ''}")

    client = httpx.Client(base_url=base_url, timeout=10.0)

    # 1. Health Endpoint
    t0 = time.perf_counter()
    resp = client.get("/health")
    lat = (time.perf_counter() - t0) * 1000
    is_ok = resp.status_code == 200 and resp.json().get("status") == "ok"
    record("Health check (GET /health)", resp.status_code, is_ok, lat, resp.text)

    # Load Demo Accounts
    if not DEMO_FILE.exists():
        print(f"Error: {DEMO_FILE} not found. Run seed_demo.py first.")
        return False
    demo_data = json.loads(DEMO_FILE.read_text())
    accounts = demo_data["accounts"]

    # 2. Authentication: Invalid Credentials Rejection
    t0 = time.perf_counter()
    resp = client.post("/api/v1/auth/login", json={"phone": "+919999999999", "password": "WrongPassword!999"})
    lat = (time.perf_counter() - t0) * 1000
    is_401 = resp.status_code == 401 and resp.json().get("error", {}).get("code") == "UNAUTHORIZED"
    record("Invalid credentials rejection (POST /auth/login)", resp.status_code, is_401, lat, "Returned 401 UNAUTHORIZED")

    # 3. Authentication: Valid Login for Center Head
    ch_creds = accounts["center_head"]
    t0 = time.perf_counter()
    resp = client.post("/api/v1/auth/login", json=ch_creds)
    lat = (time.perf_counter() - t0) * 1000
    ch_token = resp.json().get("accessToken") if resp.status_code == 200 else None
    record("Center Head login (POST /auth/login)", resp.status_code, resp.status_code == 200 and bool(ch_token), lat)

    # 4. Authentication: Valid Login for Therapist (with password change fallback)
    th_creds = accounts["therapist"]
    t0 = time.perf_counter()
    resp = client.post("/api/v1/auth/login", json=th_creds)
    if resp.status_code == 401:
        th_creds = dict(th_creds, password=th_creds["password"] + "!")
        resp = client.post("/api/v1/auth/login", json=th_creds)
    lat = (time.perf_counter() - t0) * 1000
    th_token = resp.json().get("accessToken") if resp.status_code == 200 else None
    record("Therapist login (POST /auth/login)", resp.status_code, resp.status_code == 200 and bool(th_token), lat)

    # 5. Authentication: Valid Login for Parent (with password change fallback)
    p_creds = accounts["parent"]
    t0 = time.perf_counter()
    resp = client.post("/api/v1/auth/login", json=p_creds)
    if resp.status_code == 401:
        p_creds = dict(p_creds, password=p_creds["password"] + "!")
        resp = client.post("/api/v1/auth/login", json=p_creds)
    lat = (time.perf_counter() - t0) * 1000
    p_token = resp.json().get("accessToken") if resp.status_code == 200 else None
    # If temporary password change is required, change it
    if resp.status_code == 200 and resp.json().get("user", {}).get("must_change_password"):
        new_pass = p_creds["password"] + "!"
        t_ch = time.perf_counter()
        resp_ch = client.post("/api/v1/auth/change-password", headers={"Authorization": f"Bearer {p_token}"}, json={
            "current_password": p_creds["password"],
            "new_password": new_pass
        })
        lat_ch = (time.perf_counter() - t_ch) * 1000
        if resp_ch.status_code == 200:
            p_token = resp_ch.json().get("accessToken")
            record("Parent temporary password change (POST /auth/change-password)", resp_ch.status_code, True, lat_ch)
    record("Parent login (POST /auth/login)", resp.status_code, resp.status_code == 200 and bool(p_token), lat)

    # 6. Auth Verification: GET /auth/me for each role
    for role, tok in [("Center Head", ch_token), ("Therapist", th_token), ("Parent", p_token)]:
        if tok:
            t0 = time.perf_counter()
            resp = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {tok}"})
            lat = (time.perf_counter() - t0) * 1000
            ok = resp.status_code == 200 and "_id" in resp.json() and "role" in resp.json()
            record(f"Identity verification for {role} (GET /auth/me)", resp.status_code, ok, lat)

    # 7. Unauthenticated Rejection
    t0 = time.perf_counter()
    resp = client.get("/api/v1/children")
    lat = (time.perf_counter() - t0) * 1000
    is_401 = resp.status_code == 401
    record("Unauthenticated request rejection (GET /children)", resp.status_code, is_401, lat)

    # 8. Role-Based Access Restriction: Parent cannot enroll therapist
    t0 = time.perf_counter()
    resp = client.post("/api/v1/users/therapists", headers={"Authorization": f"Bearer {p_token}"}, json={
        "name": "Unauthorized Staff", "phone": "+919111111111", "password": "Password123!"
    })
    lat = (time.perf_counter() - t0) * 1000
    is_403 = resp.status_code == 403
    record("Privilege boundary: Parent cannot enroll staff (POST /users/therapists)", resp.status_code, is_403, lat, "Returned 403 FORBIDDEN")

    # 9. Center Management (Center Head)
    t0 = time.perf_counter()
    resp = client.get("/api/v1/centre", headers={"Authorization": f"Bearer {ch_token}"})
    lat = (time.perf_counter() - t0) * 1000
    record("Center profile access (GET /centre)", resp.status_code, resp.status_code == 200, lat)

    # 10. Children Listing (Center Head vs Parent)
    t0 = time.perf_counter()
    resp_ch = client.get("/api/v1/children", headers={"Authorization": f"Bearer {ch_token}"})
    lat_ch = (time.perf_counter() - t0) * 1000
    record("Center Head children list (GET /children)", resp_ch.status_code, resp_ch.status_code == 200, lat_ch, f"Count: {len(resp_ch.json())}")

    t0 = time.perf_counter()
    resp_p = client.get("/api/v1/children", headers={"Authorization": f"Bearer {p_token}"})
    lat_p = (time.perf_counter() - t0) * 1000
    record("Parent children list (GET /children)", resp_p.status_code, resp_p.status_code == 200, lat_p, f"Count: {len(resp_p.json())}")

    # 11. Therapy Sessions Listing
    t0 = time.perf_counter()
    resp = client.get("/api/v1/sessions", headers={"Authorization": f"Bearer {ch_token}"})
    lat = (time.perf_counter() - t0) * 1000
    record("Therapy sessions list (GET /sessions)", resp.status_code, resp.status_code == 200, lat, f"Count: {len(resp.json())}")

    # 12. Assessments Listing (requires authorized childId)
    child_id = demo_data.get("child_id")
    t0 = time.perf_counter()
    resp = client.get(f"/api/v1/assessments?childId={child_id}", headers={"Authorization": f"Bearer {ch_token}"})
    lat = (time.perf_counter() - t0) * 1000
    record("Child-scoped assessments list (GET /assessments?childId=...)", resp.status_code, resp.status_code == 200, lat, f"Count: {len(resp.json())}")

    # 13. Payments Listing
    t0 = time.perf_counter()
    resp = client.get("/api/v1/payments", headers={"Authorization": f"Bearer {ch_token}"})
    lat = (time.perf_counter() - t0) * 1000
    record("Payments list (GET /payments)", resp.status_code, resp.status_code == 200, lat, f"Count: {len(resp.json())}")

    # 14. Tenant Isolation / Invalid ID Protection
    fake_id = secrets.token_hex(12)
    t0 = time.perf_counter()
    resp = client.get(f"/api/v1/children/{fake_id}", headers={"Authorization": f"Bearer {ch_token}"})
    lat = (time.perf_counter() - t0) * 1000
    is_404 = resp.status_code == 404
    record("Non-existent/Unassigned child isolation (GET /children/{id})", resp.status_code, is_404, lat, "Returned 404 NOT_FOUND")

    # 15. Path Traversal Protection
    t0 = time.perf_counter()
    resp = client.get("/api/v1/clinical/evidence/..%2fescape.png", headers={"Authorization": f"Bearer {ch_token}"})
    lat = (time.perf_counter() - t0) * 1000
    not_200 = resp.status_code in {400, 403, 404, 422}
    record("Path traversal rejection (GET /evidence/..%2fescape.png)", resp.status_code, not_200, lat, f"Blocked with {resp.status_code}")

    # Summary
    passed_count = sum(1 for r in results if r["passed"])
    total_count = len(results)
    avg_lat = sum(r["latency_ms"] for r in results) / total_count if total_count else 0
    print("\n=== Smoke Test Summary ===")
    print(f"Total Checks: {total_count}")
    print(f"Passed: {passed_count}/{total_count}")
    print(f"Failed: {total_count - passed_count}")
    print(f"Average Latency: {avg_lat:.2f} ms")

    output_path = ROOT / ".local" / "smoke_test_results.json"
    output_path.write_text(json.dumps({
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "base_url": base_url,
        "total": total_count,
        "passed": passed_count,
        "failed": total_count - passed_count,
        "average_latency_ms": round(avg_lat, 2),
        "results": results
    }, indent=2))
    print(f"Results written to {output_path}")
    return passed_count == total_count

if __name__ == "__main__":
    success = run_smoke_tests()
    sys.exit(0 if success else 1)
