# Centre-controlled accounts and system review

Implementation: frontend/backend membership flow; additive migration `0008_centre_membership`. Children remain care records, without login credentials. Existing SDG records and passwords are preserved.

## Account ownership and lifecycle

1. A new organisation registers its centre-head account. It starts pending. Production also requires email verification. Platform administration approves the organisation and allocates its unique centre code; platform administration cannot read clinical records.
2. An active centre head can invite parents and clinical staff directly. The recipient sets their own password using an expiring, single-use invitation. Public deployments reject centre-selected initial passwords. Legacy temporary-password test accounts retain their existing forced-change behavior.
3. Alternatively, a parent or clinician enters the centre ID, name and contact details on **Request to join your centre**. This creates a temporary application, not a user account, login token, child record or care permission. Centre IDs identify organisations and are not secrets.
4. The centre head reviews **Settings → Review centre membership requests**, verifies the applicant and contact details outside the application, then approves or rejects. For clinicians the centre verifies qualifications and selects the approved clinical role. Applicants cannot self-grant a privileged role. An unspecified “trainee” is not introduced as an independently privileged role.
5. Approval atomically creates an invitation-only account, profile and invitation. Only the authenticated centre head receives the private invitation link; email delivery also uses the existing outbox when configured. The head can share it privately without SMTP. Applicant status receipts never reveal invitations or authenticate anyone.
6. The recipient opens the invitation, chooses a password and signs in using their normalized mobile number. Centre membership comes from the stored account, not a caller-supplied centre ID or role. Invite links expire after seven days and cannot be reused. The existing resend flow invalidates old links.
7. The centre enrolls each child under a parent and assigns therapists. Membership approval never automatically exposes any existing child. A parent sees only their own children; a therapist sees assigned children, according to existing role permissions. Ordinary therapists and parents cannot create accounts or enroll children.
8. Soft deletion revokes sessions. Centre suspension blocks care access and revokes existing sessions. Password change revokes previous sessions. Existing access/refresh tokens remain bound to the password and a non-revoked session.

## Request safety and retention

- Separate application table with bounded fields; no password, child health details, arbitrary role, or caller-selected tenant stored from an application.
- Submission: 10 attempts/IP/day, 3/phone/day, 100/centre/day; at most 100 pending applications per centre. Duplicate pending applications for the same centre/phone are also prevented by a unique database index.
- Pending applications expire after seven days. Decided applications and their private receipts expire after 30 days. The hourly worker removes expired applications; submission also cleans expired records. These are retention limits for applications, not automatic deletion of care records or registered organisations.
- The random private receipt is stored only as a hash. Status is checked with a POST body, never a URL query. Responses reveal only status and a generic next step. Losing the receipt requires contacting the centre.
- Centre registration on public HTTPS deployments: 5 attempts/IP/day and 100 globally/day, in addition to existing auth limits. Direct invitation/approval enrollment: 30/centre/minute and 300/centre/day. Decisions also have a 30/head/minute limit; status checks 30/IP/minute.
- Expired and already-decided requests cannot be approved. Same-centre database locking and atomic transactions prevent concurrent approvals from creating multiple accounts. Rate-budget commits occur before locks, never inside the approval transaction.
- Auth request bodies are limited to 16 KiB, including chunked bodies. Other JSON remains bounded to 1 MiB; multipart uploads retain separate size, timeout and concurrent-spool limits.
- `Retry-After` now reflects the remaining counter window, including daily limits. Invalid requests consume abuse budgets too. Shared networks may share IP budgets; centre approval remains necessary because limits do not prove identity.

## Routes and request handling

New resources: `POST /auth/join-requests`, `POST /auth/join-status`, `GET /centre/join-requests`, `POST /centre/join-requests/{id}/decision`, all under `/api/v1`.

The application remains a modular FastAPI backend. Parent, child, centre and clinician permissions are enforced within resource handlers. Business requests do not pass through `/health`. Reducing the service to four giant routes would not reduce database work or concurrent requests.

Every `/api/` request except CORS preflight passes through a general limiter: default 180/IP/minute for anonymous requests, 600/authenticated-user/minute. Login additionally limits failed attempts by account/IP and account. Authentication uses the same resolved client IP as general limits. Proxy headers are trusted only when explicitly configured; deployment ingress must control those headers before enabling trust.

Redis provides shared atomic counters when configured, and fails closed with 503 on a Redis outage. Without Redis, database upserts provide shared counters. Counters commit independently of business transactions. The current free demo uses the database fallback; it does not have Redis caching enabled.

