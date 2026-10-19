# Cache/resource protection implementation — 17 October 2026

This is the first implementation increment of
[the approved plan](CACHE_AND_RESOURCE_PROTECTION_PLAN_2026-10-17.md).
There is no registered-user ceiling. Request concurrency, database connection
budgets and age thresholds are configurable resource policies.

## Implemented in this increment

- Migration `0009_resource_revisions` adds only an empty revision table. It does
  not rewrite SDG records, credentials, appointments or assessments. Startup and
  readiness use the common updated schema revision. Existing local SQLite
  metadata databases run the incremental migration before metadata creation.
- ORM writes and bulk ORM changes collect affected resources. A transaction
  atomically increments each affected centre/child/resource version and queues
  encrypted durable events to the authorized centre/parent/clinician recipients.
  Outbox coalescing is per recipient/child/resource, so one update cannot replace
  another resource's pending event. Stable revision lock ordering avoids an
  avoidable class of multi-resource deadlocks. Rollback leaves neither version
  nor event committed. Ownership changes notify former and current assignees.
- Sixty-three read providers use one resource coordinator. Only affected reads
  refresh on structured events; duplicates/older versions are ignored. Active
  session/alert/notification reads expire in 30 seconds, assessments/reports in
  120 seconds, account lists in five minutes, and other reads in 60 seconds.
  Age starts before loading. Inactive/background reads do not poll. Foreground
  and socket recovery revalidate expired/missed data, with short jitter. Editors,
  draft forms and upload notifiers remain untouched by ordinary invalidation.
- Identical concurrent HTTP GETs share one request per account/query/type and
  mutation generation. Completed responses are not retained by the HTTP layer.
  Mutations and account/access invalidation separate subsequent requests; late
  responses from an invalidated account generation are rejected. Storage errors
  retain the existing actionable error contract. Legacy pagination is preserved
  until screens receive explicit page/search controls; no silent list truncation.
- Requests enter bounded per-worker admission before limiter/database work or
  parsing. Reads cannot consume the reserved write slots. Busy responses return
  retryable 503; no unbounded pending-request queue is introduced here.
- Database pool size, overflow, wait, operator reserve, declared replicas and
  total connection budget are explicit. Startup rejects a configuration where
  summed worker/replica pools exceed that budget. Background jobs share this
  pool; external migration/backup connections need their own reserved capacity.
  PostgreSQL transaction-local statement/lock timeouts work with transaction
  poolers and are not applied to the separate migration/backup engines. Idle
  termination is configurable but off by default until the remaining AI,
  Calendar and email provider phases release their transactions.
- Authorized media reads release their database connection before Blob fetching.
  Video and profile/document uploads validate in short database phases around
  file/provider I/O. Final authorization is checked again before committing.
  Existing durable orphan cleanup remains for failed final validation/commit.

Older clients still receive `dataChanged` and refresh through their existing
handler. New clients retain the empty-event compatibility path for older hosts.
No Redis result cache or new limiter backend is enabled by these changes.

## Configuration

See `backend/.env.example` and `deploy/.env.production.example`. Production
Compose forwards the new settings. Defaults are starting configurations, not
capacity guarantees. Account for all actual replicas and verify the provider's
usable connection allowance before changing deployment size.

`API_ACTIVE_REQUESTS=32` with `API_WRITE_RESERVE=8` bounds pending work in each
worker. `DATABASE_POOL_SIZE=8`, `DATABASE_MAX_OVERFLOW=2` and a two-second pool wait
bound actual database connections. `DATABASE_CONNECTION_BUDGET=32` includes the
declared worker/replica pools plus `DATABASE_ADMIN_RESERVE=2`. Default PostgreSQL
timeouts are 15 seconds per statement and two seconds waiting for locks. Idle
termination defaults to disabled; do not enable it until remaining provider
phases are separated and tested. Long reports need a separately reviewed job path,
not blanket removal of runtime timeouts.

## Remaining plan increments

- Explicit page/search interfaces for large screens/selectors and request/queue
  telemetry on the hosted workload.
- Token buckets, auth sliding windows/cooldowns, durable AI-budget refinements,
  centre fairness and bounded job scheduling/lease renewal.
- Release transactions around remaining AI, RAG embedding, Calendar and email
  calls, then enable and verify idle-transaction termination.
- Shared media miss combining, safe read pins, bounded cache eviction and true
  upstream video range delivery.
- Selective versioned server result caching after hotspot measurement, explicit
  owned Redis activation/quotas, and public versioned CDN asset/APK delivery.
- Mixed outage/capacity verification, actual deployment migration/rollback,
  matching release artifacts and physical-phone acceptance.

Do not apply this source to the public backend without migrating its database
first. A new CI build is not evidence that the current public host was upgraded.

## Verification

Full local Flutter run: **776 passed**. Source candidate `0022e80` passed all
**368 tests without skips** on each of PostgreSQL 16, 17 and 18 with real Redis.
Its SQLite CI run passed 352 tests with 16 external-service cases skipped, and
Flutter analysis/tests/web build passed. Route/schema/import/dependency audits
passed. [First CI run](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/39035474315).

Review then identified remaining AI/Calendar transactions spanning provider
waits. Idle termination was made opt-in to preserve those existing flows; final
candidate CI verifies this change before any live activation. Signed Android,
container/recovery and packaging results are recorded only after completion.
