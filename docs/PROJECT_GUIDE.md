# NaiviSense project guide

This is the maintained reference for the current source. Change history and test
receipts belong in Git commits, pull requests and GitHub Actions artifacts.
Defaults come from `backend/app/config.py`; the required database revision comes
from `backend/app/schema_version.py`. Historical reports are not startup instructions.

All ongoing backend decisions, implementation work, necessary refactors and
acceptance tracking belong in [BACKEND_PLAN.md](BACKEND_PLAN.md). Its access and
API/care workflow sections accompany the database, AI, caching and production
sections. Field dictionaries and route inventories are supporting references.

## Project structure

| Location | Responsibility |
| --- | --- |
| `backend/app/main.py` | ASGI application, middleware, errors and health checks |
| `backend/app/routers/` | Domain HTTP endpoints under `/api/v1` |
| `backend/app/services/` | Business rules, provider adapters, jobs, cache and storage |
| `backend/app/models.py` | ORM schema; ownership/security/validation guards are beside it |
| `backend/alembic/` | Ordered migrations; never delete applied migrations |
| `backend/scripts/` | Backend administration, import and route/schema audits |
| `backend/tests/` | Backend/integration regression tests |
| `backend/fixtures/` | Synthetic child data and optional example RAG knowledge |
| `naivisense/lib/`, `naivisense/test/` | Flutter application and unit/widget tests |
| `naivisense/assets/`, platform folders, `web/` | Runtime assets and native/web build definitions |
| `tools/` | Local launch, builds, packaging, CI verification and recovery |
| `deploy/`, `.github/` | Hosting/configuration templates and automated workflows |

The backend is split by domain. Build/backup utilities are executable infrastructure,
not API business logic, and remain outside `app`. Regression tests, dependency locks,
native JSON asset catalogs and font licences are required files. They are not old
probe reports. SDKs, caches, private state and generated builds stay outside Git.
A packaged full-stack ZIP includes a freshly built web frontend.

Shared UI styles live in `core/theme`, with the bundled Inter font used through
`NaiviIntro`; interface text does not require a font download. Action colors and
control borders have contrast checks. Buttons retain their labels while loading,
forms respect system text scaling once, and compact/large-text layouts scroll.
Screen regression checks cover every public screen plus child tabs at 320/390/768/1280
widths, including 200% text. Progress charts have expandable measurement lists;
missing scores stay unrecorded, and lines connect measured points without smoothing.
Keep controls at least 48 logical pixels where space permits; avoid fixed-height
cards or navigation buttons that clip translated or enlarged labels. Regression
coverage includes small screens, keyboard insets and 200% text.

The payments screen displays the backend's summary fields and keeps paise precision.
Recording a refund requires confirmation and explicitly describes a manual ledger
update; it does not initiate a bank/payment-provider transfer.


## Development and configuration

Tested toolchains: Python **3.13**, Flutter **3.47.5**, Java **17** for Android.
For a smaller phone-test APK, use `tools/build_test_apk.ps1 -ServerUrl https://your-host -Optimized -Arm64`.
For same-network testing only, supply an HTTP private IPv4 origin with `-Optimized -LanTest -Arm64`.
This uses the existing test key and permits HTTP only to that explicit private host;
normal production builds still require HTTPS and production signing. The computer
must remain running, and the phone must be able to reach it on the same network.
CI covers PostgreSQL 16/17/18 with pgvector and Redis 7. From the project root:

```sh
python tools/run_local.py
python tools/run_local.py --api-only
python tools/run_local.py --port 8080
```

The launcher creates `.venv-local`, installs `backend/requirements.lock`, and keeps
development-only configuration/database state in ignored `.local`. A configured
`.local/database.env` selects PostgreSQL with automatic schema creation disabled.
`.local/database.required` prevents fallback after loss of that profile.
Fresh development checkouts without a profile retain the SQLite fixture workflow.
The app, API
and Socket.IO share `http://127.0.0.1:8000`; interactive API docs are at `/docs`.
SQLite is for isolated development/tests. PostgreSQL with pgvector is the final
production database. The reference deployment uses PostgreSQL 17 and CI covers
16/17/18. Explicit `REQUIRE_POSTGRES=true` and `REQUIRE_MANAGED_DATA=true` database
requirements apply before engine creation in every environment. Production uses
Alembic, separate migration/runtime roles and no SQLite fallback.

