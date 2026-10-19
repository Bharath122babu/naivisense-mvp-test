# Code reliability release

User authorized all eight remaining code gaps. Preserve current roles, routes and Flutter workflows.

- [x] Media linkage and recoverable files/calendar; durable leased jobs and migration 0004.
- [x] Idempotent creates with encrypted atomic results, actor isolation and persistent client retry identity.
- [x] Typed enrollment/payment/session/notes contracts, bounded JSON, paginated lists and batched serialization.
- [x] Shared Redis realtime broker/database rate limits and nonblocking socket authentication.
- [x] Separate PostgreSQL/Redis CI and concurrency tests; local suites, build, audits, live CRUD and server restart verified.

Local results: 80 backend tests passed, 6 external integration tests skipped; 697 Flutter tests passed; analyzer 0 errors; release web build passed. Dependency audits report 0 vulnerabilities. Live 4 GET/3 POST/3 DELETE journeys passed, and the served client matches the compiled build.

Remaining production gates: execute PostgreSQL/Redis CI and two-worker staging; validate real SMTP/Google delivery, HTTPS deployment, backup restore and operating alerts. See `docs/CODE_RELIABILITY_2026-10-02.md`.

Acceptance: tests exercise failures/restarts/repeated requests and preserve security boundaries. PostgreSQL/Redis runtime verification must be distinguished from local SQLite evidence.
Files: backend models, routers, services, middleware, Alembic/scripts/tests/CI/deployment; Flutter API service and direct repositories/models where compatibility requires changes.

## Authorized dead-code cleanup

- [x] Remove audited orphan files, unused imports/locals/dependencies, obsolete BackgroundTasks plumbing, and generated Apple release clutter.
- [x] Verify frontend/backend, regenerate web build and ZIP/checksum, record cleanup results.

Cleanup results: 18 orphan Dart files and the empty repository JSON removed; all 25 unused Dart diagnostics and 20 unused Python imports resolved; three direct plus 15 exclusive transitive packages removed. Cupertino icon font retained after build evidence. Flutter 697 passed; backend 80 passed/6 external skipped; analyzer 0 errors/0 warnings/30 info; release web, served asset and ZIP policy/integrity passed. See `docs/DEAD_CODE_CLEANUP_2026-10-02.md`.

Acceptance: current roles/routes still work; user data and active tooling remain; release excludes local state and generated Apple environment files. Verification: Flutter pub get/analyze/test/build, backend pytest, static imports, archive inventory and local health.

## Essential failure logging

- [x] Add bounded LOG-DATETIME server files, sanitized failure details/custom codes, console-only frontend diagnostics and simple UI fallbacks.
- [x] Verify privacy, retention, concurrent writers, startup/deployment failures and frontend diagnostics; rebuild/restart.
- [x] Regenerate and verify release ZIP/checksum with logging changes.

Files: backend log keeper/errors/main/jobs/serve/migration, local/deployment tools, Docker logging/storage, Flutter console diagnostics/main/error handler, targeted tests and logging documentation. Routine user network/auth/validation events must not become persistent server logs.

Verification: 87 backend tests passed, 6 external integration tests skipped; 699 Flutter tests passed; analyzer 0 errors/0 warnings/30 existing info; release web build passed. Repeated clock/collision and retention regression fixed. Real isolated startup/migration/subprocess deployment failures produced safe codes; Compose YAML/logging limits validated. Local restart created a distinct timestamped log, health/readiness and served-build checks passed, routine 401 did not grow the log. Docker and external production gates remain pending. See `docs/LOGGING_2026-10-02.md`.

Release: 933 archive entries passed CRC, uniqueness, source-byte comparison and secret/runtime-log exclusion checks. SHA-256 sidecar regenerated.

## Child-aware AI MVP — 2026-10-08

- [x] Implement name-first child binding, scoped parent context, separate clinician chat and fresh database retrieval.
- [x] Verify private-note exclusion, current ownership/assignment, published plans, guidance audience, valid bounded context and failed-send retry.
- [x] Verify 208 backend and 754 Flutter tests; publish matching web build and signed APK version code 3 to the existing test host.
- [ ] Complete live provider acceptance: supplied screenshot key returned HTTP 401 twice; replacement private credential required.
- [ ] Import the user's actual SDG dataset after validation; template prepared, existing test records preserved.
- [ ] Real-phone and external PostgreSQL/Redis acceptance checks remain pending.

## Synthetic dataset and live Gemini MVP (8 October 2026)

- [x] Validate supplied seed and import into an empty staged database; preserve original assessments and mark generated history.
- [x] Back up and replace isolated test database; verify all 17 logins, ten child graph/assessment records and cross-family denial.
- [x] Configure Gemini through private .env; verify generation, embedding and real role-scoped chat replies.
- [x] Implement full-name clinical switching with assignment checks and previous-child history reset.
- [x] Verify backend 211 passed/10 external skipped; Flutter 755 passed, focused chat/progress ten passed; analyzer zero errors/warnings.
- [x] Rebuild/publish web and APK version 4; verify APK signature, public checksum and credential exclusion.
- [ ] Physical phone acceptance by the team; disposable PostgreSQL/Redis integration checks remain pending.

