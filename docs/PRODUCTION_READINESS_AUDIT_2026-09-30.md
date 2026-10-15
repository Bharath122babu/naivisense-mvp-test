# NaiviSense production readiness audit

**Date:** 30 September 2026 (Asia/Kolkata)  
**Verdict:** **NO-GO for a public launch or real child/clinical data.** The local demo works, but two authorization/payment defects were reproduced, the shipped deployment path defaults to development behavior, and the production operating controls have not been built or verified.

This is a source, test, configuration, and limited local runtime review. It is not a penetration test, clinical validation, legal compliance opinion, or proof that every route works with valid production data. Findings are ordered by risk. File locations below refer to this repository.

## What was checked

- FastAPI routes, role checks, tenant and child access, payments, media, AI data flow, session delivery, security configuration, and deployment files.
- Flutter authentication storage and visible user flows; the local center-head dashboard rendered without browser console errors during the spot check.
- Local server health: `/health`, `/ready`, `/docs`, and `/openapi.json` all returned `200`. The last two are deliberately available in development mode.
- Backend test suite: **36 passed, 5 warnings**. Route contract audit: **97 unique frontend contracts matched 139 registered API method/path pairs**, with zero unmatched. ORM/migration audit: **32/32 tables**, vector dimension 768. Frontend import/package audit: **392 Dart files, zero reported problems**.
- Flutter test rerun at the initial audit: **640 passed, 1 failed**. The failure in `naivisense/test/therapist_stats_section_test.dart:140` came from a midnight-sensitive fixture. The later frontend pass injected a fixed clock and **644 tests now pass**. This closes that test failure, not the production blockers below.
- Isolated API probes used temporary SQLite and synthetic users/children. They did not use the live local user database. One probe printed all expected assertions, then its Windows temporary-directory cleanup failed because the test engine still held an SQLite file handle; that cleanup error does not change the observed API responses.

The earlier `AUDIT_REPORT.md` and `docs/API_V1_CONNECTION_AUDIT.md` establish route wiring and a small successful local workflow. Their role sweep used placeholder IDs and invalid bodies, accepting expected `403`/`404`/`422`; it did **not** prove the functional behavior or data isolation of every endpoint. Authenticated public-tunnel requests, PostgreSQL deployment, backup recovery, and configured Google/Gemini flows were not verified.

## Release blockers: fix before public access

### P0-1. A therapist can read another therapist's child records within the same center

**Reproduced.** An isolated fixture created one center, therapist A and therapist B, and a distinct assigned child for each. `GET /api/v1/children` correctly returned only A's child. But A's `GET /api/v1/alerts` included B's child's alert, and A's `GET /api/v1/payments` included B's family's payment. This is a same-center assignment failure; the probe did not show a cross-center leak.

The children list and child lookup enforce assignment (`backend/app/routers/children.py:36-44`, `backend/app/tenancy.py:11-22`). Several collection endpoints only filter on `center_id` when `childId` is omitted: alerts and concerns (`backend/app/routers/clinical.py:54-79`), payments (`:192-198`), attendance (`:276-281`), videos (`:345-355`), AI drafts (`backend/app/routers/ai_rag.py:70-79`), and pending verification (`backend/app/routers/clinical.py:227-228`). The latter routes are **code-review candidates** for the same issue; only alerts and payments were dynamically reproduced. AI draft approval also checks center, not assigned child (`backend/app/routers/ai_rag.py:75-79`).

**Fix:** define one server-side child visibility query/policy for each role, apply it to every collection and item route, and test two children with different assignments for GET, detail, update, delete, media, AI, and exported responses. Check each role's intended scope explicitly (center head versus therapist versus parent). This maps to [OWASP API1 object-level authorization](https://api-security.owasp.org/editions/2023/en/0xa1-broken-object-level-authorization/) and [API3 property-level authorization](https://api-security.owasp.org/editions/2023/en/0xa3-broken-object-property-level-authorization/).

### P0-2. A parent can create a payment already marked paid

**Reproduced.** A parent sent `POST /api/v1/payments` with `status: "paid"`; the API returned a paid record. `backend/app/routers/clinical.py:200-219` accepts the parent role and copies the caller-supplied status, while the paid summary counts records with that status (`:188-190`). The frontend form comment says the backend forces pending (`naivisense/lib/features/center_head/widgets/record_payment_form.dart:22-31`), but the backend does not. The separate status endpoint is center-head-only (`backend/app/routers/clinical.py:220-224`), so the create path bypasses that restriction.

