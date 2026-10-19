# Final caching and resource protection plan — 17 October 2026

Status: implementation specification. The new policies below are proposed, not
deployed. This document consolidates the caching, API coordination, database,
Redis, media, CDN and rate-limiting discussion. No purchase, card, paid plan or
automatic plan upgrade is authorized.

Implementation has started. See [the first increment and its verification](CACHE_IMPLEMENTATION_2026-10-17.md)
for what is implemented in source, what is still pending, and deployment gates.
This plan does not imply that every proposed policy is already live.

## Capacity policy: no fixed user ceiling

There is no proposed 250-user registration or access cap. That number describes
an earlier synthetic load test, not a business rule or a maximum supported
population. Registered users, concurrently active users, request rates and
simultaneous expensive operations are different measurements.

Size capacity from measured requests/second, workload mix, latency/error targets,
database pool wait, CPU/memory, queue depth and provider quotas. Configure resource
budgets per environment; apply per-user and per-centre fairness rather than a
global headcount cutoff. Test progressively higher mixed workloads until a target
is breached, then tune or scale the constrained component and repeat. Multiple
application replicas require shared admission, shared realtime delivery and a
database connection budget summed across replicas. Free-provider quotas still
apply; this policy does not imply unlimited capacity or authorize paid upgrades.

## Decisions

1. PostgreSQL owns business records, permissions, resource revisions, durable
   jobs, idempotency results and hard AI usage budgets.
2. The existing modular FastAPI backend remains the policy boundary. Route
   grouping does not change capacity; no four giant endpoints or additional
   microservices are required for these fixes.
3. The app keeps small account-scoped copies and refreshes specific resources.
4. Server read caching starts only with measured expensive summaries/graphs.
   Basic records and critical write decisions stay on PostgreSQL initially.
5. Every layer has a finite work, time, memory and queue budget. Cache misses,
   outages and retries must be tested, not treated as unusual exceptions.
6. Token bucket is the ordinary API admission algorithm; it is not tied to
   Redis. Use PostgreSQL-backed enforcement first while the owned Redis service
   and its free command budget remain unverified. A later Redis mode is explicit
   and shared by every worker; never switch counter stores automatically.

AI context remains a fresh, permission-filtered PostgreSQL read for the resolved
child. Parent AI receives only its approved parent-visible context; clinician AI
uses its permitted clinical context. Do not introduce cross-child or cross-user
AI answer caching as part of the read-cache work.

## Observed baseline

- The public synthetic backend uses managed PostgreSQL and private Blob storage.
  Redis remains unconfigured on the last verified live deployment.
- Rate counters currently use fixed windows, backed by PostgreSQL when Redis is
  absent. Redis counters and shared Socket.IO delivery exist in source and CI.
- Riverpod caches successful reads. Generic `dataChanged` notifications cause
  broad account invalidation, coalesced over two seconds.
- Account switching/logout invalidates account-dependent state. Private API
  responses use `Cache-Control: no-store`. Media access is checked before a
  missing local file is downloaded.
- There is no general Redis result cache and no uniform app freshness policy.
- Local media has no capacity/age eviction policy or concurrent-miss combining.
  The isolated audit reproduced two provider downloads for two simultaneous
  misses for the same file; final bytes remained valid.
- API list fetching currently follows subsequent pages automatically. Bound
  screen reads before adding a cache around oversized result sets.
- The SQLAlchemy engine has health/recycle/connect-timeout settings but no
  explicit deployment-wide connection budget. Media route sessions can span
  cloud-file fetching; these must become short database phases.
- Audit checks passed 11 focused backend tests and three realtime tests. These
  tests do not establish the proposed policies as implemented.
- An HTTP 410 from the sleeping app host recovered through the normal wake
  endpoint. Hosting sleep is separate from stale application data.

## Read and write protocol

### Reading

1. Apply bounded pre-auth abuse protection; trust proxy IP headers only from a
   configured trusted ingress. Shared branch Wi-Fi must not become one small
   authenticated-user allowance.
2. Acquire a short, bounded database admission slot and authenticate/authorize
   against current account, centre, parent ownership and clinician assignment.
3. For cacheable derived results, read the current resource and permission
   revisions. Use an opaque scoped key with centre, viewer, permission revision,
   child, resource, query/page/filter inputs, resource revision and schema version.
   A child name never grants access or forms the authoritative identity.
4. Return only a permitted, unexpired matching cached result. Sensitive cached
   payloads require the agreed encryption/retention policy; use a separate cache
   encryption key if application-level encryption is needed. No names or notes
   in key names, logs or metric labels.
