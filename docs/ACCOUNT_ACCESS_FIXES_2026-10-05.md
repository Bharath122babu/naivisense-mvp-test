# Account access fixes and current verification

A-1, A-3 and A-4 are in scope and implemented. The earlier review wrongly deferred these requested flows. Phone OTP (A-2) remains deferred until an SMS provider is selected. No push or deployment was performed.

## Implemented flows

- New centres remain pending until a platform administrator approves them. Approval allocates an atomic, unique city sequence such as `NVS-IND-0001`. Rejection/suspension require a reason; reactivation preserves the ID. Suspension revokes centre sessions. HTTP and Socket.IO enforce the centre and temporary-password gates. Existing centres remain active during migration.
- Platform administrators can review centre contacts, registration numbers and certificates, approve/reject/suspend/reactivate centres, and manage their own password. They cannot enter clinical records. Their accounts are created through an owner-operated CLI, never public registration or a default shared password.
- Parent and therapist enrolment can omit the password. The head receives a seven-day invitation; the recipient chooses their own password. Tokens are stored as hashes, expire, are single-use, and are invalidated on resend. Email delivery is queued when an address exists. Heads can copy/share a link when no email is available. No messages were sent externally during this work.
- Legacy head-selected passwords remain compatible and require a password change before clinical access. Account menus provide self-service password change and sign-out everywhere. Password changes issue fresh credentials for the current device and invalidate previous access/refresh credentials. Ordinary sign-out remains per-device.
- Therapist enrolment handles the real flat API response. If account creation succeeds but a document upload fails, the invitation is retained and the UI reports the account as created with a document retry instruction.

## Media and capacity

Videos play inside the app with current account credentials: same-origin HttpOnly cookies on web and an Authorization header on native platforms. The API no longer supplies signed video capabilities; even a correctly signed video URL requires authentication and the current tenant/child permissions. Photos and documents still use the existing one-hour signed-link mechanism. The browser video picker is conditionally imported so browser-only libraries do not enter the native app.

Video uploads accept 150 MiB; photos/documents remain limited to 25 MiB. Larger videos must be trimmed; automatic compression is not implemented. The multipart request envelope is 160 MiB, Caddy allows 168 MB, and upload deadlines permit ten minutes with the existing inactivity cutoff. Native uploads stream files. Browser selection rejects oversized videos before reading the bytes. Config templates expose the corresponding limits. Existing private environment overrides may need to be updated manually. Readiness reserves room for both spooled and final copies across workers. The production Compose default is two workers with Redis.

The default media choices were stated while waiting for optional owner feedback. They can be changed later without inventing a provider or starting a deployment.

## Migration and production verification

The current Alembic revision is **`0006_centre_approval`**. Both production startup and readiness compare the database to the shared `CURRENT_REVISION`; neither retains a `0004_reliability` literal. Local SQLite startup upgrades the old schema before metadata can pre-create migration-owned tables.

Migration 0005 still performs irreversible duplicate cleanup, assessment-history trimming and phone normalization. Do not apply it to real data until the PostgreSQL checks pass and a recoverable database/upload backup is verified. Migration 0006 adds centre approval, invitations and city sequences; existing centres keep access and existing users retain their prior sign-in flow.

PostgreSQL, Redis, Docker and the Android SDK were not discoverable on this Windows machine. Claude's statement about an available PostgreSQL 16/Redis workspace is not evidence of a local test run. This remains a release gate, not a passing result.

The test suite now runs the frozen PostgreSQL baseline through 0004 in uniquely generated schemas of an explicitly supplied disposable database ending in `_test`, seeds duplicate logs/verification rows, phones, assessment history and availability, then applies 0005/0006 and checks the results. A collision fixture verifies the migration stops without changing the original data. Other PostgreSQL checks exercise bookings, refresh rotation, payment replay, job claims, plan approval, one-time invitations and simultaneous city-code allocation. Redis delivery has its own real-service test.

CI supplies pgvector/PostgreSQL **16 and 17**, Redis, and strict integration mode. Strict mode fails when any check skips. CI has been configured here; it has not been executed here.

For Claude's isolated environment, use only a disposable synthetic database and Redis database, then run from `backend`:

```sh
# Supply local test-service URLs privately; never use the production URLs.
export DATABASE_URL="$NAIVISENSE_TEST_POSTGRES_URL"
export NAIVISENSE_REQUIRE_INTEGRATION=true
python -m pip install -r requirements.lock pytest
alembic upgrade head
python -m pytest -q
python scripts/check_postgres.py
```

Set both `NAIVISENSE_TEST_POSTGRES_URL` and `NAIVISENSE_TEST_REDIS_URL` before running. The former must identify a disposable database ending in `_test`. The migration tests remove only their generated test schemas. The supplied migration fixtures are synthetic, not a copy of patient data.

## Administrator setup

For a local preview, start it once to initialize its private database/runtime, then run from the project root:

```sh
python tools/create_local_admin.py --name "Your name" --phone "+91YOURNUMBER" --email "you@example.com"
```

Replace the sample details; the tool privately prompts for a password and uses the preview's existing configuration. It does not create a database or administrator merely by starting the app.

For PostgreSQL, use the configured database owner environment after migration and run from `backend`:

```sh
python -m scripts.create_platform_admin --name "Your name" --phone "+91YOURNUMBER" --email "you@example.com"
```

The production API keeps its restricted application database role. No administrator was created in a real database during this work.

## Current evidence

| Check | Result |
|---|---|
| Backend suite | 179 passed; 10 PostgreSQL/Redis checks skipped; one dependency deprecation warning |
| Flutter suite | 715 passed |
| Flutter analysis | 0 errors, 0 warnings; 77 informational style/deprecation diagnostics |
| API connection audit | 156 backend routes, 114 frontend calls, 0 unmatched |
| ORM/migration audit | 40 tables; columns match; pgvector dimension 768 |
| Python source compilation | Passed |
| Web release | JavaScript build passed; source fingerprint recorded |
| Local capacity probe | 300 idle TCP connections: health 200; 16 stalled uploads: login 200 in 109 ms; 300/300 authenticated sockets, ten health samples, p95 9.2 ms |
| Android bundle/APK | Bundle attempt stopped because Android SDK is missing; no APK or physical-phone test |

The capacity probe was a short, single-worker SQLite test without Redis. It is not a long PostgreSQL/Redis staging soak or a production-capacity claim. Its measurements are in `LOCAL_CAPACITY_PROBE_2026-10-05.json`; rerun it with `python tools/verify_local_capacity.py` after installing test dependencies from `backend/requirements-dev.txt`.

Next gates are real PostgreSQL/Redis verification (including seeded migrations), sustained multi-worker staging load, real email delivery, and Android SDK/signing/device tests. A failed PostgreSQL check must be repaired before migrating real data. The owner will push the source; building and testing an APK comes afterward.
