# API architecture audit — 12 October 2026

The shared API has functioning tenant and role checks, but the public test deployment is not a highly available production deployment. Parent session-note field visibility, AI request budgets, and eager list fetching need attention before scaling.

## Counts

- 162 business HTTP operations under `/api/v1`, across 132 unique paths. GET and POST on one path count as two operations.
- Two additional operational endpoints: `/health` and `/ready`.
- Frontend: 128 literal API call sites, 115 unique method/path templates, in 32 Dart files. All extracted calls and 23 literal query maps match registered backend contracts.
- Frontend calls do not create separate HTTP endpoints. Fully variable request paths and Socket.IO events are not counted by this static inventory. The Vercel gateway separately provides `/api/wake` and `/api/apk`.
- Full list: `API_ENDPOINT_INVENTORY_2026-10-12.csv`; counts and evidence: `API_ARCHITECTURE_AUDIT_2026-10-12.json`.

## Roles and records

All app roles share one backend. There are seven user roles: centre head, parent, therapist, lead therapist, dietician, clinical psychologist and platform administrator. A child is a record linked to a parent and clinical staff, not a separate login role.

The server derives the centre from the authenticated account. Parent access requires the child to be linked to that parent; therapist access requires assignment. Centre heads, lead therapists, dieticians and clinical psychologists have centre-wide child scope with role restrictions on writes. Platform administrators cannot read centre clinical records.

Examples: shared `GET /api/v1/children` filters the result by actor; `POST /api/v1/children` requires a centre head. There are seven parent-specific operations, nine child-resource operations and three centre-profile operations. These route-group counts are not total counts of everything a role can use, because many resources are shared.

## Confirmed findings

1. **Parent note fields lack explicit visibility separation.** `GET /api/v1/parent/session/{sid}/notes` checks child ownership and returns `s.notes` wholesale. A disposable local test inserted a sentinel into the session's free-text note and received it through the parent API with HTTP 200. This proves there is no field projection; it does not establish disclosure of any real patient information. Define parent-visible session summaries separately from clinician-only notes, and apply that projection consistently to notes, session serialization, reports and AI context.
2. **The public host has no horizontal load balancing.** Live readiness reports a single worker and test database. The managed host currently has one vCPU and 2 GiB RAM, with no failover region configured. Production Compose defines Caddy pointing to one API service with two Uvicorn processes and PostgreSQL/Redis. Multiple processes in one service do not provide separate-host redundancy. That production stack was not verified in this audit.
3. **AI has no dedicated request budget.** Gemini generation and embeddings have timeouts but no separate per-user/per-centre quota or provider-wide concurrency cap. The general authenticated limit also applies to expensive AI work. Add explicit budgets and overload handling before inviting many concurrent testers.
4. **Frontend list fetching defeats lazy pagination.** The backend defaults to 100 rows, caps pages at 200, and supplies next offsets. Without explicit offset/limit, `ApiService.get` automatically downloads every page up to 10,000 items. Larger centres will need pagination in the UI to avoid slow screens, excess queries and memory use.

## Rate limits

Limits use atomic database upserts shared across sessions/workers, rather than in-memory per-process counters. Source defaults are 180 anonymous requests/IP/minute, 600 authenticated requests/user/minute and 60 authentication requests/action/IP/minute. Failed login budgets are ten per account/IP and fifty per account/minute. These are fixed windows, not a strict sliding-window policy. Old counters are cleaned by the job worker.

The correctness probes passed on SQLite. Every API request writes a rate counter to the application database; this can become a bottleneck with the public SQLite deployment. Auth limits also share a budget among clients seen under one IP. Verify proxy IP attribution before changing those limits; do not trust arbitrary forwarded headers. Redis counters with expiration are an option for a larger deployment. Cloud overrides of the source defaults were not independently recovered.

## Caching

Riverpod retains read results and refreshes them on account changes/logout, relevant mutations, committed data-change events and socket reconnection. Backend invalidations use a transactional outbox and restrict recipients. The selected invalidation tests passed.

Private API responses use `Cache-Control: no-store`, which avoids shared HTTP caching of clinical/account data. Web assets currently use `no-cache`, requiring revalidation. There is no Redis-backed read-result cache or general frontend cache TTL. Production Redis is configured for realtime delivery, not response caching. Backend caching is not automatically required: introduce it only for measured hotspots, with centre/user/role/child-aware keys and write invalidation. Immutable versioned assets can be cached more aggressively without caching private API responses.

## Verification and limits

- 58 focused backend tests passed: API route/query contracts, tenant access, shared rate limits, session/auth security and invalidation.
- Live wake, health and readiness returned HTTP 200; readiness reported single-worker realtime, a test schema, storage/delivery healthy and zero failed jobs.
- The parent-note probe used a new disposable local database. Existing synthetic accounts and the public database were not modified.
- Prior capacity evidence covered 300 sockets and short local SQLite probes. It does not measure realistic sustained API/AI throughput or PostgreSQL/Redis production capacity.
- This audit created reports only; application code, APK and deployed behavior were not changed.