Flutter can be on `PATH`, at `~/.naivisense/toolchains/flutter-sdk`, or in the
older `.local/flutter-sdk` location. Android test builds also discover
`~/.naivisense/toolchains/android-sdk`, with `.local/android-sdk` as a fallback.
Installed SDKs are machine tooling, not application source.

Use `--tunnel` with cloudflared/ngrok for a temporary public development preview.
Quick-tunnel addresses change. A clean Git checkout must build the web app first.
Release ZIPs already contain web output: use `start_prebuilt_local.bat` or
`python tools/run_local.py --no-build`. The `start_local`/`start_tunnel` wrappers
call the same launcher.

For manual backend setup, create/activate a virtual environment and install
`backend/requirements.lock`. Set configuration before migrations/startup, then:

```sh
cd backend
python -m alembic upgrade head
python scripts/serve.py
```

`backend/.env.example`, `deploy/.env.production.example` and
`deploy/managed-test.env.example` are configuration templates. Keep real `.env`,
signing keys, credentials, runtime databases, uploads and private account sheets
outside Git/ZIPs. Preserve the field-encryption key with encrypted backups;
existing ciphertext cannot survive an arbitrary key change.

## Accounts, sessions and authorization

Public centre signup is disabled. After commercial onboarding, a platform
administrator uses **Centres → Add centre** (`POST /users/center-heads`) to create
an active centre and its unique centre ID. The head receives a private, seven-day
invitation to choose a password; creating a centre never replaces the operator’s
session. The API requires platform-admin authentication in every environment.
Existing pending centres can still be reviewed through the approval queue.
Parents/staff are invited by their centre, or apply using its code and wait for approval. A centre code routes
a request; it is not a password or automatic access grant. Recipients choose
their own password. Children are care records linked to parents and clinicians,
not independent public-signup identities.

Parents are family-scoped; clinicians are assignment-scoped unless their role
explicitly permits more. The server checks role/centre/child access for HTTP,
media, chat and Socket.IO rooms. Caller-supplied IDs/names do not grant access.
Access/refresh tokens are separate, refresh sessions rotate, and reuse is rejected.
Logout/account switches must clear previous-family client and socket state.

Bootstrap privately with `tools/create_local_admin.py` for local preview or
`backend/scripts/create_platform_admin.py` for a configured backend; use password
prompts. Local demo seeding also requires a signed-in administrator token in
`NAIVISENSE_OPERATOR_TOKEN`; it cannot create a centre anonymously. Sessions support controlled booking/completion, private notes and published
parent guidance. Feedback requires the eligible parent and session lifecycle.
Clinical edits use revision checks and encrypted/audited history. Payment entries
are manual records, not proof of external settlement.

## Request, database and cache architecture

Flutter uses Dio REST and authenticated Socket.IO with one backend origin.
Domain routers share `/api/v1`; route count is not connection count. Scale using
measured request rates, pools and worker budgets. There is no 250-account ceiling.

PostgreSQL owns care records, identity, revisions, jobs and audit state; pgvector
stores 768-dimensional knowledge embeddings. Alembic is the only PostgreSQL schema
lifecycle. Plan replacement, token rotation and scheduling have database concurrency
guards. Pools across all workers/replicas must fit `DATABASE_CONNECTION_BUDGET`
including the operator reserve; startup rejects invalid combinations.

Request admission bounds active work and reserves write capacity before costly
parsing/thread/database work. Redis token buckets and auth protections bound request
rates; daily AI quotas are durable in PostgreSQL. API/auth/upload/AI controls are
separate configurable policies, not promises about supported user population.

Writes atomically increment centre/child/resource revisions and queue authorized
durable events. Flutter invalidates affected reads, ignores duplicate/older events,
refreshes stale active screens and clears caches on account changes. Redis is shared
transport/rate state, not the care-record authority. Production multi-worker sockets
require shared Redis. Fallback/availability is explicit. Add server result caching
only after measuring a real hotspot.