**Fix:** create parent-submitted records in `pending` only and ignore/reject client-supplied settlement fields. Mark paid only after a verified payment-provider webhook or documented authorized reconciliation, with provider ID uniqueness and an audit trail. Add tests asserting a parent cannot set `paid`, `refunded`, or provider IDs through creation. Until then, paid totals cannot be trusted as confirmed collections.

### P0-3. The current launch path is a development deployment

The running launcher explicitly sets `ENVIRONMENT=development`, SQLite, and tunnel mode (`tools/run_local.py:161-170`). In that mode the API exposes Swagger/OpenAPI (`backend/app/main.py:40`), and Socket.IO permits all origins for the development tunnel (`backend/app/realtime.py:11-15`). The Cloudflare Quick Tunnel has a temporary random URL and is [documented by Cloudflare for testing and development, without an SLA](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/do-more-with-tunnels/trycloudflare/).

The Compose file is a useful PostgreSQL starting point, but `docker compose up --build` in `README.md:82-89` does not itself set `ENVIRONMENT=production`. `backend/app/config.py:13,45-71` only enforces production secrets/origins/database checks when that setting is production. Compose also has a documented fallback database password, publishes port 8000, and contains no TLS ingress or frontend service (`docker-compose.yml:8,24,34-35`). The application cannot be considered production deployed by starting either the local launcher or this Compose file with defaults.

**Fix:** provide a separate production deployment manifest with `ENVIRONMENT=production`, managed secrets, PostgreSQL, a stable HTTPS domain/ingress, explicit CORS origins, secure frontend hosting, restricted DB/API networking, and no fallback credentials. Demonstrate a clean deploy and rollback on an environment resembling launch, not the laptop SQLite/tunnel setup.

### P0-4. Sensitive-data operations and privacy controls are unproven

The system holds diagnoses, medical and home context, nutrition information, consent records, and child media (`backend/app/models.py:89-107`, `:300`). Media is written to a local upload directory (`backend/app/services/storage.py:23-53`); Compose defines volumes, but no backup/restore job, object-store durability, retention job, or operational monitoring is supplied (`docker-compose.yml:9-10,27-39`). `docs/security.md:27` lists TLS, encrypted backups, monitoring, and retention as work for deployment operators. The database columns hold sensitive JSON in application plaintext; disk-level encryption may be provided by an external operator, but none was verified here. Child creation accepts an empty consent record (`backend/app/routers/children.py:55`).

**Fix:** before real data, document the data inventory and lawful/consent basis with qualified privacy counsel; enforce required consent or the approved alternative in workflows; deploy encrypted storage and backups; demonstrate restore and retention/deletion; add access and provider audit logs, alerts, and an incident process. Test authorization around both metadata and downloaded media. No claim of legal compliance is made here.

### P0-5. Browser refresh tokens persist in script-accessible client storage

On web, both access and refresh tokens are saved/read with `SharedPreferences` (`naivisense/lib/data/services/storage_service.dart:36-70`). A browser script running in the app origin can potentially access this client-managed store if script injection occurs. The API security-header middleware only applies its Content Security Policy to API/health paths (`backend/app/main.py:54-58`); frontend hosting headers were not verified. [OWASP session guidance](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html) advises against storing session identifiers in JavaScript-accessible web storage.

**Fix:** use a secure, HttpOnly, SameSite cookie/BFF web session design with CSRF protection as needed; make the frontend CSP and other headers part of the production ingress; test refresh/logout/revocation and XSS handling. Mobile secure storage is a separate implementation and was not identified as the same issue.

## High-priority failure points and design gaps

