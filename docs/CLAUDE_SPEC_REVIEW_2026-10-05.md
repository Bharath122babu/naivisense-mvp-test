# Claude specification review — 5 October 2026

**Scope correction and newer results:** A-1, A-3 and A-4 are now implemented. See [account access fixes](ACCOUNT_ACCESS_FIXES_2026-10-05.md). The verification below records the earlier stage; it is not the current package result.

Reference: the owner's `NAIVISENSE_FIX_SPEC.md`. Its recommendations are review input, not permission to deploy, send messages, create real accounts, or change the product's scope. The owner asked us to check it before fixing. The current source and a disposable database were inspected before application edits. A source backup is retained locally.

## Evidence before fixes

Synthetic API probes reproduced: past session accepted; future notes complete a session; completed sessions can be cancelled and edited; therapist can rename a child; arbitrary alert status accepted; specialist edit rejected; default centre coordinates are Indore; three task submissions produce one row and three meal submissions produce three rows; therapist verification forbidden; generic diet-draft approval strands the draft; assessment 100/0/0 produces 100/green; six assessment responses grow from 1,029 to 6,174 bytes; ten failed logins block a correct password; one failed delivery job makes readiness fail. Detailed local evidence: `.local/claude-spec-before-20261005.json` (synthetic data only).

## Findings and scope

| Spec items | Review |
|---|---|
| P0-1–4 | Confirmed by code: every write shares four upload slots; server connection cap is 32; general limiter shares clinic IPs; invalidations fan out to the entire centre. |
| P0-5 | Confirmed: hardcoded default coordinates, no centre profile editor or timezone. Existing coordinates must be preserved during migration. |
| P0-6–9 | Confirmed: failed jobs poison readiness, every authenticated GET writes audit, unbounded write dictionaries permit database length failures, plan AI lacks consent and sends the entire medical object. PostgreSQL-specific crashes are not locally reproduced; SQLite does not enforce varchar lengths. |
| P0-10 | Partly confirmed: release uses the debug signing key. Background-location permission is already inside a comment and is not requested. Android SDK/signing credentials are unavailable here. |
| P0-11 | Confirmed: missing release endpoint falls back to localhost on mobile. |
| A-1, A-3 | Originally deferred incorrectly. Owner scope is confirmed; centre approval/ID and invitation onboarding are now implemented in the subsequent account-access change. |
| A-2, A-9 | Phone OTP awaits an SMS provider. MFA remains separate. |
| A-4 | Per-device logout was fixed in this stage. Password change and all-device logout UI are now implemented in the subsequent account-access change. |
| A-5–8 | Existing specialist CRUD, staging hardening, phone normalization and login lockout defects confirmed. Preserve legacy development setup compatibility; production/staging must reject the bypass route. |
| B-1–6 | Existing session lifecycle, availability, timezone, cancellation on deletion, notifications and attendance window issues confirmed. |
| B-7 | Zero-score exclusion reproduced. Fix arithmetic and distinguish missing domains; keep historical assessments unchanged. Clinician sign-off is an external gate, not an automated claim. |
| B-8–9 | Recursive history and unrestricted latest-assessment overwrites confirmed. |
| B-10 | Role permissions are a product policy change. The document's proposed default needs owner/clinical confirmation. |
| B-11–16 | Invented snapshot percentages, recurring-log defects, verification permissions, broken generic plan approval, logged-item deletion and excessive child-field permissions confirmed. |
| B-17–19 | Persistent parent/team notifications missing, payment transitions unrestricted, parent video visibility and pagination defects confirmed. |
| B-20 | Protected relative media cannot be consumed by unauthenticated image/player widgets. Preserve media authorization when fixing; do not expose patient files as public static assets. |
| B-21 | Larger video uploads and compression are capacity/product changes, not proof of a defect in the documented 25 MiB limit. |
| B-22–23 | Video references remain after deletion; client timeout is shorter than the AI request budget. Confirmed. |
| B-24–25 | AI cost quota and durable ingestion are new safeguards. Unbounded synchronous ingestion is an existing availability issue. |
| B-26–28 | Closed chat still accepts messages, history is omitted, calendar disconnect retry handling and settings bounds need fixes. Parent-chat disclosure is a product/privacy decision. |
| C-1 | Legal review, export and erasure workflow require policy decisions. No legal compliance claim is made. |
| C-2 | Socket credentials can expire while idle; reconnection refresh needs verification. |
| C-3–7 | Pagination UI, offline mode, crash reporting, translation and forced-upgrade support are new features. |
| C-8–11 | Metrics, real off-host backup/PITR, staging infrastructure and immutable image rollout are operational work. No hosting has been authorized. |
| C-12 | CI already checks Flutter and backup restore. A publishable web artifact may extend it; do not replace working checks. |
| C-13–19 | Dedicated workers, key rotation, session-version redesign, malware scanning, provider approvals and billing are separate feature/operational work. Restricting arbitrary child photo URLs is an applicable privacy/security fix. |

## Verification limits

The document's PostgreSQL result is Claude's supplied report, not independently verified here. PostgreSQL, Redis, Docker, Android SDK and a connected phone are unavailable locally. A 300-socket staging load test, signed Android build, clinical sign-off, real mail/Google delivery, penetration test and legal review remain external gates. Local passing tests must not be described as public-launch approval.

