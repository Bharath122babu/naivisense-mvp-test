# NaiviSense security release candidate — 1 October 2026

**Release decision: local release candidate; production launch is not yet approved.**

The reproduced application defects below have been corrected. A hosting provider, domain and recovery email service have not been supplied. Docker, PostgreSQL staging and an Android SDK are unavailable on this machine. Those checks cannot be recorded as passed.

## Corrected defects

| Area | Change | Evidence |
| --- | --- | --- |
| Same-center child disclosure | Shared assignment/parent scope for alerts, concerns, diet requests, attendance, payments, verification, AI drafts and videos; detail/mutation checks use the same policy. | Tests use two families and two therapists in one center, including allowed head access and denied therapist access. |
| Private media | Video downloads enforce child access; child footage cannot be assigned to a different child; only uploader/head can edit; storage paths are omitted. | A real synthetic media file is readable by the head and forbidden to the other therapist; reassignment is denied. |
| Private fields | Parent reviews omit admin notes; staff profiles omit encrypted mail passwords. | Private-field regression tests. |
| Forged payment settlement | New records are pending. Parents cannot supply settlement/provider fields. Only heads can reconcile, with audit entries and unique provider identifiers. | Forged paid/refunded/provider requests denied; legitimate settlement succeeds; duplicate provider identifier rejected. |
| Browser credentials | HttpOnly, SameSite=Strict cookies; Secure in production. Browser JSON and browser storage contain no access/refresh tokens. Legacy storage keys are removed. Native clients retain secure-storage bearer sessions. | Cookie/CSRF regression tests and Flutter tests. |
| Session revocation | Access tokens reference a persisted session; logout, reset and user deletion revoke sessions. Restoring an account does not restore old sessions. Socket connections are revalidated before events; refresh reconnects sockets with current credentials. | Logout/reset/deletion tests; native HTTP contract tests. Complete production socket lifecycle testing remains a staging gate. |
| CSRF | Cookie writes require the web client header and a matching origin; cross-site requests are denied. | Missing/wrong origin rejected; legitimate refresh/logout succeed. |
| Abuse controls | Atomic database rate counters for authentication/recovery, account limits, bounded request streams and request timeout; capped in-memory general limiter. | Shared-session rate-limit test and chunked-body limit test. Production initially uses one API worker. |
| Signup | Production public center signup requires email verification. Verification links expire and are single-use. Legacy public enrollment bypass is blocked in production. | Registration → denied login → verification → successful login; link reuse denied. |
| Passwords | Production new passwords require 12–128 characters. Passwords retain spaces exactly, including staff enrollment. Reset revokes existing sessions. | Existing recovery tests and production registration tests. Existing accounts need password review/rotation before launch. |
| Calendar permissions | Therapists can update/delete only events linked to their own sessions. | Unrelated event requests are forbidden before calling Google. |
| Guardian consent | Production enrollment requires a recorded confirmation, guardian designation and timestamp. External AI child context requires a separate opt-in. Consent changes are head-only. | Enrollment/AI consent regression tests; UI exposes the optional AI permission. This records an assertion; it does not verify a guardian signature or replace an approved privacy policy. |
| Logs/audit | API access/mutations are audited without bodies; payment reconciliation is separately audited. Clinical AI content and exception SQL parameters are omitted from telemetry. Runtime DB role cannot update/delete audit rows. | Local audit writes and payment tests; PostgreSQL role restrictions need staging verification. |
| Deployment | Separate production Compose, HTTPS Caddy ingress, private DB/API ports, owner/runtime DB separation, non-root API, read-only container, migration/health checks, strict configuration and pinned Python packages. | YAML parsed locally; actual Docker/PostgreSQL deployment is not verified. |
| Frontend session errors | Router remains stable across auth updates; recovery links work while signed in; password reset clears revoked client state; refresh retries cannot hang; temporary refresh failures preserve credentials; failed logout reports failure. | Flutter tests/analyzer/build; local browser login/recovery rendering. |

## Automated evidence

- Backend tests: 56 passed on the project virtual environment after upgrading cryptography.
- Flutter tests: 649 passed, including the additional logout failure regression test.
- Flutter analyzer: zero errors, 53 warnings/informational diagnostics. These are not represented as a clean lint result.
- Live localhost API: four GET, three POST, three DELETE operations passed, with synthetic records and role checks.
- Route audit: 101 unique frontend API contracts match 143 backend operations; no unmatched contracts. The all-role boundary audit checks every operation with missing/invalid input. This is not a complete valid-data journey for every optional integration.
- Static frontend source audit: 397 Dart files, no import/package/role-route problems.
- Schema source audit: 36 ORM tables match baseline plus incremental migrations; vector dimensions 768. This does not substitute for executing PostgreSQL migrations.
- Python audit: vulnerable cryptography 46.0.7 upgraded to 50.0.2; pinned package scan reports no known vulnerabilities.
- Dart OSV audit: 142 hosted packages, no reported vulnerabilities. Database scans have coverage limits and do not prove absence of vulnerabilities.
- Browser: rebuilt login and recovery pages rendered under CSP; recovery navigation succeeded without browser errors.

## Required launch gates

1. Supply the actual domain, hosting and SMTP settings, then follow [the deployment runbook](PRODUCTION_DEPLOYMENT.md). Use production configuration; the localhost/quick-tunnel launcher is development-only.
2. Execute migrations on PostgreSQL and run the staging schema/role check. Resolve duplicate historical payment provider IDs before migration 0003. Review existing center heads that were created through legacy registration.
3. Verify real HTTPS cookie flags, expiry/refresh/logout across multiple browser tabs, password-reset delivery and one-time links, and Socket.IO disconnect/reconnect after reset/logout/refresh.
4. Configure encrypted volumes and encrypted off-host backups for both PostgreSQL and uploads. Restore into an isolated staging environment and verify a child record and protected media. Keep the field-encryption key with secure key backups; changing it without re-encryption makes existing credentials unreadable.
5. Set monitoring for 5xx/429, failed email delivery, failed audit writes, database/disk limits and backup failures, and confirm alerts reach the operator. Account email sending is synchronous with resend support; session email notifications still use background tasks and need durable delivery if they are operationally essential.
6. Approve privacy/consent wording, retention/deletion rules, operator access and incident handling for children's health data. No legal compliance certification is claimed.
7. Keep AI/Google disabled until actual credentials, provider agreements/consent, OAuth security review and valid integration journeys are verified. Manual payment reconciliation is available; there is no verified provider checkout/webhook settlement flow.
8. Run representative load tests with realistic volumes. Several lists still return complete collections and contain repeated child queries; pagination and batched loading are necessary before claiming support for large centers. Multi-worker Socket.IO requires a shared broker and routing changes.
9. Build, sign and device-test the Android release if Android is part of launch. Web build/tests do not prove Android release behavior. Admin MFA, independent penetration testing and an incident-response drill remain recommended hardening work.

The code fixes do not establish that an attacker has compromised any account. They close demonstrated weaknesses; they cannot guarantee that every possible attack or frontend bug has been eliminated.

Reference guidance: [OWASP session management](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html), [OWASP CSRF prevention](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html), [OSV API](https://google.github.io/osv.dev/api/).
