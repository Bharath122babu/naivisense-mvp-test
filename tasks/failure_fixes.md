# Failure fixes — 2026-10-05

Scope: fix the confirmed failure review findings before the owner pushes. Do not deploy or push. APK and physical-phone testing follow the push.

- [x] Durable account email retries and obsolete-link suppression.
- [x] Disk-backed bounded uploads, complete appointment pagination, UTC calendar payloads.
- [x] Transactional data-change events and reconnect cache refresh without losing edits.
- [x] Job/storage readiness and encrypted backup/isolated restore tooling with local failure tests.
- [x] Local regression suites, API/schema audits, web build, fresh source archive/checksums.

Evidence: record focused and full backend/Flutter results in docs. PostgreSQL/Redis checks require disposable services; hosting, SMTP/provider delivery, off-host backup scheduling and physical-device tests remain external validation until actually run.

Results: 130 backend tests passed, 6 external-service checks skipped; 702 Flutter tests passed; analysis 0 errors/0 warnings/30 existing infos; API/schema/import audits and JavaScript web build passed. Push workflow now includes mandatory service checks and a Docker backup/restore rehearsal. See docs/FAILURE_FIXES_2026-10-05.md.
