# External review: claim verification and corrections

Reviewed against `f0de6c9` on `cache/resource-coordination`, after the October 18
architecture corrections. The supplied review is evidence to investigate; its
suggested patches are not assumed correct. This work changes source, not the
running public deployment or installed APK.

## Claim-by-claim decision

| # | Claim | Finding and implemented correction |
|---|---|---|
| 1 | Environment defaults are evaluated at import time | **Confirmed.** Dataclass defaults contained environment calls. Every environment-derived Settings field now uses a factory, so a new Settings instance or cleared settings cache sees current values. Tests change string, URL, numeric and boolean values after import. Existing imported module singletons and database engines still require a process restart to reconfigure a running service. |
| 2 | Missing evidence/registration-document download paths and dead video branch | **Confirmed.** Added authenticated evidence downloads with centre and child-assignment authorization. A centre head can fetch its own registration document, including while approval is pending; platform administrators can review centre registration documents without clinical access. Parents cannot fetch registration documents. Removed the unreachable signed-video branch. Retained CachedMediaResponse, reader pins and rollback before file/cloud I/O; the review's bare FileResponse replacement would discard those protections. Evidence remains authenticated; no new anonymous evidence capabilities were introduced. |
| 3 | Early security/body-limit errors lose CORS headers | **Confirmed.** CORS now wraps hardening/admission and the streaming body limiter. Tests cover readable 403/413/429 errors from an allowed origin, chunked-body 413, and no CORS access for an untrusted origin. |
| 4 | seed_demo uses a pending centre as if active | **Confirmed.** The loopback-only demo script uses the existing development-only centre enrollment route, then signs in. It also completes the real mandatory temporary-password change for each staff/parent account and saves the resulting credentials. No production approval bypass was added. A route-backed test runs the entire script and verifies all six final account logins. |
| 5 | Chat loads all clinical child data and matches inaccessible names | **Confirmed.** Candidate lookup now selects only accessible child IDs/names through child_scope. Inaccessible names cannot cause multi-child/ambiguity errors or switch the selected context. Explicitly requesting an unassigned child still fails. Existing named-child switching and history-clearing tests remain. The model still receives an authoritative selected-child name and the instruction to ask the clinician to open another child rather than attributing this child's facts to it. |
| 6 | Legacy insights has no AiCall usage record | **Confirmed.** A validated successful answer now atomically records actor/child/model, tokens and latency through the existing idempotent commit path. Patient observations and prompt/output bodies are omitted from telemetry. ProviderGuard and connection release/revalidation are preserved. |
| 7 | Direct Calendar APIs create duplicates and leave stale linkage | **Confirmed.** Meet uses the existing deterministic, version-aware outbox reconciliation and returns an already-synced link on retry. Direct deletion clears linkage/provider/timestamp, disables sync and advances the version. Old queued work cannot re-enable a disabled session. Explicit recreation and sync-upcoming use the existing calendar-intent helper, including generation-specific IDs after deletion. Provider calls run without a held database transaction; actor/access/connection/version checks precede committing the result. Tests use controlled provider responses, not a live Google account. |
| 8 | Settings null causes IntegrityError; payment code/filter issue | **Partly correct.** Null was accepted as JSON null (HTTP 200), not necessarily a SQL NOT NULL error. Objects are not the only valid existing setting values. Top-level null now receives 422 while valid arrays/scalars/objects remain supported and the 50 KiB bound remains. Removed the unreachable therapist payment branch and validated a centre head's parentId filter against the same-centre parent role. Existing queries already filtered payments by centre, so the missing validation did not expose another centre's rows. |
| 9 | Local/Compose dependencies drift; duplicate SQLite upgrade | **Dependency drift confirmed; startup claim needs context.** Local pip installation and its digest, plus backend/Dockerfile, now use requirements.lock, matching CI/production. Only an existing SQLite database ran both upgrade checks; fresh metadata databases hit the final check only, which was a no-op. Removed that redundant final check while preserving the necessary pre-metadata migration of existing SQLite databases. PostgreSQL still requires explicit Alembic migrations. |

## Architecture description caveats

- The Flutter manifest is `1.0.4+11`; this does not identify the source revision
  inside an older installed APK or source ZIP.
- Redis support is implemented and integration-tested; this is not evidence
  that the live Redis consent/configuration is complete.
- Gemini model names are configured defaults, not proof of live provider access,
  available models or clinically reliable output.
- `verify_staging_capacity.py` offers explicit 50/250-user test workloads. Those
  are test scenarios, not an application account/concurrency cap or proof of
  sustained production capacity.
- Clinical revisions added in the preceding increment are an important part of
  the current architecture and were absent from the supplied overview.

## Validation

- Added `backend/tests/test_review_claims.py` for post-import environment changes,
  CORS error paths, document/evidence access, scoped names, insight usage,
  JSON settings, payment-filter validation, complete demo onboarding and Calendar
  retry/delete/recreate behavior.
- Extended existing approval-document tests to cover authenticated pending-head
  and platform-administrator reads.
- Updated the older named-child test: an inaccessible name must not reveal
  assignment through an error, but a direct unassigned child ID must be denied.
- Route/schema audits: 117 frontend calls, 190 API routes, zero unmatched calls;
  47 ORM/migration tables, vector dimension 768. No schema migration required.
- Local complete backend run: **374 passed, 16 skipped** (390 collected).
  The skipped cases require disposable PostgreSQL/Redis infrastructure; they
  are not counted as passing integration checks.
- Focused architecture/AI/Calendar checks: 49 passed; final review/document-access
  subset: 22 passed.
- Final application source: `97ac8a8b4f0544572036aba774888a55bb8daf08`.
- [Full branch CI](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/39241343683)
  passed: PostgreSQL 16/17/18 with real Redis each ran **390 tests, zero
  failures/errors/skips**, verified from their downloaded JUnit XML reports.
  Backend/dependency/API/schema checks, Flutter analysis/tests/web release,
  signed Android build, encrypted container backup/restore and APK/source ZIP
  verification/packaging all passed. Tagged release delivery was correctly
  skipped for this feature branch; no deployment was performed.
- [PR CI](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/39241347483)
  also passed on that application-source commit. The subsequent verification
  receipt changes only this report and tasks/todo.md; application code is unchanged.

Reference: Python documents default_factory as a zero-argument callable invoked
when a field default is needed:
https://docs.python.org/3/library/dataclasses.html#dataclasses.field

The installed DevRelay skill's community searches were attempted, but its
connector returned "Not connected to MLH". No community-source claims are made.

Live Calendar consent/events, physical APK acceptance and production readiness
remain separate verification; this patch does not claim them complete.