5. On a miss, one loader per scoped key computes the result. Others wait briefly
   or receive a retryable busy response. Limit total cache loaders too.
6. Obtain a consistent snapshot of the source data and revision. A concurrent
   write must not cause an old computation to be published under a newer key.
   Versioned keys and conditional publication prevent this stale-fill race.
7. Return the database result even when optional cache population fails, provided
   admission and authorization have succeeded. Preserve the original validation
   timestamp and expiry in the response; another cache layer must not reset age.

### Writing

1. Authenticate and apply user/centre/action budgets, payload limits and access
   checks. Require an expected version for edits that could overwrite changes.
2. Validate bookings, approvals, payments and permission changes using current
   PostgreSQL state inside a short transaction, with appropriate constraints or
   locks. A cache hit never authorizes or validates a write.
3. Commit the business change, affected resource revisions and durable outbox
   intent together. Existing idempotency continues to prevent duplicate writes;
   version conflicts separately prevent lost updates.
4. Return the committed response/version to the writer so its own screen can
   update immediately. The outbox invalidates the appropriate old cache entries
   and sends scoped change metadata to currently relevant recipients.
5. Events identify resource, opaque child ID and revision, without clinical
   content. Normal changes refresh affected resources and dependent summaries.
   Account-wide invalidation is reserved for account/access-scope changes.
6. Outbox delivery is retryable, idempotent and coalesced by user/resource. Bound
   worker concurrency and prioritize invalidations so slow email/Calendar work
   cannot indefinitely postpone visible changes.

All writers, including imports and batch jobs, must update revisions or bump an
explicit cache generation in the same reviewed workflow. Imports do not silently
leave earlier cached data valid. New revision storage/migrations must preserve
the SDG data and pass PostgreSQL migration/startup checks before live activation.

## App freshness and request behaviour

The app has one cache coordinator with keys containing account, child, resource
and filters. It keeps active data in memory; persistent offline clinical storage
is outside this implementation. Logout/account switching clears the old account.

Proposed initial maximum ages below are test settings, not guaranteed production
values. A successful scoped event invalidates immediately. The age budget covers
the whole server-to-app chain using `validated_at`/`fresh_until`, not a separate
full TTL at each hop. Record update time and cache validation time are distinct.

| Resource | Initial rule |
| --- | --- |
| Session status, upcoming appointments, alerts | Event refresh; 15–30-second fallback while visible |
| Published home/diet plans | Event refresh; at most 60 seconds between validation while visible |
| Derived progress/graphs | Revision invalidation; at most 120 seconds |
| Reference lists | Up to five minutes, with explicit invalidation |
| Permissions, approvals, availability and financial decisions | Fresh server validation when acting |

- Fetch only visible/needed resources. Add explicit page contracts and server
  search for large lists/selectors; avoid downloading all pages by default.
- Deduplicate simultaneous identical app reads. Combine repeated events for the
  same resource without triggering a whole-account refresh.
- Revalidate active expired resources on foreground/reconnect. A small protected
  revision check may validate multiple active resources together. Pause fallback
  checks in the background and add jitter across devices.
- Periodic wake requests only maintain hosting readiness; they are not clinical
  data refreshes. Do not use a wake heartbeat as a freshness guarantee.
- Keep dirty forms and pending uploads intact. A 409 offers refresh/reconciliation
  rather than silently overwriting an edit. A 403 removes the affected forbidden
  view; it does not automatically log out an otherwise valid account.
- Mark unavailable/expired data clearly. Cached availability cannot confirm a
  booking, approval or payment. Retry writes only with the same operation identity.

## Request quotas and bucket methods

The API owns a single policy configuration. Checks are shared across workers,
use server time, and preserve isolation between user, centre and action classes.
Use atomic row operations/transactions for the PostgreSQL implementation and
atomic scripts for the Redis implementation. Process-local counters are not the
authoritative cross-worker allowance.

| Operation | Initial token-bucket refill | Burst capacity / extra protection |
| --- | --- | --- |
| Normal reads | 2 tokens/second/user | 20 tokens |
| Writes | 0.5 tokens/second/user | 5 tokens; idempotency and version validation |
| Expensive reports | 1 token/10 seconds/user | 1 token; one running report/user |
| Uploads | Separate configurable submission budget | One active upload/user; two globally in the initial test profile; byte/body limits |
| AI | Retain existing reviewed user/centre budgets initially | Two global provider leases; durable daily budget in PostgreSQL |

One ordinary request consumes one token. A bucket refilling at two tokens/second
is an average 120/minute refill rate with a burst; it is not a strict rolling
120-request minute. Expensive operations get their separate action allowance
as well as overall admission.

