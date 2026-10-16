# Managed data deployment — 17 October 2026

Scope: replace the public synthetic demo's SQLite database with managed
PostgreSQL, attach free Redis after provider consent, preserve all test accounts,
and prepare operations before team testing. No card or paid upgrade is authorized.
Calendar provider credentials and actual phone acceptance remain with the owner.

## Provisioned and verified

- Vercel team `team_Qxd7KvStj8C5mJrGrvgHwX8M`, existing project
  `naivisense-mvp-testing`. The Vercel connector lacks account scope; the official
  CLI's existing authenticated account successfully accessed this exact project.
- Neon resource `naivisense-team-postgres`, Free `free_v3`, Singapore. The account
  owns the resource; no temporary or unclaimed database was substituted.
- PostgreSQL 18.6 and pgvector 0.8.6. Direct connections are used for migrations;
  the application uses pooled connections with TLS certificate verification.
- Rehearsal database `naivisense_managed_test` migrated through
  `0008_centre_membership`. A frozen SQLite backup copied 45 tables / 7,347 rows,
  verified by per-table canonical content checksums, with source preserved.
- All 17 copied accounts logged in, read their permitted routes and logged out
  through the actual API on the rehearsal database. Parent rows remained scoped
  to their linked children. This was not a live-server cutover test.
- The runtime role has no superuser, database creation, role creation, replication
  or RLS bypass privileges. It cannot create tables, edit migrations or rewrite
  audit events. The migration script now supports managed owners without issuing
  an administrative `ALTER BYPASSRLS` command.

## Copy and cutover safeguards

`tools/migrate_sqlite_to_postgres.py` requires an explicitly named target host and
database, a pinned source-backup hash and separate private environment file. It
refuses a nonempty target, a stale migration revision or an active SQLite journal.
It leaves the source read-only, copies within one target transaction, respects
foreign keys and self-references, and verifies JSON, booleans and UTC timestamps.
Any failed content/constraint check rolls the entire copy back. The tool does not
change application configuration or switch the live host.

For final activation, stop API writes, back up the latest SQLite state, copy it to
the empty migrated live database and verify it. Back up the old environment and
source. Start the existing app with the restricted pooled PostgreSQL URL, verify
readiness, 17 logins and parent access, then save and resume its VM snapshot. If
startup or acceptance fails before writes resume, recover the old configuration.
After any new PostgreSQL writes, rollback must preserve those writes; never
silently switch back to an older SQLite snapshot.

`REQUIRE_POSTGRES=true` rejects SQLite and schema auto-creation in public tests.
`REQUIRE_MANAGED_DATA=true` additionally requires Redis. Keep these explicit in
the deployment environment; database outages must return retryable errors rather
than create a new empty local database. Provider `postgresql://` / `postgres://`
URLs select the installed psycopg 3 driver. Connection attempts are bounded and
SQL parameter logging is disabled.

The full managed-test template is `deploy/managed-test.env.example`. Preserve the
existing field-encryption key for copied ciphertext. Independent production keys
remain private and separate; changing that key requires verified re-encryption.

## Redis consent and remaining services

Upstash for Redis has an explicit Free plan. Requested provisioning settings are
Singapore, `autoUpgrade=false`, `prodPack=false`, `eviction=false`; no paid
fallback is authorized. Browser sign-in/provider consent is pending. A saved
browser policy blocked GitHub sign-in; it was not bypassed. Do not represent
Redis as deployed until authenticated TCP, pub/sub and application readiness
checks succeed against the provisioned resource.

The current application host is still a sleeping Vercel sandbox. Moving its data
to PostgreSQL protects database state independently of the app VM; it does not
make the app always available or provide durable media. Native Vercel Functions
need a separate upload/background-delivery compatibility review before cutover.
Existing video uploads must not be reduced to a smaller limit without a working
replacement upload flow.

## Follow-up tickets and acceptance

| Ticket | Required result | Dependency/status |
| --- | --- | --- |
| DATA-1 | Live app uses restricted managed PostgreSQL; data and accounts verified after restart | Rehearsal passed; final cutover pending |
| DATA-2 | Free Redis TLS + pub/sub + scoped socket delivery verified | Actual provider consent pending |
| MAIL-1 | Received real recovery email and one-use reset succeeds | Verified SMTP sender unavailable; Resend requires an owned domain |
| MEDIA-1 | Media survives app-host replacement; authenticated access and range playback preserved | Independent object store and transfer still required |
| OPS-1 | Encrypted off-host backup, fresh restore, delivered outage/recovery alerts and rehearsed rollback | Tooling exists; live destination/receiver deployment pending |
| CAL-1 | Final callback and real consent/create/update/delete verified | Owner will supply provider access separately |
| PHONE-1 | Actual APK walkthrough, including Wi-Fi loss/reconnection | Owner will perform physical acceptance |
| SEC-1 | Rotate exposed provider credentials; final production origin/OAuth/signing configured | Production signing prepared; provider access/final deployment pending |

Recovery email retains durable jobs, retry/backoff and explicit unavailable errors
when no sender is configured. Both implicit SMTP TLS and STARTTLS now verify the
server certificate before sending credentials; an untrusted handshake sends
neither password nor email. Delivery acceptance is separate from these tests.

The Flutter client already uses safe write retry identities, distinguishes
uncertain network failures from authentication failures, reconnects sockets with
backoff and refreshes current state after reconnection. Actual Wi-Fi interruption
acceptance remains a phone test; automated checks do not establish it.