## Google Calendar MVP (8 October 2026)

- [x] Create and privately configure same-project Web OAuth client; verify Calendar API enabled, scope declaration and approved test account.
- [x] Add one-use authorization state, encrypted offline connection, permission checks and disconnect.
- [x] Add centre-head connection controls and explicit durable sync of upcoming online sessions; refresh after browser authorization.
- [x] Verify 215 backend / 758 Flutter tests and analyzer without errors or warnings; ten external integration checks remain skipped.
- [ ] Verify real Google consent and create/update/delete a disposable event with no attendees.
- [x] Publish rebuilt web and signed APK version 5; verify signature, compiled host and public download checksum. Physical phone acceptance remains with the team.
- [x] Package current source ZIP; CRC, source-byte comparison and private-credential exclusion passed.

## Branding and SDG multi-audit (8 October 2026)

- [x] Replace placeholder brand letters with the supplied logo across login and role navigation; verify mobile login and drawer in the live browser.
- [x] Audit live SDG profiles, graphs, plans, role-scoped AI retrieval and calendar/session consistency; fix demonstrated weekday and approval-count errors. 192 live requests passed; 222 backend/758 Flutter tests and contract/schema/import audits passed.
- [x] Run affected regression checks and full suites, publish matching web/APK version 6 and verify the updated source ZIP: CRC, source-byte comparison and private-credential exclusion passed.

Acceptance: actual logo renders; all ten children retrieve their imported records without cross-family leakage; booking weekdays match SDG and app schedules; Calendar consent remains separate from configuration and mocked tests.

## Free public cloud MVP — 8 October 2026

- [x] Deploy the full backend on an existing Vercel Hobby account without a card or paid upgrade; privately copy the SDG snapshot and provider/encryption settings.
- [x] Verify 192 public API checks, 17 logins, ten children, real Gemini, automatic stop/resume, restored readiness and authenticated WebSocket.
- [x] Build and remotely publish signed `NaiviSense.apk` version 7 with stable cloud endpoints and foreground wake-up; verify matching signing key, remote hash and ARM32/ARM64 packaging.
- [x] Verify 26 affected Flutter regressions and analyzer with no errors/warnings.
- [ ] Physical-phone and visual web acceptance: browser permission denied the visual check in this turn.
- [ ] Register the new Google OAuth callback and complete Calendar consent/event acceptance; Google Cloud browser access was denied. Cloud Calendar connection paused until registration.

See `docs/PUBLIC_MVP_HOST_2026-10-08.md` for URLs, evidence and free-host limits.

## Production gates — 17 October 2026

- [x] Fix demonstrated database connection starvation, blocking uploads and session name-query amplification; verify focused regressions and full CI.
- [x] Run PostgreSQL 16/17 plus Redis: 319 tests each, no failures or skips; pass Flutter/web/Android and Docker recovery/package checks.
- [x] Pass 606-second, 250-user, two-worker PostgreSQL/Redis workload with zero unexpected failures; retain the earlier failed run evidence.
- [x] Prepare independent production secrets/signing and verify Gradle release certificate; preserve existing demo identity/data.
- [x] Apply verified backend fixes to public synthetic demo; verify 17 logins, all nine parents' scope and 18 cross-child denials; publish checksum-verified CI test APK.
- [ ] Complete actual durable production deployment, real SMTP/Calendar, off-host scheduled backup/alerts/deployed rollback, physical-phone acceptance and provider credential rotation.

Current evidence and limits: `docs/PRODUCTION_VERIFICATION_2026-10-17.md`.
No production acceptance claimed; no purchases authorized or made.

## Managed PostgreSQL/Redis integration — 17 October 2026

- [x] Provision owned free Neon database and verify certificate-checked connectivity.
- [x] Rehearse SQLite snapshot copy: 45 tables / 7,347 rows; verify all 17 API logins and parent scope.
- [x] Configure and verify restricted runtime role; fix managed-owner privilege compatibility.
- [x] Add fail-closed database profile, cloud URL normalization and SMTP certificate verification.
- [x] Activate restricted managed PostgreSQL on the public app; rotate JWT/OAuth-state signing and disable SQLite fallback.
- [x] Activate private Blob media; verify actual upload/cache-loss/range/access/delete behaviour.
- [x] Save/resume the updated VM; recheck all 17 public accounts, nine parent scopes and 18 cross-child denials.
- [x] Prepare separate read-only backup credentials and an encrypted scheduled backup/isolated PostgreSQL 18 restore workflow.
- [x] Pass actual managed backup and isolated restore: 46 tables / 7,637 rows plus a real temporary uploaded object; authenticate the downloaded encrypted artifact and remove the fixture.
- [x] Verify private GitHub backup-incident opening/recovery closure; fix eventually consistent issue lookup.
- [x] Prevent cloud config loss from reopening old SQLite or falling back to local-only media; verify the deployed launcher after snapshot/resume.
- [ ] Complete actual Upstash consent; verify Redis TLS/pubsub/readiness (saved browser origin policy blocks sign-in).
- [ ] Verify real email, on-call alert delivery, always-available app hosting and deployed rollback; owner supplies Calendar access and performs physical-phone acceptance.