Use sliding-window/cooldown rules for failed login/recovery attempts with both
account and IP dimensions. Choose thresholds after replaying legitimate login
and branch Wi-Fi traffic. Keep durable daily AI/cost limits separate from
temporary traffic buckets. Reserve AI allowance atomically before provider work
and reconcile results without double-charging retries or blindly refunding an
unknown provider outcome.

Give centres configurable aggregate allowances and fair scheduling so one busy
centre cannot monopolize service capacity. Set aggregate/global rates from the
mixed-workload measurements, not by multiplying every user's theoretical maximum.
Run the proposed lower user thresholds in observation mode before enforcement;
fix broad app refreshes first so normal startup is not accidentally throttled.

## PostgreSQL and background-work protection

- Define an explicit total connection/transaction budget, including every API
  worker, replica, worker process and monitoring/recovery connection. Bound pool
  size, overflow, wait time and maximum replica count accordingly.
- Derive the numerical budget from the managed database's verified safe capacity.
  The initial test may start with eight interactive operations and two background
  operations, counting cache loaders within the interactive allocation. This is
  a conservative test profile, not a measured capacity claim.
- Reserve interactive headroom for authentication and important writes. Bound
  waiting queues; use retryable 503 responses instead of unlimited waiting.
- Apply workload-specific statement/lock/idle-transaction timeouts to application
  sessions. Backups/migrations use separate reviewed timeouts and credentials.
- Release database connections before slow Blob, AI, SMTP or Calendar calls.
  Uploads have short validation and commit phases around the cloud transfer,
  rechecking relevant access/version before committing their record. Orphan
  cleanup remains durable if the final commit fails.
- Keep external jobs durable in PostgreSQL, with bounded worker concurrency,
  recoverable/renewed leases, backoff, fair scheduling and dead-letter visibility.
  Steady-rate background scheduling serves the purpose of a leaky bucket; API
  requests do not wait in an unlimited in-memory leaky-bucket queue.
- Retain constraints, indexes and efficient queries. A cache does not fix an
  unbounded list or slow query. Stay on one app worker until shared realtime is
  actually verified; database-shared counters alone do not enable multiworker
  socket delivery.

## Redis reliability, eviction and free-plan budget

Before activation, complete owned-provider consent and verify TLS, atomic
commands, pub/sub, connection limits and actual command accounting. No temporary
three-day anonymous database, automatic upgrade or paid fallback.

Use explicit limiter mode with a reviewed cutover of all workers. Counter
migration/rollover must not create fresh allowances. The current PostgreSQL
limiter remains authoritative until that cutover; never run independent primary
allowances in both stores or silently fail over during an outage.

Optional result caching has its own feature flag, namespaces, entry-count and
serialized-value limits. On a single free Redis database, require no-eviction
semantics for security counters. Bound and remove only application cache keys;
prefixes alone do not protect counters from a provider's all-keys eviction.
Reserve memory/command headroom for limiting/realtime and stop optional fills
first. Test memory exhaustion; no-eviction can reject writes and is not itself a
memory reservation. Consider separately provisioned stores only when authorized
capacity or a later budget justifies them.

Upstash currently advertises 256 MB and 500,000 commands/month on Free. The count
must include actual provider accounting for limiter scripts, read caches, fills,
pub/sub, health checks and SDK background activity. Do not assume one HTTP call
or one Lua script equals one billable command. Forecast usage as active users
times requests per active minute times active minutes per month times measured
commands per request, plus background traffic. This is a workload calculation,
not a user-count ceiling.

Keep a free-mode usage forecast and alarms, reduce redundant work and disable
optional fills before the reserve is consumed. If the selected authoritative
limiter becomes unavailable or exceeds quota, protected APIs fail closed. It
cannot simultaneously promise unlimited availability and strict enforcement.
An operator-controlled return to PostgreSQL requires a reviewed handover; no
spending or limit reset is automatic. Validate the actual team-test usage before
making Redis mandatory; no concurrent-user capacity is promised by a free plan.

## Failure responses

| Condition | Required behaviour |
| --- | --- |
| Per-user/centre/action allowance exhausted | 429 with a real `Retry-After`; client backs off with jitter |
| Database queue/pool saturated | Short bounded wait, then retryable 503; preserve write identity |
| Optional read cache unavailable after admission succeeded | Bounded PostgreSQL read; skip cache fill and record metrics |
| Authoritative limiter unavailable | Protected API 503; no allowance reset or bypass |
| PostgreSQL unavailable | No successful writes; expired cached data is not presented as verified current state |
| Pub/sub event missed | Foreground/reconnect revision checks and freshness expiry recover |
| Blob unavailable | Explicit retryable storage error; no local-only successful upload |
| Cache invalidation fails after commit | Retain committed data; outbox retries, old revision/expiry limits stale reuse |
| Provider job fails | Durable bounded retries, visible failure and operator alert |

