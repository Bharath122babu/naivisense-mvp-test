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

## Live PostgreSQL activation

The public app was switched to managed PostgreSQL after the rehearsal and CI
backend/PostgreSQL gates passed. SQLite fallback is disabled with
`REQUIRE_POSTGRES=true`; the former SQLite file is retained only as a frozen
rollback backup. Before public exposure, the candidate API verified 17 logins,
nine parent scopes and 18 cross-child denials. Business counts matched before
and after: 17 users, 10 children, 301 sessions and 30 assessments.

The VM was snapshotted and resumed with the PostgreSQL configuration. Public
readiness reports `0008_centre_membership`, and all 17 public account checks
passed after resume. Access/refresh-token signing keys and the OAuth state key
were rotated; phone numbers and passwords were preserved. The field-encryption
key was preserved. Temporary migration-owner credentials were removed before
the API started; it uses the restricted database role.

CI application commit `ed2156c96bac4a424250b434de9794a13901f33d` passed
[the complete pipeline](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/38967418727),
including PostgreSQL 16, 17 and 18 with Redis, backend audits, Flutter, Android,
container recovery and packaging. Each PostgreSQL suite passed 333 tests with
zero failures/errors/skips. The earlier added transfer test had a schema
isolation mistake; explicit schema translation fixed it, and five targeted
transfer tests also passed against the actual managed PostgreSQL 18 service.

## Private media integration

An owned private Vercel Blob store, `naivisense-team-media`, was provisioned in
Singapore after verifying the account remains on Hobby. A real provider probe
confirmed authenticated write/read, metadata and readiness; anonymous access
returned HTTP 403. No referenced uploaded media existed at the initial inventory.

The conditional `vercel_blob` backend writes validated upload bytes privately
before committing their database record. It reserves durable orphan cleanup
first. A failed cloud write cannot become a successful video record. Playback
authorizes the database relationship before fetching missing cache bytes;
downloads use bounded temporary files and atomic cache replacement. Existing
FileResponse range behaviour is retained, and cleanup removes both cloud and
cache copies after reference checks. Video URLs remain stable if the cache
directory changes. No cloud read-write token is returned to the app client.

The optional SDK is pinned in the backend lock. A private `_health` object must
be provisioned before enabling the backend. Readiness probes are cached for
15 minutes to bound provider requests. A provider outage produces a retryable
storage error; it never silently changes to local-only uploads. Rollback tooling
refuses an image that cannot read the active private media backend.

Private Blob media was activated on the public VM after all 17 account checks,
nine parent scopes and 18 cross-child denials passed. An actual endpoint upload,
private provider read-back, anonymous and other-parent denial, cache-loss
rehydration, HTTP 206 playback and cloud/cache deletion passed. The temporary
probe video was removed. Hobby quotas remain
finite; the provider pauses storage at its free limits rather than billing
overages. See [Vercel Blob limits](https://vercel.com/docs/vercel-blob/usage-and-pricing).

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

The cloud launcher also validates its private configuration before starting or
accepting a running API. A missing `.env`, a SQLite URL, disabled PostgreSQL
requirement or missing private-media credentials now stops startup. Losing the
configuration must never reopen the preserved old SQLite backup or accept
local-only uploads. The deployed guard passed a real snapshot/resume readiness
check; negative configuration cases are covered separately.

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
to PostgreSQL and private Blob protects clinical records and media independently
of the app VM; it does not make the app always available. Native Vercel Functions
need a separate upload/background-delivery compatibility review before cutover.
Existing video uploads must not be reduced to a smaller limit without a working
replacement upload flow.

## Follow-up tickets and acceptance

### Managed recovery workflow

`managed-backup.yml` runs daily at 20:30 UTC (02:00 IST) and supports manual runs.
It uses a separate read-only PostgreSQL login, an exported repeatable-read
snapshot and PostgreSQL 18 `pg_dump`. The dump, referenced private media and
field-encryption recovery key are encrypted with a separate AES-256-GCM key.
The backup key and read-only database credentials are CI secrets; they are not
installed on the application VM. The source connection verifies the provider's
certificate and hostname.

Before publication, a newly created isolated PostgreSQL 18 container must restore
the dump and match every table's row count and content hash against that frozen
snapshot. Every referenced media object's recovered length and checksum must
match too. The drill never starts restored application or email workers, accepts
no restore destination URL and removes only the container it just created.
No successful receipt is written if cleanup fails. Only encrypted components,
the authenticated manifest and a non-sensitive restore receipt become a private
GitHub artifact; no plaintext data or environment files are uploaded.

This free test backup destination has a 128 MiB bundle cap and two-day artifact
retention. A larger bundle fails before publication rather than silently omitting
media. GitHub artifact quotas and scheduled-job delays still apply. These limits
are suitable for the current small test dataset, not a production retention
policy.

Actual [managed recovery run](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/38973177275)
passed: 46 tables / 7,637 rows and one real temporary uploaded object restored,
with every table fingerprint and media checksum matching its source snapshot.
The artifact was downloaded separately and authenticated with the protected
recovery key. The fixture was subsequently removed; its cleanup job and actual
cloud-object deletion passed. Business counts remain 17 users, 10 children,
301 sessions and 30 assessments. Extra backup rows include audit/auth/job state.

The backup's separate role needs SELECT on tables and sequences, without INSERT,
schema creation or sequence USAGE. The first real export exposed the missing
sequence read permission; the first restore exposed an existing `public` schema.
Both were corrected and the failed runs remain visible. The restore now skips
only the archive's CREATE SCHEMA entry; all data, constraints, indexes and
sequence state remain selected. Upstream PostgreSQL diagnostics are encrypted,
not printed to shared logs.

Backup failures now open one incident in the owner's private repository and a
verified recovery comments/closes it. A real [rehearsal incident](https://github.com/Bharath122babu/naivisense-mvp-test/issues/1)
was opened and closed. The rehearsal exposed eventual consistency in issue
listing; recovery now looks up the known incident directly and verifies closure.
This proves delivery to GitHub, not receipt by a human or email/pager delivery.
Continuous application monitoring and an acknowledged on-call route remain
pending.

| Ticket | Required result | Dependency/status |
| --- | --- | --- |
| DATA-1 | Live app uses restricted managed PostgreSQL; data and accounts verified after restart | Deployed; public 17-account checks passed after snapshot/resume |
| DATA-2 | Free Redis TLS + pub/sub + scoped socket delivery verified | Actual provider consent pending |
| MAIL-1 | Received real recovery email and one-use reset succeeds | Verified SMTP sender unavailable; Resend requires an owned domain |
| MEDIA-1 | Media survives app-host replacement; authenticated access and range playback preserved | Deployed; actual upload/cache-loss/range/access/delete checks passed |
| OPS-1 | Encrypted off-host backup, fresh restore, delivered outage/recovery alerts and rehearsed rollback | Daily managed backup/actual restore and GitHub backup-alert rehearsal passed; continuous app monitoring/on-call receipt and post-promotion rollback remain pending |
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