Evidence and explicit service dependencies: `docs/MANAGED_DATA_DEPLOYMENT_2026-10-17.md`.

## Final caching and resource protection plan — 17 October 2026

Specification: `docs/CACHE_AND_RESOURCE_PROTECTION_PLAN_2026-10-17.md`.
Objective: targeted fresh reads, bounded PostgreSQL/media work, shared admission
without reset/bypass, and a verified free-plan budget. Implementation is in progress.

- [x] Recheck current source, reproduce duplicate media fills and verify focused access/realtime tests; consolidate the final specification.
- [ ] Establish policy/metrics and regressions; replace broad refreshes with resource revisions, freshness fallback, read deduplication and paging.
  - [x] Transactional resource revisions/outbox, 63 scoped read providers, foreground/reconnect recovery and account-safe in-flight GET combining; full Flutter and PostgreSQL 16/17/18 + Redis checks passed on the first candidate.
  - [ ] Explicit paging/search interfaces and hosted workload telemetry. Preserve complete existing lists until the UI contract is ready.
- [ ] Bound deployment-wide database admission/pools/timeouts and release connections around external calls.
  - [x] Implement bounded per-worker request admission/write headroom, summed pool budgets, finite pool waits and transaction-local statement/lock timeouts.
  - [x] Split video/photo/document upload validation around cloud I/O and recheck access; release read connections before media downloads.
  - [ ] Split remaining AI/RAG/Calendar/mail phases; idle-transaction termination remains opt-in until those paths are safe. Reverify final candidate after this guard change.
- [ ] Add safe media miss combining, bounded local eviction and verified upstream ranges.
- [ ] Implement shared token buckets, security/daily budgets and fair bounded jobs; validate owned Redis consent/quota before an explicit backend-mode cutover.
- [ ] Stage versioned public CDN delivery and verify privacy/old-client compatibility.
- [ ] Pass PostgreSQL/Redis/Flutter/mixed outage and capacity gates, then update matching Git, ZIP and signed test APK.

## Approved architecture corrections — 18 October 2026

- [x] Goal/review edit conflicts, encrypted clinical revisions/access audits and provider transaction boundaries verified.
- [x] Scoped session paging/navigation, durable daily quota, independent delivery lanes and bounded media cache verified.
- [x] Verified source pushed; PostgreSQL 16/17/18 + Redis (377 each), Flutter, signed Android, recovery and packaging CI passed.

See docs/RELIABILITY_IMPLEMENTATION_2026-10-18.md. Multi-centre/caregiver redesign is deferred; live deployment is separate.

## External review verification — 19 October 2026

- [x] Check each supplied claim against current source and reproduce relevant failures.
- [x] Fix settings reloads, media authorization/CORS, demo onboarding, scoped AI names/usage, Calendar linkage, settings/payment validation and locked local dependencies.
- [x] Preserve clinical edit/history, media cache and external-provider transaction protections.
- [x] Complete backend tests (374 passed, 16 infrastructure-dependent skips), route/schema audits and focused regressions.
- [x] Verify source `97ac8a8` in complete CI: PostgreSQL 16/17/18 + Redis (390 each, no skips), Flutter, signed Android, recovery and APK/source packaging passed. Live deployment remains separate.

Evidence: docs/EXTERNAL_REVIEW_VALIDATION_2026-10-19.md.

## CI and production-delivery corrections — 20 October 2026

- [x] Add an exact-commit merge/deployment verifier and stable fail-closed CI quality gate.
- [x] Make reusable capacity smoke/acceptance workloads mandatory before release packaging.
- [x] Pin workflow actions, validate workflow expressions and enable action-update PRs.
- [x] Separate production/MVP signing and endpoint profiles; configure the retained production signing key privately in GitHub.
- [x] Add verified source transfer, locked Docker promotion, encrypted pre-switch backup, exact release health checks and same-schema rollback.
- [ ] Complete full CI including real Docker promotion/rollback and the sustained capacity gate.
- [ ] Activate delivery on a real durable production host and final origin; the current sleeping MVP remains a test host. GitHub server-side merge enforcement remains unavailable on the existing private/free plan.

Design, evidence and external requirements: docs/CI_DELIVERY_2026-10-20.md.