## Implemented after verification

- Separate bounded multipart admission (16 spools per process) from ordinary JSON writes; verify upload credentials before reading the body, apply body deadlines, remove the 32-connection server cap, and rate-limit authenticated accounts separately. The production template uses two API workers. Storage readiness reserves space across all configured workers. Proxy header/body timeouts follow the [Caddy documentation](https://caddyserver.com/docs/caddyfile/options). Capacity still needs the actual staging load test.
- Send child-scoped cache invalidations to the head, relevant specialists, owning parent and assigned therapists. Coalesce client bursts and renew socket credentials through the existing HTTP refresh path.
- Add an access-controlled centre profile editor, configured coordinates/radius and timezone. Fresh centres have no fabricated location. Persist daily log dates, prevent repeated daily/weekly completions and keep earlier periods when undoing, and reject progress before a plan starts or after it ends. The parent Today screen uses the centre date rather than old completion history; progress readers consume subsequent pages.
- Enforce session lifecycle, past scheduling, configured availability, local-day queries and attendance/Meet windows. Cancel future sessions when a child or staff member is deleted; record parent notifications and queued mail for session changes.
- Include measured zero assessment scores, distinguish unassessed domains, bound history snapshots, and restrict latest-assessment edits to the author within seven days with an audit entry. Existing historical scores are preserved. User-facing labels say Overall score; the old API field remains compatible. A dry-run recomputation report is available for clinical review.
- Calculate child progress from actual session/log records. Permit assigned therapists to verify logs, use the dedicated plan approval flow, preserve plan authors, and reject removal of logged items. Correct child-edit and payment permissions, payment status transitions, specialist CRUD and parent video visibility. Delete linked video references together.
- Bound existing write fields/enums and settings before database writes. Apply explicit guardian consent to all production/staging child-context AI paths, minimize context, measure actual token/latency metadata, preserve AI request idempotency and extend client timeouts. Bound synchronous RAG ingestion by size and elapsed time. Reject closed chats and include bounded recent chat history. Recover Google disconnection without retrying permanent credential errors.
- Normalize phones with a migration collision check; separate failed-login budgets by account/IP, leave successful logins out of failure counters, implement per-device logout and explicit logout-all. Apply production protections to staging and reject unknown environment names. Legacy account-setup endpoints remain development/test-only for compatibility.
- Issue signed, one-hour protected-media links from authorized responses; retain authenticated unsigned access and existing file-association checks. Images use absolute signed URLs. Video taps refresh the capability then open the device browser/player; in-app playback and physical-device behavior have not been verified. New child photos must be centre-owned local uploads.
- Keep failed delivery counts visible and alert on changes without declaring the entire API unready for a terminal failed job. Stalled pending work/dead workers remain unhealthy. Move job/rate cleanup into maintenance and provide a dry-run audit-retention tool for the database owner.
- Require explicit HTTPS endpoints for a mobile release and private release signing configuration instead of the debug key. Signing setup follows the [Flutter Android release guide](https://docs.flutter.dev/deployment/android). The share archive excludes signing keys and machine-specific signing properties. An APK has not been built.

Migration `0005_spec_fixes` preserves existing centre coordinates, normalizes phones, backfills log dates in each centre timezone, removes duplicate same-day logs and their verification rows, bounds old assessment snapshots, repairs approved drafts with no plan, and copies legacy availability to canonical timing rows. Invalid/colliding legacy phones stop migration and report account IDs for repair. Back up the database before applying it: duplicate cleanup and snapshot trimming cannot be undone by downgrade. Automatic local SQLite upgrades use this migration; PostgreSQL must be migrated explicitly by its owner.

## Feature scope at the earlier review stage

The reviewed document also proposes platform approval, SMS/OTP, invitations/MFA, password management, different assessment-role policy, offline mode, expanded pagination screens, translations, crash reporting, mandatory updates, bigger/compressed uploads, AI cost quotas, background RAG ingestion, archived plan-item editing, legal export/erasure, worker isolation and deployment integrations. These were not inferred as instructions to expand the product or launch it. Cancellation reasons, parent-chat disclosure and specialist filtering screens are also still product follow-ups. Existing capacity safeguards are not evidence of the proposed 300-user target.

## Final local verification

- Flutter: **706 tests passed**.
- Analysis: **0 errors, 0 warnings**, 50 informational style/deprecation diagnostics. Informational diagnostics remain; they are not reported as errors or hidden from reviewers.
- Flutter JavaScript web release: **built successfully**, with a source fingerprint and compiled checksum checked before packaging. WebAssembly dry-run warnings remain; this package uses the verified JavaScript build.
- Contract audit: **147 backend routes, 111 frontend calls, 0 unmatched**. Schema audit: **38 tables, no missing ORM/migration columns**. Python source compilation passed.
- Backend: **168 tests passed**, including the incremental migration and 37 new regression cases; **6 PostgreSQL/Redis-dependent checks skipped**. Three dependency deprecation warnings remain. The skipped checks are not passes.

The archive contains source, regression tests, migration, guides, production templates and the current compiled web app. It excludes local databases, patient uploads, .env credentials, private signing material, caches and local runtimes. No hosting, push, deployment or APK build performed.

