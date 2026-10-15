# Code reliability fixes — 2026-10-02

## What changed

| Area | Implemented fix |
| --- | --- |
| Video links | Upload accepts concern, alert and review IDs, checks center/child access and saves links. Multipart replay does not create another video. |
| Files and calendar | Upload records orphan-cleanup intent before writing. Failed DB commits roll back/remove new bytes; cleanup recovers after a crash. Deletion is queued with DB deletion. Calendar jobs operate on committed intent; deterministic IDs recover provider success followed by a crash, and stale calls reconcile to the latest saved version. Switching back to online uses a fresh lifecycle ID. |
| Repeat submissions | Important create routes accept actor-scoped `Idempotency-Key` and request fingerprints. Business rows and encrypted responses commit atomically. Mismatch returns 409; concurrent processing returns retryable conflict. Flutter persists hashes/random IDs, preserving retry identity across uncertain failures and new service instances. Successful submissions clear their identity. |
| Delivery failures | Encrypted jobs use recoverable leases, atomic claims, exponential retries and five-attempt failure status. False email delivery is a failure. Calendar pending/synced/failed state is shown on session cards. `backend/scripts/manage_jobs.py` inspects/retries failures. Completed jobs expire after seven days; cached operations after a day. |
| Lists/queries | Lists accept offset and a 1–200 limit, keep JSON arrays and provide continuation headers. Flutter follows continuations; explicit pagination fetches one page. Automatic accumulation has a 10,000-item bound. Child lists batch assignments/sessions, therapist overview batches profiles/children, attendance checks batch IDs and payment totals use SQL aggregation. |
| Contracts | Typed child/staff enrollment, payment creation, session creation/updates and notes reject unknown fields and bound lengths/scores/modes/types/schedules. Nested clinical JSON has depth/size bounds; numbers reject booleans, fractions for integer fields and non-finite values. Free-text session notes remain inside the notes object, fixing the client parsing failure. |
| Workers/realtime | Request limits use shared atomic DB counters. Redis forwards Socket.IO events; each receiving worker reauthenticates its own recipients. Socket authentication/access-audit DB calls run in a threadpool. Broker publication failure triggers saved-job retries. Readiness checks Redis. Production Compose supplies private Redis and honors validated worker count. |
| PostgreSQL tests | Separate CI uses migrated PostgreSQL/pgvector and real Redis. Tests explicitly opt into a disposable `_test` DB. Concurrency tests cover bookings, refresh rotation, repeat approval/submissions and job claims; broker test covers remote delivery/revoked sockets. Draft/session locking was tightened. |

Migration: `backend/alembic/versions/0004_reliability.py`. Production startup requires revision `0004_reliability`. Local SQLite startup adds new session columns for existing development databases.

## Verification actually run

- Backend: **80 passed, 6 skipped**. Six require PostgreSQL/Redis and are configured in CI. One existing Starlette/httpx deprecation warning remains.
- Flutter: **697 passed**, including persistent retry, multipart identity, pagination and calendar status tests.
- Analyzer: **0 errors**, with nonblocking lint warnings/information. Release web build succeeded. WASM dry-run warnings concern JavaScript interoperability packages; the JavaScript release built successfully.
- Route audit: 113 client calls, 101 unique calls, 143 API method/path routes, **0 unmatched**. Schema audit: **38 ORM/migration tables match**, vector dimensions 768.
- PostgreSQL migration SQL compiled offline through 0004. SQL generation is verified; **execution on PostgreSQL is not verified locally**.
- Dependency audits: **40 pinned Python packages, 0 reported vulnerabilities**; **142 Dart packages, 0 with reported vulnerabilities**. Package compatibility check passed.
- Restarted local server: health, readiness and OpenAPI return 200. Served `main.dart.js` matches the new compiled file by SHA-256. Browser login shows password recovery and account creation.
- Real localhost synthetic journeys: **4 GET, 3 POST, 3 DELETE passed**. Temporary family/session records are created/read, then cancelled or soft-deleted.

Logs/results remain under `.local/`, excluded from the ZIP. The package contains source, migrations, tests, deployment configuration and compiled assets, excluding local credentials/databases/uploads.

## Remaining launch gates

The eight code areas are addressed. This is a verified local release candidate; production readiness remains conditional on:

1. Passing `postgres-business` CI and staging with two actual Uvicorn workers. PostgreSQL/Redis are not installed on this Windows host; external-runtime success is not claimed here.
2. Applying 0004 with owner credentials and verifying the restricted runtime role, persistent storage and HTTPS deployment.
3. Exercising real SMTP recovery/verification/reschedule delivery and Google OAuth/calendar/meeting creation/retry with staging credentials.
4. Completing backup restore and operational alert checks in `PRODUCTION_DEPLOYMENT.md`.

Jobs provide **at-least-once** delivery. Email can duplicate if a worker dies after sending but before acknowledgment. Socket events are live notifications; offline clients must refresh REST state after reconnecting. Manual payments remain accounting entries without provider-settlement verification. These fixes do not require a React rewrite.