Media always rechecks authorization. Private Blob or durable filesystem stores
content; a bounded local cache handles safe range playback, shared misses and eviction.
Cache content can be regenerated; uploads, metadata and encryption keys cannot.
Provider waits release read transactions, then recheck access/record revisions.
Creates use actor-scoped idempotency keys; uncertain retries preserve that identity.
Lists page with `offset`/`limit` and continuation headers. Errors use
`error: {code, message, details, retryable}` plus a request ID, without private payloads.

## AI, speech and Calendar

Gemini is configured by `GEMINI_API_KEY`, `GEMINI_MODEL` and
`GEMINI_EMBEDDING_MODEL`; inspect `config.py` and `/ai/status` for current selection.
Missing/rejected credentials return explicit errors. Renaming a key file does not
repair authentication. Changing embedding space requires re-embedding the corpus.

Clinician chat uses an explicit child ID or authorized full-name selection.
Mentioning another child in a question keeps the current selection. The Change
child action resolves current authorization and clears the previous conversation
after a successful switch. Cancelling preserves the draft. Duplicate names require
the correct profile. Parent chat binds to the parent's selected child and reads
published home/diet plans, parent-visible progress, upcoming appointments and
caregiver guidance. Private clinician notes/draft plans stay outside parent context.
Gemini reference embeddings require separate operator approval and child-specific
provider permission.

Answers use authorized record context and cited source labels. Knowledge retrieval
is centre/audience scoped; suggestions are not diagnoses or approved care changes.
Structured plans require clinician approval. Provider concurrency is bounded across
workers. Retryable `409 AI_CONTEXT_CHANGED` rejects an answer when care records
changed during generation; never return that stale answer. Speech input uses a
device speech service and reviewed transcript. TTS is disabled; there is no backend
audio-transcription service.

Calendar uses browser OAuth with a **Web application** client, not an Android client
ID alone. The centre head authorizes the centre Google account. Offline credentials
are encrypted, and the integration uses `primary` with `calendar.events`, `openid`
and `email` scopes. Configure the final
`https://YOUR_ORIGIN/api/v1/google/callback`, enable Calendar API and allow test users
while consent is in testing. `scripts/configure_google_calendar.py --help` describes
private configuration. App login remains phone/password; the APK refreshes Calendar
state after browser return. Real consent/event synchronization still needs acceptance.

## Synthetic data

`backend/fixtures/naivisense_seed.json` is retained as importer/test input;
`backend/fixtures/knowledge/` contains optional home/diet knowledge examples.
These are not live databases. The importer refuses to replace an active database.
For an already configured private team-test directory, from `backend`:

```sh
python -m scripts.import_sdg --seed fixtures/naivisense_seed.json --data-dir PRIVATE_TEST_DIR --output PRIVATE_TEST_DIR/sdg-staged-new.db
```

Validate the new staging database before explicit activation. This CLI does not
import into production PostgreSQL. Reusable logic is in `app/services/sdg_seed.py`;
generated credentials stay private. Synthetic expansions/score proxies are test data,
not measured outcomes. `tools/migrate_sqlite_to_postgres.py` is the separate guarded
migration utility: inspect `--help`, back up and rehearse on isolated copies first.

## Verification and releases

Run in the configured Python environment, from the repository root:

```sh
python -m pytest backend/tests -q
python backend/scripts/audit_routes.py
python backend/scripts/audit_schema.py
python tools/audit_frontend.py
python tools/audit_dart_dependencies.py
cd naivisense
flutter pub get --enforce-lockfile
flutter analyze --no-fatal-infos
flutter test --no-pub
cd ..
python tools/build_web.py
python tools/package_release.py --output releases/NaiviSense-source.zip
```

SQLite skips infrastructure cases; CI requires all integration cases on real
PostgreSQL/Redis without skips. The web builder records source/output fingerprints;
packaging refuses stale output and excludes secrets, databases, caches, SDKs, nested
releases and local state. Keep distributables in ignored `releases/`. Build Android
with explicit `NAIVISENSE_API_BASE_URL`/`NAIVISENSE_SOCKET_URL` defines. An emulator can
use `http://10.0.2.2:8000`; public builds use HTTPS. `build_test_apk.ps1` retains the
MVP signing identity; `build_android.py` requires production signing properties.

