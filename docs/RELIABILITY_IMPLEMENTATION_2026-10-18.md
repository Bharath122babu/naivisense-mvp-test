# Approved reliability implementation

Scope: implement the architecture review's corrective work and push to the existing `cache/resource-coordination` branch/PR. Preserve the existing product and defer multi-centre/multi-caregiver schema redesign. No deployment or main-branch merge is included.

1. Protect goal/review edits with record versions and conflict responses; add encrypted clinical change history and broaden private access auditing.
2. Split AI/RAG, Calendar and mail provider phases from database transactions; revalidate identity, child access and relevant state before publishing results.
3. Expose typed session pages and make complete session history reachable from every role without implicit unbounded reads.
4. Keep daily AI allowance in PostgreSQL independently of Redis; preserve fail-closed burst limiting.
5. Isolate fast realtime jobs from slow integration jobs with owner-checked leases/renewal.
6. Coordinate media cache misses and bound cache disk usage while protecting active readers.
7. Run focused regressions, full backend/Flutter checks and real PostgreSQL/Redis CI, then push and update PR evidence.

Affected areas: backend models/migration/schema version, clinical/AI/plan routes, provider services, job worker, storage, security/audit integration; Flutter session repository/history navigation and clinical edit contracts; tests, environment examples and this verification record.

Risks to verify: stale forms must not silently retry with a newer version; rolled-back writes must leave no clinical revisions; no patient content in ordinary audit logs; provider calls must release pooled DB connections and reject revoked access; old-session navigation must work for each role; SQL daily quotas must survive Redis configuration changes; expired jobs and cache eviction must not duplicate effects or remove active downloads.

Verification commands/evidence will be recorded as implementation progresses. Migration is additive; it must run before deploying the matching source.

## Implemented and verified locally

- Goal/review records expose integer edit versions. Their PATCH routes require the original expected_version and reject stale forms; Flutter repositories retain the original model version and surface conflicts without retrying with a new version.
- Migration 0010_clinical_revisions adds only version columns and an encrypted append-only clinical history table. It does not reconstruct older edits or rewrite existing business data. Protected history retrieval is available to authorized clinicians for goals/reviews; parent access is denied. Clinical ORM revisions commit/roll back with business writes. Runtime-role grants prohibit history UPDATE/DELETE. General access audits now include authenticated private reads, omit payloads and return an explicit unavailable response if recording fails.
- AI draft/chat, plan generation, RAG embedding/ingestion, Calendar and mail release read transactions before provider I/O. AI verifies current session, role, centre, child permission and relevant committed resource versions before publishing. Calendar preserves desired-state version checks, detects connection changes and avoids clearing replacement credentials after an obsolete invalid_grant response.
- Session repository exposes a typed page with continuation metadata. Dashboards keep bounded previews; parent, therapist and centre views offer an explicit complete-history route with load-more. Tests navigate that route and load another page for all three roles. Existing general API automatic paging is retained for other callers until they receive their own page UI; this change does not claim all collection screens have been migrated.
- Daily AI allowance is always durable SQL accounting; transient Redis minute counters remain fail-closed. Token-bucket conversion, token-cost reconciliation and actual live Redis activation are separate remaining plan items.
- Fast realtime delivery runs in a separate lane from integrations. Jobs renew owner-checked leases while executing. Both lanes remain hosted inside API processes by default; independently supervised workers and per-centre scheduling fairness remain deployment/scale follow-ups.
- Media misses are coordinated across threads/processes, download/upload bytes are reserved against a configurable disk budget, idle entries can be evicted, active HTTP readers remain pinned, and abandoned partial downloads/reservations recover. Cache defaults are 1 GiB and 24 hours idle, not a user-count limit. Cold range requests still fetch one complete object into the bounded private cache; upstream range streaming is a future bandwidth optimization.

Local evidence: full backend run 360 passed / 16 external PostgreSQL/Redis cases skipped; 35 final targeted boundary/storage/Google/retry tests passed after the final adjustments. Flutter full suite 781 passed; final affected-widget suite 74 passed. Flutter analysis has no errors or warnings (132 existing informational lints). Schema audit covers 47 tables; frontend route audit reports 117 calls, 190 backend routes, zero unmatched calls. Real PostgreSQL/Redis and Android/container checks run in GitHub CI after push; live deployment/real phone/real provider acceptance are not inferred from local tests.

Stale-form protection in this increment is enforced for goal/review PATCH contracts. Extending expected-version contracts to other editor types should follow their DTO/editor migration; their change history is already recorded for ORM writes. Direct SQL maintenance/imports bypass ORM history and require separately controlled operational auditing.

## Final CI evidence

Code commit `a0b0bef20c474abcb8e71dbf91098710915f32dc` passed the [full trusted branch pipeline](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/39083018120). PostgreSQL 16/17/18 with real Redis each passed all 377 tests with zero failures/errors/skips. The SQLite job passed 361 tests with 16 explicitly external cases skipped. Flutter analysis/tests/web, signed ARM32/ARM64 Android build and signature verification, production-container/encrypted recovery rehearsal, and APK/source-ZIP verification/packaging all passed. Tagged release delivery was correctly skipped on this feature branch.

[PR #3](https://github.com/Bharath122babu/naivisense-mvp-test/pull/3) contains the code and its scope limits. The subsequent documentation-only commit records these completed results; it changes no tested application code. No live deployment or database migration was performed.
