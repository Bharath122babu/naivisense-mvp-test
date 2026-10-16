# Production verification — 17 October 2026 (India time)

**Release status: public synthetic testing only. Production acceptance is incomplete.**
The owner authorized completion without purchases, card verification or paid plans.
No paid service was provisioned. Existing synthetic accounts and provider settings
were preserved when updating the demo.

## Verified application changes

Tested application commit: `38163afb143f56ce3ffe25a520c15ff7451e7161`.

- Function-scoped database dependencies release route connections before the
  middleware's separate audit write. A regression reproduced the original leak.
- Multipart upload handlers run synchronous database/file operations in the
  worker pool. An async compatibility wrapper preserves existing callers.
- Session pages batch child/therapist display-name queries while preserving
  parent note filtering. Twenty-session serialization needs at most two name queries.
- Socket connection limits are configurable for shared clinic networks; per-user
  limits remain enforced. Production JWT/OAuth/field secrets must be distinct.
- Added guarded capacity tooling, off-host-mount validation, isolated restore
  cleanup, retryable alert delivery, and immutable-image API rollback tooling.

## Automated evidence

[Full CI run](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/38919136632)
passed backend/API/dependency audits, Flutter analysis/tests/web compilation,
signed Android compilation, packaging, and Docker recovery checks.

| Database suite | Tests | Failures / errors | Skipped |
| --- | ---: | ---: | ---: |
| PostgreSQL 16 + Redis | 319 | 0 / 0 | 0 |
| PostgreSQL 17 + Redis | 319 | 0 / 0 | 0 |
| SQLite | 319 | 0 / 0 | 13 external cases, covered above |

[Sustained capacity run](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/38919137288)
passed on the same application commit. Environment: fresh localhost PostgreSQL 17,
Redis, two API workers, a two-CPU Linux CI runner, five centres, 50 clinicians and
200 parents. Duration: 606.1 seconds. All 250 authenticated sockets remained
connected and received their correctly scoped Redis-delivered event.

| Operation | Requests | Result | p95 |
| --- | ---: | --- | ---: |
| Reads | 23,996 | All HTTP 200 | 59.4 ms |
| Writes | 1,000 | All HTTP 200 | 79.1 ms |
| 5 MiB uploads | 60 | All HTTP 200 | 237.2 ms |
| Media downloads | 60 | All HTTP 200; content checksums match | 97.2 ms |
| Simulated AI | 160 | 40 successes; 120 expected AI_BUSY rejections | 1,301.4 ms |

Unexpected failures: **zero**. AI provider concurrency never exceeded two leases.
The AI provider was deliberately simulated: this does not measure real Gemini
latency, cost, output quality or availability. Localhost results do not establish
live-host capacity, external network behaviour or failover.

The first sustained run failed with 916 timeouts and socket losses. Its artifacts
remain available in run `38916471564`; the connection/upload/query fixes above
were made before the successful rerun. Thresholds were not weakened.

The container rehearsal passed restricted PostgreSQL runtime-role checks,
encrypted database/media backup and isolated restoration, plus API image
switch/recovery mechanics. It is not evidence of deployed backup timers, an
independent storage destination, or rollback to a previous production release.

## Current public demo and artifacts

- Entry: <https://naivisense-mvp-testing.vercel.app>
- Android test download: <https://naivisense-mvp-testing.vercel.app/apk>
- Backend fixes installed with source rollback copies and a private SQLite backup.
- Record counts preserved: 17 users, 10 children, 301 sessions, 30 assessments.
- All 17 accounts signed in, read their allowed routes, and signed out. Platform
  administrator clinical routes correctly returned HTTP 403.
- All nine parents saw exactly their linked children; session rows remained
  child-scoped and private clinician fields were absent. All 18 cross-child
  detail/filter requests were denied with HTTP 403.
- The downloaded APK matches the signed CI artifact: 48,323,700 bytes;
  SHA-256 `9884ced67e7ee465091995aed249ff75922616b7798db4f495482c9811a1c758`.
  It retains the existing Android test certificate, not the new production key.
- CI source ZIP contents matched every corresponding local source/build file.
  Local credentials, signing keys, databases, uploads and logs are excluded.

The public backend remains a free sleeping Vercel sandbox, one API worker and
SQLite. A sleeping instance was observed and resumed using the app wake endpoint.
The current environment has no production failover and must remain synthetic.

## Requirements still preventing production approval

| Gate | Actual remaining requirement |
| --- | --- |
| Infrastructure | Provision and verify a durable PostgreSQL/Redis/media deployment; current sandbox is testing infrastructure |
| Email | Configure a verified SMTP sender and receive a real recovery email; no SMTP sender exists here |
| Calendar | Register the final callback, complete Google consent, and verify create/update/delete against a disposable real event |
| Operations | Supply independent backup storage and an HTTPS alert receiver, install timers, verify actual delivery/restore and rehearse deployed rollback |
| Device | Connect a physical Android device and complete the documented enrollment, approval, session, feedback, media and interrupted-network walkthrough |
| Security | Rotate provider credentials exposed during testing, back up the private production signing identity independently, configure production Android OAuth and build against the final production origin |

Seven independent application/database/backup secrets and a separate RSA3072
Android production identity were generated in protected `.local/production`.
Gradle's release signing report verified the new certificate. These credentials
are preparation only: they are not deployed, and no production APK is claimed.
No existing field-encryption key was changed.

Google Cloud Console navigation was rejected by a saved browser permission
setting (origin approval not granted). No alternative route was used to bypass
that restriction. Calendar configuration and provider credential rotation remain
unverified. No physical Android device appeared in ADB inventory.

Installation instructions: [operations](PRODUCTION_OPERATIONS.md).
Actual device scenarios: [phone acceptance](PHONE_ACCEPTANCE.md).
