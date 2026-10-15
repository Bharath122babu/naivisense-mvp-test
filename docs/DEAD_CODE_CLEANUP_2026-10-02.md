# Dead-code cleanup results

Date: 2026-10-02

The user authorized removal of the findings in `DEAD_CODE_AUDIT_2026-10-02.md`.

## Changes

- Removed 18 unreachable Dart files (17 implementations and the empty `child_step6.dart` placeholder).
- Removed the empty, unreferenced repository file `new.json`.
- Removed six unused imports, two redundant imports, and 15 unused width-breakpoint variables from retained Dart files. Two more unused variables disappeared with the deleted session-notes sheet: all 25 unused-code diagnostics are resolved.
- Removed 20 unused Python import names from 11 backend modules. Verified startup and backend workflows through the regression suite.
- Removed obsolete `BackgroundTasks` parameters from session create/update/cancel routes and the event helper. Durable event/calendar jobs still run through the existing job system.
- Removed `cached_network_image`, `lottie`, and `connectivity_plus`, plus 15 exclusive transitive dependencies. Existing retained package versions did not change.
- Retained `cupertino_icons`: the release compiler showed that Flutter's Material adaptive widgets still reference its font internally. No direct application import was needed for that dependency to be useful.
- Regenerated platform plugin registrations. Windows/Linux registration files were generated using the installed Flutter SDK generator; process-local desktop flags avoided a Windows symlink permission restriction during web dependency resolution. No Windows settings were changed.
- Removed 11 generated Apple environment/ephemeral files, and updated `tools/package_release.py` and `.dockerignore` to exclude them. Flutter may regenerate them during local builds; source packaging now excludes them consistently.
- Removed 62 Python cache files (911,368 bytes) and 19 obsolete completed-run logs (1,412,400 bytes).

The retained Dart app now contains 326 files and all 326 are reachable from `lib/main.dart`.

## Preserved

- User database, uploads, credentials/configuration, existing roles/routes and active local server.
- Flutter SDK, virtual environment, active/relevant server logs, current verification evidence and served web assets.
- Active widgets, tests, migrations, environment templates, documentation and supported-platform source scaffolding.
- Native CocoaPods lockfiles: regenerate native dependency resolution with CocoaPods on macOS before an Apple release. The existing iOS Podfile.lock is an older resolution snapshot and can still list removed pods until that step runs; it was not hand-edited on Windows.

A local source-only rollback snapshot is stored in `.local/cleanup-source-backup.zip` and is excluded from the release. The historical audit lists pre-cleanup file locations; links to deleted files there are expected.

## Verification

- Backend: **80 passed, 6 skipped**. Skipped tests require PostgreSQL/Redis infrastructure. One existing Starlette/httpx deprecation warning remains.
- Flutter: **697 tests passed**.
- Flutter analyzer: **0 errors, 0 warnings, 30 informational style/deprecation diagnostics**. No unused import/local-variable diagnostics remain.
- Static frontend import and role-route audit: **0 problems**.
- Dependency resolution: completed offline from the existing package cache; removed 18 lockfile packages without upgrading retained versions.
- Release JavaScript web build: **passed**, with no missing icon-font warning.
- Local `/health`, `/ready` and frontend asset requests: **200**. The served `main.dart.js` matches the rebuilt release bytes.
- ZIP integrity/content policy: **passed**. Removed source, private local state and generated Apple build files are excluded. Final archive/checksum evidence is recorded in `.local/cleanup-release-verification.json`.

The web build remains the JavaScript release target. Existing dependencies using `dart:html`/`package:js` still prevent a clean WebAssembly dry-run; this cleanup does not claim WebAssembly or native platform build validation. PostgreSQL/Redis, real SMTP/Google delivery and production deployment gates from `CODE_RELIABILITY_2026-10-02.md` still apply.

## Deliverable

Updated release: `../NaiviSense-v1-working.zip`, with `../NaiviSense-v1-working.sha256`.

Detailed local change manifest: `.local/cleanup-manifest.json`. Verification evidence: `.local/cleanup-analyzer.log`, `.local/cleanup-backend-tests.log`, `.local/cleanup-flutter-tests.log`, `.local/cleanup-pub.log` and `.local/cleanup-web-build.log`.
