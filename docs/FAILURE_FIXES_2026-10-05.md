# Failure fixes before push — 2026-10-05

These changes address the confirmed review findings. No application was deployed or pushed. Android building and physical-phone testing follow the owner's push.

## Changes

- Account verification and password recovery now commit encrypted email jobs alongside their single-use tokens. Provider failures retry with backoff and safe error logs; expired, replaced, used or deleted-account links are suppressed. Account emails take priority over general refresh events. Production refuses a disabled job worker.
- Upcoming sessions use stable pagination and continuation headers instead of a fixed 20-record cutoff. Existing client repositories already follow these headers. Calendar inserts and updates consistently emit explicit UTC offsets, including SQLite-reloaded dates.
- Request validation spools bodies to disk, replays 64 KiB chunks and cleans up after success, rejection, disconnect or cancellation. The spool lives on the upload volume, outside the production container's small `/tmp`. Concurrent requests are bounded; JSON has a separate 1 MiB budget and body delivery has an overall deadline. Oversized requests cannot reach business handlers.
- Data writes and their refresh events share a database transaction. ORM and bulk updates are covered; events contain no patient details and go only to active accounts in the affected center. One pending latest-state event per account bounds the backlog. Client reads refresh after changes and every reconnect, including recovery from an initial handshake failure. Reconnects continue after long outages, account-generation guards reject old callbacks, and active edit/upload state survives remote refreshes.
- Readiness detects a dead background worker, failed/stalled delivery jobs, unavailable upload storage and low free disk space, alongside the existing database, migration and Redis checks. Existing job-management tooling supports retrying repaired failures.
- Added streaming encrypted backups of PostgreSQL, media and the field-encryption key. The manifest and component ciphertext authenticate before a restore. Restore drills require a fresh isolated Docker project and empty media volume, reject unsafe archive paths, verify restricted database roles, and start no restored API, worker or public proxy. Wrong-key and interrupted-backup checks are covered.
- Added daily backup/restore and one-minute readiness/backup monitoring templates. Alerts contain only operational status, send on state changes and retry a failed alert destination. These templates require operator configuration; they are not installed or enabled on this computer.
- Release packaging verifies a source/build receipt, excludes credentials, runtime state and encrypted backups, writes the ZIP atomically and refreshes both checksum files automatically.
- The push workflow now rejects missing or skipped required PostgreSQL/Redis checks. A separate Docker rehearsal verifies production startup, restricted roles and recovery of synthetic database records, protected media and an encrypted credential.

## Verification

Local evidence is recorded under `.local/` (excluded from the release):

- Backend full suite: **130 passed, 6 skipped**. The skipped cases require real PostgreSQL and Redis.
- Flutter full suite: **702 passed**.
- Flutter analysis: **0 errors, 0 warnings**, 30 existing informational diagnostics.
- Release web build: **passed**, with the existing JavaScript-interoperability WASM dry-run notices; the JavaScript app builds successfully.
- API contracts: **143 routes, 0 unmatched frontend calls**. Schema: **38 ORM/migration tables matched**. Frontend import/package audit: **0 problems**.
- Public OSV package queries: **40 locked Python packages and 124 hosted Dart packages, 0 packages with reported vulnerabilities**. A vulnerability database result is not a general security guarantee.
- Compose/workflow YAML and Python compilation: passed.

## Remaining real-environment checks

This computer has no Docker, PostgreSQL, Redis or Android SDK. The real-service concurrency and Docker restore rehearsal must pass in the push workflow before production readiness is accepted. Actual SMTP inbox delivery, Google Calendar/Meet, HTTPS, off-host mount verification, timer installation and operator alert delivery need the configured hosting environment.

The Android project currently signs release builds with the development key. Use a debug APK for initial phone testing, with a reachable development backend. Configure proper release signing and an HTTPS backend before distributing a production APK. A physical phone cannot reach the PC backend through `localhost`.

See [OPERATIONS_RECOVERY.md](OPERATIONS_RECOVERY.md) for backup and monitor setup. Build the web release with `python tools/build_web.py`, then package with `python tools/package_release.py`.