The cache-bypass rule does not override the limiter-failure rule. A Redis outage
affecting both components cannot admit unlimited traffic to PostgreSQL.

## Media and CDN

- Blob is the durable private source; local media is disposable.
- Combine concurrent cache misses across serving processes and cap total media
  fills. A failed loader must release/expire its lock safely; prevent a download
  finishing after deletion from permanently resurrecting local cache bytes.
- Download into bounded temporary files and atomically publish verified bytes.
  Enforce a configurable disk budget, age limit and least-recently-used cleanup.
  Never evict in-progress downloads or bytes currently being served. Reserve
  space for request spools and temporary files too.
- Use actual upstream range reads/streaming on cold video requests where the
  provider supports them. Verify 206/416, headers, interrupted transfers and
  authorization; do not download an entire large file for a tiny first range.
- Recheck references before durable cloud deletion. Cache eviction removes only
  local copies, while a real record deletion runs the existing cloud/cache job.
- Serve versioned public web assets and public APK releases from static CDN
  hosting. Use immutable caching only on content-versioned URLs. Revalidate HTML,
  bootstrap/release pointers and the latest-APK redirect.
- Keep clinical APIs `no-store`. Private patient files keep authorized delivery;
  moving public app assets to CDN never makes medical uploads public.
- CDN migration, final origin/CSP changes and APK endpoints need their own staged
  compatibility check. It does not convert the sleeping sandbox into an
  always-available production application host.

## Implementation order and release gates

1. **Baseline and policy:** record API fan-out, query counts, transaction duration,
   provider commands, latency and quota use; add failing regressions for the
   demonstrated gaps. Establish one shared policy and response metadata contract.
2. **App and database first:** targeted revision events, active-resource freshness,
   request deduplication, paged lists, concurrency/pool/timeout protections and
   short database phases. Preserve current access rules and SDG data.
3. **Media:** concurrent-miss combining, bounded cache eviction and verified
   upstream range delivery. Keep current private-storage durability/cleanup.
4. **Shared admission and selected cache:** PostgreSQL token-bucket enforcement,
   strict security/daily budgets and centre fairness; then explicit Redis mode
   only after consent, quota review and outage tests. Cache measured hotspots
   using versioned scoped keys and bounded admission.
5. **Public delivery:** stage CDN assets/APK paths, verify update/rollback and
   existing app compatibility; retain privacy headers and credential exclusion.
6. **Acceptance/release:** run PostgreSQL 16/17/18 + real Redis integration,
   Flutter regressions and mixed workloads. Exercise warm/cold caches, hot-key
   misses, slow/down PostgreSQL, Redis quota/memory/outage, missed events,
   permission revocation, account switching, simultaneous writes and interrupted
   uploads. Increase concurrent workload progressively beyond previous test levels
   and record where latency/error/resource targets fail. Test two workers
   explicitly; test actual hosted capacity separately
   from CI. Check 429/503 and recovery, not only successful requests. Publish
   matching Git/source ZIP/signed test APK after the gates pass.

Metrics: per-resource cache hit/miss/age, fill concurrency and duplicates, event
and invalidation lag, requests per screen action, limiter denials, database pool
wait/transactions/timeouts, media cache bytes, provider commands/quota and
per-centre fairness. Logs/metric labels contain no patient text, tokens or raw
high-cardinality clinical identifiers. No production-capacity approval is implied
by this design or by simulated AI load tests.

## References

- [Redis token buckets](https://redis.io/docs/latest/develop/use-cases/rate-limiter/nodejs/)
- [Redis cache-aside](https://redis.io/docs/latest/develop/use-cases/cache-aside/)
- [PostgreSQL/Redis consistency, outbox and failure design](https://learn.microsoft.com/en-us/azure/architecture/databases/architecture/cache-aside-azure-managed-redis-postgresql)
- [Redis eviction policies](https://redis.io/docs/latest/develop/reference/eviction/)
- [PostgreSQL timeouts](https://www.postgresql.org/docs/18/runtime-config-client.html)
- [HTTP cache privacy rules](https://www.rfc-editor.org/rfc/rfc9111.html)
- [Vercel CDN](https://vercel.com/docs/cdn)
- [Upstash Redis free-plan pricing](https://upstash.com/pricing/redis)
