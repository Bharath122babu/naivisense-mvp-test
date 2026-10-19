# NaiviSense architecture and logic comparison

Reviewed 18 October 2026. This is a source review, with isolated behaviour probes, against established operational open-source systems. It is not a claim that every screen, endpoint, provider or deployment has been exhaustively tested.

Subsequent approved corrections and final CI evidence are recorded in `docs/RELIABILITY_IMPLEMENTATION_2026-10-18.md`. Findings below describe the audited baseline, not the later corrected source.

## Scope and conclusion

NaiviSense source: `9deed46951d1ad9608f92cc07d91aa75c2684acf`, branch `cache/resource-coordination`, [draft PR #3](https://github.com/Bharath122babu/naivisense-mvp-test/pull/3). Nineteen principal backend/Flutter files read for this comparison match that Git commit after accounting for line endings. The Git staging checkout was clean. Other supporting models, contracts, UI consumers and tests were also inspected.

This includes the new resource revision/cache increment. It is **not the older live APK/backend**. The previous deployment baseline remains separate; this review did not change or retest live infrastructure.

The appropriate next step is to strengthen clinical write correctness, transaction boundaries and bounded work in the existing modular application. Endpoint count is not a capacity measure. Four role URLs, a microservice rewrite or an arbitrary registered-user ceiling would not fix the failures found here.

## Why these reference repositories

Repository metadata was retrieved from GitHub on the review date. Stars establish visibility, not reliability. Operational relevance comes from the project documentation and implementation history; it does not prove a particular deployment's availability or regulatory compliance. Source comparisons below are pinned to upstream default-branch commits, not represented as released production versions.

| Repository | Why relevant | GitHub snapshot |
| --- | --- | --- |
| [Medplum](https://github.com/medplum/medplum) | Healthcare application platform with patient/clinician access, clinical resource versions and integrations. Its [published implementations](https://www.medplum.com/case-studies) include pediatric care. | 2,747 stars; not archived; commit `cd49207b9882ecb5f4413b95f28ea9ee9e3a1090`, 17 Oct 2026. |
| [OpenMRS Core](https://github.com/openmrs/openmrs-core) | Long-running clinical record platform with patient identity, relationships and service-level privileges. Its [implementation guide](https://guide.openmrs.org/introduction/around-the-world/) describes use in clinics across countries, including India. | 1,947 stars; not archived; commit `cfb51a8fe70dbc8518edbc5d01ea272e225b3b5d`, 17 Oct 2026. |
| [Frappe Framework](https://github.com/frappe/frappe) | Established Python application framework used underneath operational business/healthcare applications. Useful for document concurrency, Redis lifecycle and worker separation. [Marley Healthcare](https://marley.frappe.cloud/docs) documents its clinic/hospital use case. Frappe itself is the infrastructure reference, not a pediatric therapy application. | 10,952 stars; not archived; commit `f22f9316eb2f6a0f7d619adc4f64f069a66c2fcc`, 17 Oct 2026. |

None is an exact copy of NaiviSense's product. We should adopt relevant guarantees, not import their entire frameworks or implement FHIR merely to resemble them.

## Findings in order of importance

### 1. P1 — Stale clinical edits silently replace newer work

**Confirmed behaviour.** In [goal_update](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/clinical.py:122), updates accept field values and commit without requiring the version the editor originally read. [Review editing](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/clinical.py:164) has the same contract gap. The child write lock serializes server transactions; it cannot detect a form opened before another clinician's save. `ResourceRevision` is an invalidation version, not an expected-version check on a particular record.

**Probe:** clinician A's newer goal text was saved; a second submission based on the old text also succeeded and replaced it. No conflict was returned. This was a sequential stale-form probe, not a PostgreSQL concurrency stress test.

**Comparison:** Frappe's [document save guard](https://github.com/frappe/frappe/blob/f22f9316eb2f6a0f7d619adc4f64f069a66c2fcc/frappe/model/document.py#L1387) compares the editor's original modification timestamp. Medplum supports [conditional resource updates](https://github.com/medplum/medplum/blob/cd49207b9882ecb5f4413b95f28ea9ee9e3a1090/packages/server/src/fhir/repo.ts#L1019).

**Fix:** add per-record versions to clinical edits; require `expected_version` or `If-Match`, update conditionally, and return a conflict with refresh/compare UX. Retain protected clinical revisions so corrections can be traced. Preserve existing transactional locks for scheduling invariants.

### 2. P1 — Provider latency occupies database capacity

**Confirmed for AI; code-traced for Calendar.** [Clinical AI](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/ai_rag.py:174) reads child/context records and calls Gemini before ending its DB transaction. [Draft generation](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/ai_rag.py:49) does the same. [RAG retrieval](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/services/rag.py:155) reads the database before requesting an embedding. [Calendar jobs](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/services/jobs.py:71) read a session, call Google, then commit.

**Probe:** inside a mocked Gemini call, the real route session had an active transaction and one checked-out database connection. Slow providers can therefore exhaust the bounded pool while PostgreSQL itself is idle. The SQL statement timeout does not bound time waiting on an HTTP provider. Idle-transaction termination is deliberately disabled by default until these paths are split.

**Comparison:** Medplum explicitly supports [post-commit work](https://github.com/medplum/medplum/blob/cd49207b9882ecb5f4413b95f28ea9ee9e3a1090/packages/server/src/fhir/repo.ts#L2642); Frappe supports [jobs after commit](https://github.com/frappe/frappe/blob/f22f9316eb2f6a0f7d619adc4f64f069a66c2fcc/frappe/utils/background_jobs.py#L262). These are useful boundary patterns, not proof that upstream never makes a slow call in a transaction.

**Fix:** authorize/read a minimal immutable snapshot in a short transaction; release it; call the provider with an overall deadline; open a new transaction to recheck access and source versions before storing/publishing the result. Use durable jobs for longer work. Finish this for AI/RAG/Calendar/mail before enabling idle termination globally.

### 3. P1 — List handling can hide history or download the entire collection

**Confirmed code path.** [SessionsRepository.getSessions](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/repositories/sessions_repository.dart:27) explicitly asks for `limit=100, offset=0`, returns a plain list and discards the next-page header. Parent, therapist and centre providers use it. The parent's [child detail/history flow](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/parent/screens/child_detail_screen.dart:71) consumes that list. Children with over 100 sessions lose older entries from this view; they are not deleted from the database.

Conversely, [ApiService._get](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/services/api_service.dart:113) automatically follows every page when no explicit paging parameters are supplied. It eventually errors at its collection safety bound. Backend pagination therefore does not necessarily bound one screen's total work.

**Probe:** the actual `Page` helper returned 100 of 102 disposable records and correctly advertised `X-Next-Offset: 100`. This validates the backend paging contract; Flutter's session code fails to use it. The probe did not drive a physical APK.

**Comparison:** Medplum provides [explicit paging controls](https://github.com/medplum/medplum/blob/cd49207b9882ecb5f4413b95f28ea9ee9e3a1090/packages/react/src/utils/pagination.ts#L4).

**Fix:** expose a typed page with continuation metadata, server-side date/search filters and visible load-more behaviour. Keep progress calculations on bounded server aggregates. Remove implicit full-collection traversal after every caller has been migrated.

### 4. P1 for real clinical use — Clinical history and access auditing are incomplete

**Confirmed design gap.** [Goal/review edits](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/clinical.py:164) mutate current records. The generic [request audit](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/main.py:119) records actor, path and result, with no entity change history. It cannot reconstruct replaced clinical text. [Clinical-read selection](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/main.py:193) includes media, individual-child and assessment paths, but omits reads such as reviews, care plans, sessions and progress. Audit write failure is logged after the business response; it is not atomic with the write.

This does not mean there is no audit or that clinical content should be copied into ordinary logs. The missing guarantee is a protected, durable record of relevant access and revisions.

**Comparison:** Medplum records [resource read outcomes](https://github.com/medplum/medplum/blob/cd49207b9882ecb5f4413b95f28ea9ee9e3a1090/packages/server/src/fhir/repo.ts#L602) and exposes [resource versions](https://github.com/medplum/medplum/blob/cd49207b9882ecb5f4413b95f28ea9ee9e3a1090/packages/server/src/fhir/repo.ts#L894). OpenMRS stores [change/void provenance](https://github.com/openmrs/openmrs-core/blob/cfb51a8fe70dbc8518edbc5d01ea272e225b3b5d/api/src/main/resources/org/openmrs/api/db/hibernate/Patient.hbm.xml#L29).

**Fix:** commit clinical revision metadata with clinical writes; record resource-scoped access without patient payloads in general logs; define retention, privileged access and handling of audit delivery failure. Add tests that enumerate sensitive read routes.

### 5. P2 — Enabling Redis resets the daily AI budget's effective store

**Confirmed behaviour.** [ai_budget](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/services/ai_limits.py:17) sends minute limits and daily centre allowance through the same [consume](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/services/rate_limits.py:28) function. Its store changes merely because `REDIS_URL` is present.

**Probe:** after exhausting a daily allowance in the disposable SQL store, enabling a mocked empty Redis store allowed another request in the same day. Redis eviction/data loss would similarly lose that counter. Existing Redis-outage behaviour correctly returns 503 instead of silently switching stores; that protection should remain.

The current limiter uses fixed windows, allowing a boundary burst across adjacent windows. That is a documented algorithm choice, not proof of a broken limiter: [Medplum also uses timed counters](https://github.com/medplum/medplum/blob/cd49207b9882ecb5f4413b95f28ea9ee9e3a1090/packages/server/src/ratelimit.ts#L115). Famous repositories do not establish that every rate limit must be a token bucket.

**Fix:** explicitly select limiter mode; keep durable daily cost/usage accounting in PostgreSQL with atomic reservation/reconciliation. Use Redis token buckets for agreed short-term request bursts and operation classes. Migrate counter semantics deliberately, test multi-worker behaviour and preserve useful retry information.

### 6. P2 — Slow jobs share the delivery lane for UI refreshes

**Confirmed architecture; load impact inferred.** [worker](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/services/jobs.py:173) awaits one job at a time. Email, Calendar, storage cleanup and realtime notifications share the queue, with email/Calendar ranked ahead of realtime. It is [started inside each API worker](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/main.py:74). A slow provider job delays that worker's cache invalidation deliveries. Continuous higher-priority work can starve lower-priority work.

Existing encrypted durable outbox, owner-checked leases, retries, deterministic Calendar event IDs and version reconciliation are valuable. The gap is execution isolation/fairness, not the absence of a queue. Leases expire after two minutes without renewal; long-job recovery semantics also need explicit tests before increasing task duration.

**Comparison:** Frappe documents [separate queues and worker allocation](https://docs.frappe.io/framework/user/en/api/background_jobs).

**Fix:** separate fast realtime delivery from slow integrations; run independently supervised workers with bounded concurrency and per-centre fairness. Test worker death, lease expiry and external-effect idempotency. No need to replace the durable SQL outbox just to copy RQ.

### 7. P2 — Media cache has no capacity lifecycle or simultaneous-miss coordination

**Confirmed behaviour.** [resolve_media](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/services/storage.py:113) checks for a file then [fetches the full object](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/services/blob_storage.py:57). Concurrent misses are not combined. Reusable downloads have no total cache-byte/age eviction policy here. Orphan cleanup handles unreferenced objects; it does not evict still-referenced cached videos.

**Probe:** two simultaneous calls through the actual resolver for the same missing file invoked the mocked upstream twice; final bytes were correct. A cold range request also currently requires the full object before local range serving, by code inspection. Repeated video use can consume disk or bandwidth without growing the database.

**Comparison:** Frappe's [local cache implementation](https://github.com/frappe/frappe/blob/f22f9316eb2f6a0f7d619adc4f64f069a66c2fcc/frappe/utils/redis_wrapper.py#L472) explicitly constrains what is cached and [bounds size/eviction](https://github.com/frappe/frappe/blob/f22f9316eb2f6a0f7d619adc4f64f069a66c2fcc/frappe/utils/redis_wrapper.py#L622). It is a metadata cache, not a video streaming recipe; the relevant lesson is an explicit resource lifecycle.

**Fix:** combine downloads per object with bounded waits, track cache size/age, protect active readers during eviction and add an authorized streaming/range strategy. Keep authorization before fetch and retain private durable storage as the source of truth.

### 8. Product architecture decision — Identity and relationships assume one centre and one caregiver

**Confirmed schema limitation, not a proven data leak.** [User](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/models.py:25) combines identity, role and one `center_id`; phone/email uniqueness is global. [Child](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/models.py:172) has one `parent_id`. [Tenant resolution](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/tenancy.py:6) treats the centre head's user ID as the centre identity.

A clinician cannot naturally hold different roles at two branches under one identity. Two authorized caregivers cannot independently access one child's records. Tying a centre to its owner's identity makes future ownership transfer harder. If these cases are outside the current product, the limitation can be documented instead of immediately migrated.

**Comparison:** Medplum separates [user identity and project memberships](https://www.medplum.com/docs/user-management); OpenMRS models [typed person relationships](https://github.com/openmrs/openmrs-core/blob/cfb51a8fe70dbc8518edbc5d01ea272e225b3b5d/api/src/main/java/org/openmrs/Relationship.java#L40). Relationships alone are not access grants.

**Fix when required:** independent Centre, User, CentreMembership and ChildCaregiver records, explicit active-centre selection and authorization for each relationship. Preserve existing centre approval/invitation controls during migration. Never grant access based on a typed centre ID or child name alone.

## What we should keep

- Current [tenant/child checks](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/tenancy.py:12) scope parents to linked children and therapists to assignments. Name-based AI resolution still ends with child authorization. Parent AI context filtering and clinician review of generated drafts remain important boundaries.
- The cache increment already adds scoped committed revisions, durable invalidation jobs, account-generation guards, in-flight GET deduplication, finite freshness periods and reconnect refresh. It is inaccurate to say caching is entirely absent. [Medplum's transaction-aware cache handling](https://github.com/medplum/medplum/blob/cd49207b9882ecb5f4413b95f28ea9ee9e3a1090/packages/server/src/fhir/repo.ts#L2680) is a useful reference when adding shared server caches; clinical private responses should not become public CDN cache entries.
- Bounded database pools, configurable connection budgets, short SQL/lock timeouts, admission/write headroom, idempotent important creates and private authorized media are already implemented in the reviewed source. These do not establish unlimited capacity.
- OpenMRS places [authorization at the patient service boundary](https://github.com/openmrs/openmrs-core/blob/cfb51a8fe70dbc8518edbc5d01ea272e225b3b5d/api/src/main/java/org/openmrs/api/PatientService.java#L75). Our reusable tenancy helpers are a good start; moving repeated clinical commands into small shared services would make authorization, revisions and invariants harder for future endpoints/jobs/imports to bypass. This is a maintainability recommendation, not evidence that every current route is unsafe.

## Recommended implementation sequence

1. Fix stale edit conflicts and finish the provider/DB phase separation. Add targeted race, revocation and slow-provider tests.
2. Deliver explicit frontend pagination, complete clinical revision/access auditing and split fast/slow job execution.
3. Keep daily usage durable; implement the agreed burst policy and Redis coordination. Add bounded media cache lifecycle and selectively cache measured expensive aggregates with authorization-safe keys and committed versions.
4. Decide multi-centre/multi-caregiver scope before the schema becomes harder to evolve. Move repeated policy-sensitive mutations into shared services incrementally.
5. Run mixed-traffic capacity tests on the intended deployment, recovery/rollback checks and real-device acceptance. Scale resource budgets from measured request rates, latency and saturation. Registered-user counts are not concurrency limits; **250 is not an application user cap**.

The previously recorded managed PostgreSQL/private-media deployment and backup work should not be relabelled missing. Pending always-on hosting, live Redis consent/configuration, verified recovery email, final Calendar consent, production credentials/signing and phone acceptance remain deployment acceptance items. This review did not newly verify them.

## Evidence and limits

- [Prior exact-SHA CI run](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/39035923235): PostgreSQL 16/17/18 with Redis, 368 passing tests per database with zero skips; Flutter 776 passing locally; signed Android and recovery/container packaging checks passed. This is prior evidence, not a fresh full-suite run for this review.
- [Audit probe script](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/.local/architecture-comparison-2026-10-18/probes.py) and [results](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/.local/architecture-comparison-2026-10-18/probe-results.json): temporary SQLite, direct Python route/helper calls, mocked Gemini/Redis/object storage. No production database or provider calls. All probe assertions passed, reproducing the documented gaps rather than fixing them.
- Upstream metadata and pinned source copies are retained under `.local/architecture-comparison-2026-10-18/`. Remote source was inspected, not executed. No application code, database, APK, deployment or Git branch was changed by this review; only this report and local audit evidence were added.
