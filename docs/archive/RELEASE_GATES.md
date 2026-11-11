# NaiviSense — Final integration evidence and release gates

This file accompanies the Flutter-free React Native/Expo + FastAPI source. It is an engineering evidence record, not a production certificate.

## Iteration 16 — backend service and migration cleanup

- Removed Flutter web hosting from `backend/app/main.py` and its unused configuration keys.
- Preserved FastAPI's actual API routers, auth, validation, database models, migrations and real clinical endpoints.
- Made `redis` an optional Python import **only when Redis is not configured**, permitting SQLite development smoke. Redis-backed rate limiting now explicitly fails closed when its configured driver is unavailable.
- Ran FastAPI's real ASGI process using disposable SQLite, exercised health, readiness, anonymous access and invalid login.

## Iteration 17 — mobile/client/backend integration

- Added a user-visible server-readiness check in the sign-in screen, plus regression tests that verify that check never sends credentials. Added a repeatable real HTTP smoke that uses the compiled React Native TypeScript `ApiClient`, **not** a fake backend client.
- Verified synthetic test-account login, secure bearer `/auth/me`, and logout against the real FastAPI server.
- Added Docker Compose development services for PostgreSQL, Redis, migration and API, private credentials generation, and Windows/Unix launch commands. Docker itself was **not available** to execute this Compose stack in the audit environment.

## Iteration 18 — Flutter removal and final static audit

- Removed Flutter/Dart application source, Flutter build scripts, Flutter web hosting and Flutter-only tests from the clean distribution. Kept audit metadata with source-to-target pointers for traceability.
- Re-ran the **73/73 isolated TypeScript contract tests**, static navigation checks and method/path audit.
- Performed a second disposable end-to-end HTTP integration after Flutter-web hosting was removed.
- Verified zero `.dart`, `pubspec.yaml`, `pubspec.lock` or Flutter bundle files in the release tree.
- Selected backend pytest regressions: **6/6 passed**. Broader backend tests were attempted, but the run exceeded the allotted execution window; it is not counted as a pass.

## Release gates

| Gate | Result |
|---|---|
| Backend API import and route registry | **PASS** (FastAPI registration / source) |
| Real development HTTP `/health` and `/ready` | **PASS** (disposable SQLite, workers off) |
| Real development auth negative + bearer login/me/logout | **PASS** |
| Native TypeScript API isolated contract tests | **PASS 73/73** |
| Static Expo imports/navigation/API route scan | **PASS** |
| Literal backend method/path matches | **105 PASS**, 12 dynamic call sites need runtime verification |
| Selected backend Python tests | **6 PASS** |
| Dart/Flutter application present in deliverable | **NO** |
| Full Expo dependency install and `tsc --noEmit` | **BLOCKED**: npm registry unavailable in audit environment |
| Android APK/AAB compiled and launched | **NOT TESTED** |
| iOS IPA compiled and launched | **NOT TESTED** |
| PostgreSQL + Redis Compose services running here | **BLOCKED**: Docker unavailable |
| Production DB migrations/RLS and multi-role HTTP test | **NOT TESTED** |
| All feature workflows parity-verified | **NO**: prior parity ledger has 57 in progress, 89 not started, none device-certified |
| Native permissions/video/notifications, offline and crash recovery | **NOT VERIFIED** |
| Production deployment and signed app release | **NO-GO** |

No user credentials, secrets, patient files or real clinical data are included. This distribution is **development-integrated source, not a verified production app**.