| Workflow | Purpose |
| --- | --- |
| `release-checks.yml` | Backend/audits, PostgreSQL 16/17/18 + Redis, Flutter/web, recovery, Android and packaging |
| `production-verification.yml` | Reusable isolated mixed capacity test with media, sockets and simulated AI |
| `deploy-production.yml` | Manual exact-commit production promotion |
| `managed-backup.yml` | Managed export, isolated restore and incident reporting |
| `clinic-pilot-backup.yml` | Separate current-database backup, private off-host publication and downloaded restore; schedule explicitly gated |

The **CI quality gate** rejects failed/cancelled/skipped required tests. Packaging
also requires Android signature/package verification and extraction of the actual
source ZIP. PR capacity uses 50 synthetic users/30 seconds; full delivery uses
250/600 seconds. Every status and explicit retryable AI safety/overload rejection
is reported. These are CI scenarios, not live-host/phone/real-Gemini guarantees.
Actions are SHA pinned and Dependabot proposes updates.

Private/free GitHub cannot enforce protected-branch rules. Use the procedural
exact-commit guard; it never uses an admin bypass:

```sh
python tools/ci_gate.py merge --pr NUMBER --run-id SUCCESSFUL_RUN
python tools/ci_gate.py merge --pr NUMBER --run-id SUCCESSFUL_RUN --execute
```

Default Android profile `mvp` preserves the test certificate and `.debug` package.
Explicit production builds run only on main, use the independent certificate and
`com.naivisense.naivisense`, reject temporary origins and receive no MVP wake URL.
Configure `PRODUCTION_ANDROID_*` signing secrets/variables and final
`PRODUCTION_API_BASE_URL`/`PRODUCTION_SOCKET_URL` privately. MVP steps do not receive
production secrets. Tag delivery creates a draft prerelease; builds do not deploy.

## Production deployment and recovery

Use an owned Linux Docker/Compose host, real HTTPS origin, private durable media,
restricted PostgreSQL role, shared Redis and verified SMTP sender. Build web output,
prepare private `.env.production` from the template, review migrations/data and
bootstrap with `python tools/deploy_production.py --env-file .env.production`.
Caddy exposes 80/443; database/Redis/API ports are private. `/health` reports liveness;
`/ready` checks dependencies/schema. Both report `release_commit` when supplied.

For subsequent delivery, configure `PRODUCTION_DEPLOY_HOST`, `PRODUCTION_DEPLOY_USER`,
`PRODUCTION_DEPLOY_ROOT`, `PRODUCTION_SSH_PRIVATE_KEY` and pinned
`PRODUCTION_SSH_KNOWN_HOSTS`. The root needs `private/production.env`, a healthy
deployment and Python venv support. Dispatch `deploy-production.yml` on main with
its full source SHA and successful production-profile CI run. It checks current
main/CI/manifest, transfers checked source, and runs locked promotion with an
encrypted pre-switch backup, exact internal/public health checks and same-schema
rollback. Schema changes stop promotion until migrations and a compatible rollback
image are rehearsed. Never automatically downgrade clinical data.

Keep a separate recoverable 32-byte hex `BACKUP_ENCRYPTION_KEY` in private process
environment. Backups pause API writers; coordinate other writers. Commands:

```sh
python tools/backup_restore.py backup --env-file .env.production --output PRIVATE_BACKUP_DIR --maintenance
python tools/backup_restore.py verify PRIVATE_BACKUP_DIR
python tools/backup_restore.py restore-test PRIVATE_BACKUP_DIR --env-file .env.production --project naivisense-drill-restore-test
```

Drills require a new isolated `-restore-test` project, authenticate every component,
check field keys and start no restored API/email workers. Retain encrypted backups
off-host and test retrieval. `nightly_backup.py`, `check_operations.py` and
`deploy/naivisense-*.{service,timer}` provide scheduled restore checks and alerts.
Templates expect `/opt/naivisense`, `.venv-ops`, `/mnt/naivisense-backups` and private
`/etc/naivisense-operations.env`; adjust paths and verify the actual remote mount,
timers and receiver before activation. Retain previous immutable images;
`tools/rollback_production.py --help` describes manual image rollback.

