# Shared fixed build — routine review

Extract the ZIP and open the `NaiviSense-final` folder. It contains the Flutter app, backend, tests, deployment templates and the compiled web app. Local databases, uploads, credentials, development runtimes and backup archives are excluded.

For a local web demonstration, follow `README.md` and `start_prebuilt_local.bat` (Windows) or the documented Python launcher. Python is required; the prebuilt path does not require Flutter. Use synthetic accounts and data for testing. Read the migration notes in the Claude review before upgrading an existing database, and back it up first. This package has not been publicly deployed and does not contain an APK.

## Review focus

Read `docs/ACCOUNT_ACCESS_FIXES_2026-10-05.md` first, then `docs/ROUTINE_BUG_FIXES_2026-10-03.md`, `docs/FAILURE_FIXES_2026-10-05.md` `docs/CLAUDE_SPEC_REVIEW_2026-10-05.md` and `docs/OPERATIONS_RECOVERY.md`. Check scheduling/timezones, appointment pagination, account-email retries, reconnect/account switching, upload limits, transaction-safe refresh events, and backup/restore isolation.

Last local results: 179 backend tests passed, 10 PostgreSQL/Redis checks skipped; 715 Flutter tests passed; analysis reported no errors or warnings and 77 informational style/deprecation diagnostics. A short local probe connected 300 authenticated sockets and kept login responsive with 16 stalled uploads; sustained PostgreSQL/Redis staging load remains pending. The current JavaScript web build and API/schema/import audits passed.

After installing dependencies into a Python virtual environment and Flutter:

```sh
cd backend
python -m pip install -r requirements.lock pytest
python -m pytest -q
python scripts/audit_routes.py
python scripts/audit_schema.py
cd ../naivisense
flutter pub get --enforce-lockfile
flutter analyze --no-fatal-infos
flutter test --no-pub
cd ..
python tools/build_web.py
```

The push workflow supplies disposable PostgreSQL/Redis and a Docker backup/restore rehearsal. Skipped local service tests must not be reported as passes. Real inbox delivery, Google integration, hosted HTTPS, off-host backup scheduling and physical-phone testing remain to be verified in their actual environments.

## Prompt for Claude

Review this NaiviSense project for remaining reproducible bugs and regressions. Read ACCOUNT_ACCESS_FIXES_2026-10-05.md first, then the earlier dated reports and operations guide. A-1, A-3 and A-4 are required and implemented; phone OTP is deferred. Run strict PostgreSQL/Redis checks and the seeded 0004→0005→0006 migration tests on a disposable synthetic database ending in _test. Both main.py version checks use CURRENT_REVISION=0006_centre_approval. Check approval, invitation/password workflows, authenticated in-app video playback and 150 MiB uploads. Review the short local load probe separately from sustained staging load. Check the affected user journeys and authorization boundaries, run the relevant tests, and report each finding with severity, reproduction steps and exact file/line evidence. Distinguish proven bugs from configuration gaps and unverified integrations. Preserve the existing fixes and user changes. Do not deploy, push, send messages or access real patient data. Do not claim PostgreSQL, Redis, SMTP, Docker restore or phone tests passed unless you actually ran them.
