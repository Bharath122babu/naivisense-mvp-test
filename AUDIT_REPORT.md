# NaiviSense merged release audit

> Historical integration snapshot from 2026-09-29. For the current production launch decision, see [the 2026-09-30 production readiness audit](docs/PRODUCTION_READINESS_AUDIT_2026-09-30.md). A later frontend pass fixed the midnight-sensitive test and reached 644 passing Flutter tests, but the authorization and payment defects found in the production audit remain. Do not use the passing counts below as a production approval.

**Audit date:** 2026-09-29

This report covers the merged tree produced from the two supplied archives and the follow-up live v1 connection audit. Details of the endpoint matrix are in `docs/API_V1_CONNECTION_AUDIT.md`.

## Executed checks

| Check | Result |
|---|---|
| Backend regression/security/integration tests | **36 passed** |
| Flutter widget/unit tests | **641 passed** |
| Flutter release web build | **PASS**, served locally and through a public tunnel |
| Flutter static analyzer | **0 errors; 64 existing warning/info diagnostics** |
| Python bytecode compilation | **PASS** |
| Frontend Dart files scanned | **392** |
| Active unresolved Dart imports | **0** |
| Undeclared active Dart package imports | **0** |
| Supported role-routing/login mappings | **6/6** |
| Frontend API call sites detected | **109** |
| Unique frontend method/path contracts | **97** |
| Registered backend `/api/v1` method/path pairs | **139** |
| Unmatched frontend API contracts | **0** |
| ORM tables | **32** |
| Migration tables | **32** |
| ORM/migration schema audit | **PASS** |
| pgvector dimension audit | **768** |
| Runtime Flutter `print/debugPrint` sites | **0** |
| Same-origin SPA/API launcher smoke test | **PASS** |
| Live authenticated v1 workflow | **3 POST, 4 GET, 3 DELETE passed** |
| All v1 operations, six roles | **834 route/auth/error-handling probes passed** |

## Integration repairs made

- Replaced the older backend-bundled UI with the richer supplied standalone Flutter frontend.
- Made API and Socket.IO endpoints runtime-configurable. Flutter Web automatically uses its current browser origin, which makes one-URL tunnel deployments work without rebuilding for each tunnel URL.
- Added the two server contracts used by the newer Centre Head progress UI: `GET /home-plans/{plan_id}/task-logs` and `GET /diet-plans/{plan_id}/meal-logs`.
- Progress routes expose the canonical verification state (`pending`, `approved`, `rejected`) rather than incorrectly presenting every parent completion as approved. Verification now synchronizes the underlying log state as well.
- Fixed broken relative Dart imports introduced in the standalone frontend archive. A comment-aware whole-tree import audit now reports zero active unresolved imports.
- Restored persisted authenticated sessions on app restart and allowed the normal refresh flow to renew an expired access token.
- Hardened account switching: stale refresh failures cannot clear a newer account's credentials, old 401 requests are not replayed under a different user, Socket.IO callbacks are generation-scoped, and account-bound Riverpod caches are invalidated on login/logout.
- Removed production-facing token/socket/location/debug logging.
- Added missing post-login navigation for `lead_therapist`, `dietician`, and `clinical_psychologist`.
- Removed the unfinished `admin` scaffold from active routing because `admin` is not a backend-supported role; leaving its dead buttons active would create guaranteed broken navigation.
- Added debug Android cleartext-localhost support and iOS camera/microphone/photo/location usage descriptions required by the frontend features.
- Added optional same-origin Flutter Web serving in FastAPI and corrected security-header behavior so the API's deny-all CSP does not blank the Flutter application.
- Added `tools/run_local.py`, Windows/macOS/Linux launchers, local SQLite development bootstrap, generated development secrets, and cloudflared/ngrok tunnel startup.
- Strengthened the route auditor so it recognizes repository fields, local `api` bindings, multipart calls, and nested generic Dart calls such as `post<Map<String, dynamic>>`.

## Runtime smoke test executed

Using a real Flutter release web build, the launcher was started with `--no-build` and an active Cloudflare Quick Tunnel. Verified:

- `/health` returned 200.
- `/` served the SPA index.
- a nested browser route returned the SPA index.
- a static asset was served normally.
- an unknown `/api/v1/...` route returned a JSON 404, not Flutter HTML.
- frontend documents did **not** receive the API deny-all Content-Security-Policy.
- API/health responses retained security headers.

The backend was also started successfully through the launcher in API-only mode during the merge. A new SQLite database was seeded with six synthetic role accounts. Their logins and `/auth/me` calls passed locally. The live create/read/delete flow passed locally.

## Environment limits

Flutter was installed locally for this audit; 641 tests and a release web build passed. The current Cloudflare Quick Tunnel served `/health` and the login page. Tunnel URLs are temporary. Authenticated calls through the public tunnel were not executed because automatic approval review rejected sending a demo password and bearer token to that public destination without specific authorization.

`flutter analyze --no-pub` reported 64 non-error diagnostics, mostly unused variables/imports, deprecated Flutter/Dart APIs and async-context lints. These do not prevent the web build or tests; they remain cleanup work outside the v1 connection repair.

The Docker/PostgreSQL production path and mobile release builds were not exercised here. The local SQLite FastAPI runtime and same-origin web path were exercised.

Gemini/Google credentialed calls were not executed because credentials were not supplied.

## Release commands

```bash
python tools/audit_frontend.py
cd backend
python -m pytest -q
python -m compileall -q app tests scripts alembic
python scripts/audit_routes.py
python scripts/audit_schema.py
```

## Production gate

Before handling real clinical data: run Flutter analyze/tests and release builds, boot the Docker/PostgreSQL+pgvector stack from a clean database, run Alembic against that live database, perform browser/mobile role-by-role acceptance tests, test an authenticated Socket.IO reconnect, exercise credentialed Google/Gemini sandbox accounts if enabled, and complete deployment-specific privacy/security review.