Socket.IO is a separate transport. This change adds connection attempts capped at 60/IP/minute and 20/user/minute, room-join attempts at 60/user/minute, and a 16 KiB incoming transport message limit. Socket identity and centre status are revalidated; clients can join only their own room. Provider ingress still owns connection-level and network-level denial-of-service controls.

## Caching, queues and capacity

- Private API responses use `Cache-Control: no-store`. Do not cache login responses, invitations, approval decisions or child records in a public cache. Static Flutter assets have short public caching; shell responses revalidate.
- Existing account-scoped provider state is invalidated on account change/logout; request responses are checked against the current account generation. The new application queue loads explicit 20-row pages, without generic automatic list aggregation.
- The existing durable outbox handles email, Calendar and realtime delivery. Approval commits its invitation email job with the account. There is no synchronous SMTP dependency in approval.
- Existing AI budgets, concurrency leases and role-filtered child context remain unchanged. Membership does not itself grant child assignments or bypass parent-visible guidance rules.
- The HTTP microphone policy now permits same-origin microphone access, correcting the mismatch with the existing optional STT feature. The browser/OS still asks for permission. TTS stays disabled.
- Current public test hosting remains one API worker with SQLite in a resumable free sandbox. It has no independent failover or horizontal load balancer. PostgreSQL/Redis production configuration exists but does not establish a deployed HA service.

## Deliberate limits and next system work

- Phone ownership is not automatically verified: no SMS provider has been configured. The centre must verify identity/contact details before approving or issuing an invitation. `is_verified` after activation is not a claim of SMS verification.
- One globally unique phone belongs to one current account/centre. Multi-centre employment would require a separate user-to-centre membership model and explicit centre switching; copying an account across centres is not implemented.
- Parent requests do not assert custody or attach themselves to an existing child. That link remains a centre-controlled enrollment action with guardian consent requirements.
- After approving a clinician, the head completes qualification/profile/availability and child assignments using existing management screens. Approval is not a substitute for clinical onboarding.
- Broad open recruitment may need verified contact challenges or bot controls, plus a retention policy for unapproved centre registrations. Application quotas bound this flow but do not eliminate distributed spam.
- Production work remains measured pagination upgrades for legacy lists, realistic sustained load tests, durable hosting/database/storage, restore drills, edge controls and monitoring. Fewer route names are not a scaling fix.

## Validation and release evidence

Release: **1.0.3-test / build 10**, migration **0008_centre_membership**. Updated web/backend and APK published to the existing public test deployment.

- 278 backend tests passed on disposable PostgreSQL/Redis; no skipped tests. Covers authorization, duplicate/racing applications and approvals, invitation activation/replay, expiry/retention, bounded queues/bodies, account isolation, broker behavior and migration preservation. The isolated test sandbox is removed after verification.
- 769 Flutter tests passed. Focused membership/enrollment tests cover phone/desktop layout, no centre-selected passwords, request payloads and identity-confirmation gating. Dart analysis has zero errors/warnings and 132 pre-existing informational style/deprecation findings.
- Local SQLite full run: 264 passed, 13 platform-specific skips; the corresponding PostgreSQL/Redis checks ran in the complete no-skip run. Additional focused migration/system checks passed.
- A copy of the live SQLite database was migrated before installation. A hash of all existing columns/rows in 11 care/account tables and their counts matched exactly before/after. Existing data remains: 17 users, 10 children, 301 sessions, 30 assessments, 20 home plans, 6 diet plans, 1,825 home logs, 1,142 meal logs and 2,967 verification rows.
- The live deployment passed readiness, all 17 existing account logins, role-specific data reads, parent note privacy, private draft isolation, centre-only request-queue access, invalid-receipt rejection and private-cache checks. No new live Gemini generation was needed for this account change.
- APK signature verification passed with the existing testing certificate. Package remains `com.naivisense.naivisense.debug`, version code 10. APK SHA-256: `8763bbd1fafbf504ce7d74db0847a348a286dd842a05c94f3ceb42290ead1b41`. Public download bytes match the local APK.
- APK: https://naivisense-mvp-testing.vercel.app/apk . Backend/web: https://sb-7ocbi5at5sdk.vercel.run . This remains free resumable test hosting, without a production uptime guarantee. Existing source ZIP is replaced with the matching release after a fresh web build and private-data exclusion checks.

Evidence: local `.local/membership-*.txt` logs and `.local/upgrade-2026-10-13/membership-*.json` reports. Backups and recovery snapshots are private. Physical-phone acceptance, automatic SMS verification, multi-centre membership and production HA are not claimed by these tests.