| Area | Evidence and failure mode | Required action |
|---|---|---|
| Internal review fields | A published review returned to a parent is serialized with generic `model_dict`; `admin_notes` is stored on the same model (`backend/app/routers/clinical.py:123-128`). **Static finding:** if these notes are meant to be staff-only, they will be disclosed. | Define role-specific response schemas and test parent-visible fields. |
| Account recovery and verification | The subsequent recovery pass added single-use email reset links for accounts with a registered email. Delivery requires SMTP and `PUBLIC_APP_URL`; existing accounts without email still need assisted recovery. Login still does not enforce verified phone/email ownership (`backend/app/routers/auth.py`, `backend/app/models.py`). | Configure and test delivery, add verified contact onboarding and a safe assisted process for legacy accounts before inviting users. |
| Brute-force/abuse controls | Password validation only checks length 8–128 (`backend/app/security.py:22-24`). The 180/min limiter is an in-memory, broad API bucket, keyed by client IP/path family (`backend/app/main.py:44,60-78`), with no dedicated login/account controls. Multiple workers do not share it; shared proxies may group users. | Add login-specific, shared rate limits; abuse monitoring; stronger password policy/MFA for staff; validate proxy trust. See [OWASP API2](https://api-security.owasp.org/editions/2023/en/0xa2-broken-authentication/). |
| AI and external data | When enabled, prompts include child diagnosis, severity, home and nutrition context (`backend/app/routers/ai_rag.py:33-40`; plan generation uses similar context). Provider keys default empty (`backend/app/config.py:28-34`), so configured workflows were not exercised. | Approve provider terms/data handling and consent, minimize/redact prompts, test sandbox failures and clinician review, and log access without leaking prompts. |
| Notifications/realtime | Session notifications/email use in-process FastAPI background tasks (`backend/app/routers/sessions.py:43-58`) and Socket.IO has no shared message bus (`backend/app/realtime.py:15`). A restart or multiple workers can lose or partition delivery. | Use a durable queue/outbox and shared realtime adapter if notifications are relied on; test retry/idempotency. |
| Scale and availability | Collection routes call `.all()` without pagination; child serialization performs extra queries per child (`backend/app/routers/children.py:44`, `backend/app/serializers.py:23-31`). Rate-limit `_hits` keys are retained in process (`backend/app/main.py:44,74-78`). | Add pagination, query profiling/indexes, bounded limiter state, and load tests with representative centers. |
| API contracts | Approximately 55 handlers accept untyped `dict` bodies (`data:dict=Body(...)`), limiting OpenAPI request validation and client generation. The 139-route sweep tests routing/auth errors more than valid business workflows. | Add typed request/response schemas and an endpoint matrix with valid GET/POST/PATCH/DELETE fixtures and permission assertions. |
| Release engineering | Backend tests use SQLite; no PostgreSQL/pgvector deployment test, tested backup restore, dependency scan, or CI gate was found. Dependencies use ranges and mutable base image tags (`backend/requirements.txt`, `backend/Dockerfile`, `docker-compose.yml`). A future Alembic revision will fail readiness until `backend/app/main.py:88-95` changes its hard-coded expected revision. | Pin/review dependencies and image digests, run CI on every change, test migrations and rollback on PostgreSQL, and make readiness migration-aware. |
| Product completeness | A fresh center dashboard displayed; activity history is explicitly unavailable (`naivisense/lib/features/center_head/widgets/recent_activity_section.dart:33`). Only that role/screen was spot checked in a browser. | Complete or remove promised flows and run scripted acceptance across all six roles on the launch build. |

## Release gate to reach a defensible go decision

1. **Close the reproduced authorization and payment defects.** Add regression tests using two centers, two staff members within one center, assigned/unassigned children, a parent, and every collection/detail/mutation/media route. Require explicit 403/404 outcomes and sanitized response fields. Prove parents cannot forge settlement.
2. **Repair the web session model and account flow.** Verify logout, refresh rotation, expired sessions, password recovery, enrollment/verification, abuse limiting, staff MFA, and browser security headers in the actual hosted frontend.
3. **Deploy a production configuration to staging.** Use PostgreSQL/pgvector and real migrations, production secrets, stable HTTPS, private network boundaries, monitored logs/metrics, and durable uploaded-media storage. Prove clean install, upgrade, backup restore, and rollback.
4. **Validate clinical/privacy workflows.** Confirm child consent and access policy, retention/deletion, media authorization, AI provider terms and prompt handling, clinician review, and incident/operational ownership before real patient data.
5. **Broaden functional coverage.** The Flutter suite is now green after the clock fix. Execute valid-data v1 workflows per feature and role on staging, including error/retry and external-provider sandbox cases. Run performance and security testing with realistic data volumes.

**Safe current use:** a private demonstration with synthetic data on the local server. Do not treat the Quick Tunnel or the current Compose defaults as the launch endpoint. A launch decision should be revisited only after the above blockers are fixed and the staging evidence is recorded.
