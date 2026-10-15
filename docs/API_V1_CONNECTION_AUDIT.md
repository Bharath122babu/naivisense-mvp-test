# API v1 connection audit

Audited 2026-09-29 against the FastAPI application and a running local server.

## Results

| Scope | Result |
|---|---|
| OpenAPI `/api/v1` surface | 110 paths, 139 method/path operations |
| Method split | 55 GET, 51 POST, 22 PATCH, 9 DELETE, 2 PUT |
| Frontend call contracts | 97 unique contracts matched to registered backend routes; 0 unmatched |
| No token, all 139 operations | 135 `401`; 4 public routes returned input-validation `422`; 0 `402` |
| Six roles × 139 operations | 834 requests; no unexpected `401`, `402`, `405` or server error other than configured-integration `503` |
| Local live workflow | 3 POST, 4 GET, 3 DELETE passed with expected `200`/`201` and result checks |
| Backend regression suite | 36 passed |
| Browser | Local and public tunnel served the Flutter login page |

The six roles are center head, therapist, lead therapist, parent, dietician and
clinical psychologist. The role sweep uses placeholder IDs and empty bodies to
verify routing, authentication and error handling. It does **not** claim that
every business operation succeeded with valid data. `403`, `404` and `422` are
expected for forbidden roles, missing IDs and incomplete payloads. `503` is
expected for Google/Gemini routes when those integrations are unconfigured.

The four public operations that return `422` for an empty request are
`POST /auth/register`, `POST /auth/refresh`, `POST /users/center-heads`, and
`GET /google/callback` (all under `/api/v1`). The backend has no `402`
response path. If a `402` appears again, record the full request URL, response
headers/body and time; compare `http://127.0.0.1:8000` with the tunnel URL to
locate the proxy or upstream producing it.

## Verified live connection flow

After `python tools/seed_demo.py`, `python tools/verify_v1_live.py` authenticates
through the local API and creates a temporary parent, child and session. It
reads `/auth/me`, `/children` and `/sessions`, cancels the session, deletes the
child and parent, then confirms the deleted child is absent. The workflow keeps
the six standing demo accounts. The recorded result is
`.local/v1_connection_result.json`.

## Fixes and connection plan

1. Start `python tools/run_local.py --no-build --tunnel` if the bundled web
   build exists, or `start_tunnel.bat` to rebuild on Windows. Confirm `/health`
   returns `200` locally and through the current HTTPS tunnel.
2. Use `python tools/seed_demo.py` on a fresh local database. Keep the generated
   `.local/demo_logins.json` private. Log in before calling protected routes;
   a missing or expired bearer token correctly produces `401`.
3. Run `python tools/verify_v1_live.py` for the 3 create, 4 read and 3 delete
   checks. Run `cd backend && python -m pytest -q` for the all-route and role
   sweep. Run `python backend/scripts/audit_routes.py` from the repository root
   to catch frontend/backend route mismatches after edits.
4. For a failing v1 connection, compare the same method/path on local and
   tunnel origins. Check status, response JSON, authorization header, and
   whether the request reaches the FastAPI log. A local-only failure points to
   backend validation, role permission or data; a tunnel-only failure points
   to the tunnel or its upstream.
5. Expand functional tests per feature with valid fixture data and rollback:
   users/children, sessions/assessments, home and diet plans, reports/files,
   notifications, and external integrations. Add a valid role, invalid role,
   missing token and expired token case for each mutating operation. Test
   Google/Gemini only with configured sandbox credentials. Re-run this matrix
   after each API contract change.

Authenticated requests through the public tunnel remain unverified: automatic
approval review rejected sending demo passwords and bearer tokens to a public
Cloudflare Quick Tunnel without specific authorization. Local authenticated
flows passed, and public unauthenticated health/UI checks passed.