The managed-backup workflow uses a read-only login, frozen snapshot, encrypted
media/credential components and isolated PostgreSQL 18 restore. Its test bundle
cap/short artifact retention is not production retention. GitHub incident delivery
does not establish human acknowledgment. Keep failed-run evidence in Actions.

For the current managed database, `managed_backup.py --output NEW_PRIVATE_DIR
--publish` also uploads the fixed encrypted-component allowlist to private Blob,
downloads it and verifies a fresh isolated restore. Supply secrets through private
process configuration, including an independent `BACKUP_ENCRYPTION_KEY`,
`MANAGED_BACKUP_DATABASE_URL`, `FIELD_ENCRYPTION_KEY` and Blob credentials. Set
`MANAGED_BACKUP_EXPECTED_DATABASE` to reject an unintended source and configure
`MANAGED_BACKUP_DESTINATION_PREFIX`. Media uses `MEDIA_STORAGE_BACKEND=vercel_blob`
and the configured media prefix, or `local` with an explicit `UPLOAD_DIR` on a
trusted runner. Missing referenced files fail recovery. Metadata has a configurable
`BACKUP_MAX_METADATA_BYTES` budget, default 16 MiB; total managed bundle capacity
is separately bounded by `MANAGED_BACKUP_MAX_BYTES`.

The new workflow reads its credentials from the `clinic-pilot-recovery` repository
environment. Its daily schedule requires `CLINIC_PILOT_BACKUP_ENABLED=true` and
reviewed source on the default branch. Secondary artifacts retain seven days;
private Blob expiration and production retention need separate configuration.
`tools/verify_dependency_outages.py` performs labelled disposable PostgreSQL/Redis
stop/start and API restart checks; the release recovery job runs it too. For a
small isolated workload, use `python tools/verify_linux_capacity.py --users 50
--duration 60`. These commands do not accept live targets or send provider work.
Logs are bounded/sanitized. Inspect request IDs, not private payloads or credentials.
`backend/scripts/manage_jobs.py` lists failed deliveries; `--retry JOB_ID` retries a
specific repaired job. Email is at least once; Calendar inserts use deterministic IDs.

## Deployment status and remaining acceptance

See [PRODUCTION_READINESS.md](PRODUCTION_READINESS.md) for the final local audit,
current `0013_active_chat_threads` schema, verification evidence and open launch
gates. The source includes PostgreSQL/Redis configuration and automated Docker
recovery. The current local app uses the isolated managed `naivisense_current`
database on PostgreSQL 18 at schema `0013`, with a restricted runtime role.
Its synthetic cohort was copied from a frozen SQLite snapshot with row-count and
content verification. The Vercel team connection is authorized.

The existing managed backup/restore workflow passed on 5 November for its original
database. On 6 November, `naivisense_current` passed consistent encrypted backup,
private off-host retrieval and isolated restore. Its separate read-only backup
login and scheduler credentials are configured. The workflow is included in the final
feature-branch delivery; its schedule remains disabled pending default-branch review
and deliberate activation. The existing public MVP and older
databases remain separate from the local application's current profile.

Record release acceptance against the exact source and configuration:

- Final-host migrations, Redis/TLS/pub-sub, media persistence and measured load/outage behavior.
- Received recovery email/one-use reset; real Calendar consent, authorized attendee invitations and event create/update/delete.
- Off-host retrieval/restore, acknowledged outage/recovery alerts and final-host rollback.
- Rotation of exposed test/provider credentials and final OAuth/signing configuration, preserving existing ciphertext keys.
- Physical APK install/update, centre approval/invitations, family isolation, sessions/feedback, uploads/playback, speech review, account switching/resume, token refresh, Wi-Fi interruptions, permissions and font/keyboard layout.

Maintain this guide as implementation/deployment changes. Keep current source,
one distributable release and necessary private state; retrieve history from Git.
