# NaiviSense

A care-coordination platform for child therapy centres: centre staff, clinicians, dieticians and parents work from one
system for children's records, scheduled sessions and notes, assessments, home and diet plans, progress reports,
messaging and AI-assisted drafts that a human must approve.

| Part | Technology | Hosted on |
|---|---|---|
| **Backend** (`Backend/`) | FastAPI, SQLAlchemy, Alembic, PostgreSQL + pgvector | Render (free web service + free PostgreSQL) |
| **Frontend** (`Frontend/`) | Expo / React Native (TypeScript), exported as a web app | Cloudflare Pages |
| **Android app** (`Frontend/capacitor/`) | Capacitor WebView shell around the Pages site | APK built by GitHub Actions |
| Media storage | Private bucket, S3 API | Cloudflare R2 |
| AI drafts | Gemini (consent-gated, human-approved) | Google AI |

> **Status: development source, not production-certified.** It has automated tests and a documented deployment, but no
> independent clinical-safety, privacy or penetration review. **Do not put real children's medical data into it** until
> you have done that review. See [Known limitations](#known-limitations).

---

## Contents

1. [How it fits together](#how-it-fits-together)
2. [Repository layout](#repository-layout)
3. [Roles](#roles)
4. [Run it locally](#run-it-locally)
5. [Deploy](#deploy)
6. [Build the Android app](#build-the-android-app)
7. [Daily operation](#daily-operation)
8. [Configuration reference](#configuration-reference)
9. [Testing](#testing)
10. [Known limitations](#known-limitations)
11. [Troubleshooting](#troubleshooting)
12. [Contributing and git conventions](#contributing-and-git-conventions)

---

## How it fits together

```mermaid
flowchart LR
  subgraph Clients
    B[Browser]
    A[Android APK<br/>Capacitor WebView]
  end
  P[Cloudflare Pages<br/>static Expo web build]
  R[Render web service<br/>FastAPI, 1 worker + job runner]
  D[(Render PostgreSQL<br/>pgvector)]
  O[(Cloudflare R2<br/>private media)]
  G[Gemini API]
  C[cron-job.org<br/>pings /health every 10 min]

  B --> P
  A -->|loads the site| P
  B -- "HTTPS + bearer token" --> R
  A -- "HTTPS + bearer token" --> R
  R --> D
  R --> O
  R --> G
  C --> R
```

* The web app and the APK are the **same code**. The APK is a thin shell that opens your Pages URL, plus an offline
  screen, a splash screen, the Back button and camera/photo access.
* The browser talks to the API with a **bearer token** (access + rotating refresh token). Because the two default
  hostnames (`*.pages.dev`, `*.onrender.com`) are different sites, cookies are not used.
* Every centre's data is isolated server-side by centre. Hiding a button in the app is never the access control.
* Background work (calendar sync, notices, realtime events) runs inside the API process from a database-backed job
  queue. Redis is optional (only needed for more than one worker).

---

## Repository layout

```
.
├── Backend/                FastAPI service (deployed to Render)
│   ├── app/                routers, models, services (auth, tenancy, AI, jobs, storage)
│   ├── alembic/            16 database migrations
│   ├── scripts/            serve, migrate, create_platform_admin, render_start.sh, ...
│   ├── tools/              generate_dev_env.py, route registry export, integration smoke test
│   ├── tests/              pytest suite
│   └── requirements.lock   exact versions used in production
├── Frontend/               Expo app (deployed to Cloudflare Pages)
│   ├── app/                screens (Expo Router): (auth)/ and (app)/
│   ├── src/                API client, auth, components, domain logic
│   ├── public/_headers     security headers for Cloudflare Pages
│   ├── scripts/            static contract checks + backend-routes.json
│   ├── tests/              API/contract tests (node:test)
│   └── capacitor/          Android APK shell (Gradle project, offline page, icons)
├── docs/archive/           build/audit evidence and the parity ledger from the Flutter migration
├── render.yaml             Render blueprint (web service + database)
└── .github/workflows/      android-apk.yml
```

---

## Roles

| Role | What they do |
|---|---|
| `platform_admin` | The operator. Creates centres, approves/suspends them, re-issues a centre head's invitation. **Cannot see any clinical data.** |
| `center_head` | Owns a centre: members, children, payments, reviews, settings. |
| `lead_therapist` | Sees every child in the centre; reviews other therapists' work. |
| `therapist` | Sees only the children assigned to them; sessions, notes, plans. |
| `dietician` | Diet plans and diet requests. |
| `clinical_psychologist` | Assessments. |
| `parent` | Sees only their own children; home tasks, meal logs, session feedback, chat. |

People sign in with **phone number + password**. Accounts are created by invitation: the creator gets a one-time link
and sends it to the person (see [No email](#no-email-invitations-are-shared-as-links)).

---

## Run it locally

No Docker is used. You run the database and Redis directly on your machine (or skip both with the SQLite quick start).

### Prerequisites

| Tool | Version | Notes |
|---|---|---|
| Python | 3.13 | 3.12 may work; 3.13 is what is tested |
| Node.js | 22 LTS | with npm |
| PostgreSQL | 16 or newer + **pgvector** | not needed for the SQLite quick start |
| Redis | 7 | optional; only needed if `REDIS_URL` is set |

<details>
<summary>Installing PostgreSQL, pgvector and Redis</summary>

**Ubuntu / Debian**
```bash
sudo apt install postgresql postgresql-contrib redis-server
sudo apt install postgresql-$(pg_lsclusters -h | awk '{print $1}' | head -1)-pgvector   # package name matches your PostgreSQL major version
```
**macOS (Homebrew)**
```bash
brew install postgresql@17 pgvector redis
brew services start postgresql@17 && brew services start redis
```
**Windows** — the easiest route is WSL2 with the Ubuntu steps above. Natively: install PostgreSQL from
[postgresql.org](https://www.postgresql.org/download/windows/), add pgvector from its
[releases page](https://github.com/pgvector/pgvector#windows), and use [Memurai](https://www.memurai.com/) or WSL for Redis.
Or use the SQLite quick start below.
</details>

### Backend

```bash
cd Backend
python3.13 -m venv .venv && source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements.lock -r requirements-dev.txt
```

**Option A, SQLite quick start** (no database or Redis to install):
```bash
python tools/generate_dev_env.py --sqlite      # writes Backend/.env with random development secrets
python -m scripts.serve                        # creates the schema automatically; API on http://127.0.0.1:8000
```

**Option B, PostgreSQL + Redis** (matches production):
```bash
python tools/generate_dev_env.py               # writes Backend/.env and prints the SQL below with your password
```
```sql
-- psql -U postgres
CREATE ROLE naivisense_owner LOGIN PASSWORD '<the password printed above / in Backend/.env>' CREATEROLE;
CREATE DATABASE naivisense OWNER naivisense_owner;
\c naivisense
CREATE EXTENSION IF NOT EXISTS vector;
```
```bash
python -m scripts.migrate_production           # applies all migrations
python -m scripts.serve                        # API on http://127.0.0.1:8000
```
Redis must be running because `.env` sets `REDIS_URL=redis://localhost:6379/0`. To run without it, set `REDIS_URL=` (empty).

Check it: `curl http://127.0.0.1:8000/ready` should return `"status": "ready"`.

**Create the first platform administrator** (interactive; the password is never taken from the command line):
```bash
python -m scripts.create_platform_admin --name "Your Name" --phone "+919000000001" --email "you@example.com"
```

`Backend/.env` is git-ignored. The scripts load it; real environment variables take precedence over it.

### Frontend

```bash
cd Frontend
npm install
cp .env.example .env            # EXPO_PUBLIC_API_BASE_URL=http://127.0.0.1:8000/api/v1
npx expo start --web            # opens http://localhost:8081
```
Sign in with the administrator you created, then use **Centres → Create centre** to onboard your first centre. For an
Android emulator set `EXPO_PUBLIC_API_BASE_URL=http://10.0.2.2:8000/api/v1`. Plain `http` is accepted only in development.

---

## Deploy

You will create four things, in this order: an **R2 bucket**, a **Pages project** (just to reserve its URL), the **Render
services**, then point Pages at Render. Budget about 30 minutes.

### 1. Cloudflare R2 (media storage)

1. Cloudflare dashboard → **R2 Object Storage** → **Create bucket**, e.g. `naivisense-media`. Leave it **private** (do not enable a public URL or custom domain).
2. **R2 → Manage R2 API tokens → Create API token** → permission **Object Read & Write**, scoped to that bucket. Copy the **Access Key ID** and **Secret Access Key** (shown once).
3. Copy your **Account ID** (shown on the R2 overview page).

You now have `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` and `R2_BUCKET`.

### 2. Cloudflare Pages (reserve the URL)

Workers & Pages → **Create → Pages → Connect to Git** → select this repository.

| Setting | Value |
|---|---|
| Project name | e.g. `naivisense` → your URL will be `https://naivisense.pages.dev` |
| Root directory | `Frontend` |
| Framework preset | None |
| Build command | `npx expo export --platform web` |
| Build output directory | `dist` |
| Environment variable `NODE_VERSION` | `22` |
| Environment variable `EXPO_PUBLIC_API_BASE_URL` | `https://naivisense-api.onrender.com/api/v1` *(placeholder, fixed in step 4)* |

Save and deploy. Note the final `https://<project>.pages.dev` address.

### 3. Render (API + database)

1. Render dashboard → **New → Blueprint** → select this repository. Render reads [`render.yaml`](render.yaml).
2. Fill in the values it asks for:

| Variable | Value |
|---|---|
| `PUBLIC_APP_URL` | your Pages URL, e.g. `https://naivisense.pages.dev` (no trailing slash, no path) |
| `ALLOWED_ORIGINS` | the same URL |
| `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET` | from step 1 |
| `GEMINI_API_KEY` | from [Google AI Studio](https://aistudio.google.com/apikey) (leave blank and set `AI_CLINICAL_TASKS_ENABLED=false` to disable AI) |

   Render generates the four signing/encryption secrets and the runtime database password itself.
3. **Apply.** The first deploy installs dependencies, then `scripts/render_start.sh` applies the migrations as the
   database owner, creates a restricted `naivisense_app` role (it cannot edit the audit history or change the
   schema), and starts the API as that role.
4. Open `https://<your-service>.onrender.com/ready`. You should see `"status": "ready"`,
   `"revision": "0016_calendar_status_width"` and `"private_uploads": "enabled_unscanned"`.

### 4. Point the web app at the API

In the Pages project → **Settings → Environment variables**, set
`EXPO_PUBLIC_API_BASE_URL` to `https://<your-service>.onrender.com/api/v1`, then **Deployments → Retry deployment**
(the URL is compiled into the build).

> The Content-Security-Policy in [`Frontend/public/_headers`](Frontend/public/_headers) allows `*.onrender.com`. If you
> later put the API on your own domain, add that origin to `connect-src`, `img-src` and `media-src` there.

### 5. Create the first administrator

The free Render instance has no shell, so run the bootstrap **from your own computer** against the remote database:

1. Render → your database → **Connections**. Copy the **External Database URL**. Under **Access Control**, allow your IP address.
2. Locally, in `Backend` with the virtualenv active:
```bash
export DATABASE_URL='<External Database URL>'
# export DATABASE_SINGLE_ROLE=true      # only if you had to enable single-role mode (see Troubleshooting)
python -m scripts.create_platform_admin --name "Your Name" --phone "+919000000001" --email "you@example.com"
```
   Choose a password of at least 12 characters. Then remove your IP from the access list.
3. Open your Pages URL, sign in, and go to **Centres → Create centre**. Copy the one-time invitation link it shows and
   send it to the centre head privately. They open it, choose a password, and can start enrolling members.

### 6. Keep the free API awake (cron-job.org)

A free Render web service sleeps after about 15 minutes without traffic, and the first request afterwards takes up to a
minute. Create a free account on [cron-job.org](https://cron-job.org) and add a job:

* URL: `https://<your-service>.onrender.com/health`
* Schedule: every 10 minutes
* Method: GET

Background jobs only run while the service is awake, so this also keeps reminders and calendar sync flowing.

### 7. Optional: Google Calendar

Create an OAuth client in Google Cloud, then add `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` and
`GOOGLE_REDIRECT_URI=https://<your-service>.onrender.com/api/v1/google/callback` in Render. `GOOGLE_*` values must be set together.

---

## Build the Android app

The APK is built by GitHub Actions, so nothing needs to be installed on your machine.

1. GitHub repository → **Settings → Secrets and variables → Actions → Variables** → add
   `NAIVISENSE_APP_URL` = your Pages URL (for example `https://naivisense.pages.dev`).
2. **Actions → Build Android APK → Run workflow.** Wait about 5 minutes, open the run, and download the
   **naivisense-…-apk** artifact (a zip containing the `.apk`).
3. On the phone, allow installing from your browser or file manager ("Install unknown apps"), then open the APK.

Without signing secrets this produces a **debug** APK, which is fine for testing but debuggable. For a release APK,
create a signing key once and store it as repository secrets:

```bash
keytool -genkeypair -v -keystore naivisense.keystore -alias naivisense -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 naivisense.keystore        # macOS: base64 -i naivisense.keystore
```
Add the secrets `ANDROID_KEYSTORE_BASE64` (that output), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and
`ANDROID_KEY_PASSWORD`. **Keep the keystore file safe**: you need the same key to publish updates. Pushing a tag such as
`v1.0.0` also runs the workflow.

What the app does beyond the web version: an **offline screen** with Try again (it reconnects automatically), a
**splash screen**, the **Back button** walks the app's history and only then leaves, and **camera and photo access** for
profile and child photos. The app loads the live site, so a web deploy updates the app without a new APK. Changing the
site URL, icons or native settings needs a new APK. To rebuild the icons from the logo: `cd Frontend/capacitor && npm run assets`.

---

## Daily operation

* **Deploying changes:** push to `main`. Render rebuilds the API (auto-deploy) and Pages rebuilds the web app. Database
  migrations run automatically at API start.
* **Backups (important on the free plan):** the free Render database has **no automatic backups** and **expires 30 days
  after creation**. Back it up regularly with the External Database URL:
  ```bash
  pg_dump --no-owner "<External Database URL>" > naivisense-$(date +%F).sql
  ```
  Upgrade the database to a paid plan before day 30 (Render dashboard → database → Upgrade) to keep your data. Media in
  R2 is stored separately and is not affected.
* **A member lost their password:** a centre head opens **Members**, finds the person and taps **Resend private invitation**, then
  sends the new link. For a centre head, the platform administrator uses **Centres → Issue new sign-in invitation**.
* **Rotating secrets:** changing `JWT_*` secrets signs everyone out. **Do not change `FIELD_ENCRYPTION_KEY`** once data
  exists: stored credentials and queued notices are encrypted with it and could no longer be read.
* **Logs:** Render dashboard → your service → Logs. Events are structured JSON with codes such as
  `UNSCANNED_UPLOADS_ENABLED` and `MIGRATION_FAILED`.

---

## Configuration reference

### Backend (Render environment variables)

| Variable | Purpose |
|---|---|
| `ENVIRONMENT` | `production` on Render. Enables strict validation (HTTPS origins, distinct 32+ character secrets, PostgreSQL only). |
| `DATABASE_URL` | Owner connection string, supplied by the Render database. |
| `RUNTIME_DB_PASSWORD` | Password for the restricted `naivisense_app` role (generated). |
| `DATABASE_SINGLE_ROLE` | `true` skips the restricted role (see Troubleshooting). Default `false`. |
| `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`, `GOOGLE_OAUTH_STATE_SECRET`, `FIELD_ENCRYPTION_KEY` | Signing and encryption secrets (generated, all different). |
| `PUBLIC_APP_URL`, `ALLOWED_ORIGINS` | Your Pages origin. Used for CORS and invitation links. |
| `MEDIA_STORAGE_BACKEND` | `r2` (also `local` or `vercel_blob`). |
| `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET` | Cloudflare R2 credentials. `BLOB_MEDIA_PREFIX` (default `naivisense/media`) is the key prefix. |
| `ALLOW_UNSCANNED_UPLOADS` | `true` accepts uploads without a virus scanner. Never overrides a configured `CLAMAV_HOST`. |
| `GEMINI_API_KEY`, `AI_CLINICAL_TASKS_ENABLED`, `AI_REFERENCE_PROCESSING_ENABLED` | AI features. Child data is only sent to a provider with the guardian's recorded consent. |
| `RECOVERY_SMTP_HOST/PORT/USER/PASSWORD/FROM` | Optional email. All four of host, user, password and sender, or none. |
| `API_WORKERS`, `JOBS_ENABLED`, `TRUST_PROXY` | `1`, `true`, `true` on a single Render instance. |
| `REDIS_URL` | Optional. Required only for more than one worker. |
| `UPLOAD_DIR`, `LOG_DIR`, `MEDIA_CACHE_MAX_BYTES` | Local scratch space and cache size (ephemeral on Render). |

The full list, with defaults and validation, is in [`Backend/app/config.py`](Backend/app/config.py).

### Frontend

| Variable | Purpose |
|---|---|
| `EXPO_PUBLIC_API_BASE_URL` | API address ending in `/api/v1`, compiled into the build. Release builds require `https`. Never put secrets in `EXPO_PUBLIC_*` variables. |
| `NAIVISENSE_APP_URL` | (APK build only) the Pages origin the APK loads. |

---

## Testing

**Backend** (from `Backend/`, virtualenv active):
```bash
pytest -q                              # about 20 minutes: ~580 tests on SQLite
pytest -q tests/test_optional_email.py # one file
python tools/run_disposable_integration.py   # real FastAPI + the real TypeScript API client, on a throwaway SQLite DB
```
PostgreSQL-specific tests (roles, migrations, concurrency) are skipped unless you point them at a **disposable, migrated**
database whose name ends in `_test` (the owner needs `CREATEROLE` and `CREATEDB`, and the `vector` extension installed):
```bash
export NAIVISENSE_TEST_POSTGRES_URL=postgresql+psycopg://owner:password@127.0.0.1:5432/care_test
DATABASE_URL=$NAIVISENSE_TEST_POSTGRES_URL python -m alembic upgrade head
pytest -q
```
If you add, remove or rename an API route, run `python tools/export_route_registry.py`; a test fails until you do.

**Frontend** (from `Frontend/`):
```bash
npm run typecheck        # tsc --noEmit
npm run test:contracts   # API client and payload logic (node:test)
npm run test:static      # every app API call matches a real backend route
```
These do not replace testing on a real phone. The Android app has been built in CI but **not run on a device or emulator**.

---

## Known limitations

### No email: invitations are shared as links
Email is optional and **not configured** in the supplied deployment. When someone is created, the app shows a one-time
link (7 days) with **Copy** and **Share**; send it over a private channel. Anyone holding the link can set that account's
password, so treat it like a password. The forgot-password screen explains this when email is not set up. To turn
email on later, set all of `RECOVERY_SMTP_*`; invitations are then also emailed.
A forgotten *platform administrator* password has no in-app recovery: the operator runs `create_platform_admin` again with a different phone number and email, and removes the old account in the database.

### Uploads are not virus-scanned
`ALLOW_UNSCANNED_UPLOADS=true` is set because ClamAV does not fit on the free tier. Files are still checked for size and
file-type signature, stored privately in R2 and only served to authorised users, but are not scanned. Provide a ClamAV
endpoint (`CLAMAV_HOST`) and the setting stops applying.

### Free-tier trade-offs
Cold starts of up to a minute, background jobs only while awake, a 30-day database, no database backups, 512 MB of memory.

### The web build keeps tokens in browser storage
On the default domains the browser cannot use `httpOnly` cookies, so the session token is in `localStorage`; any script
running on that origin could read it. The CSP in `_headers` is strict to limit that risk. With your own domain for both
the site and the API (for example `app.example.com` and `api.example.com`) the backend's cookie mode can be used; that
needs a front-end change that is not included here.

### Protected video does not play in the web build or the APK
Private video needs an `Authorization` header, which browsers cannot send for a `<video>` element. The screen says so.
It works in a native build. Photos and documents work (they use short-lived signed links).

### Not covered by the original migration
Of the 146 items in the Flutter-to-React-Native parity ledger (`docs/archive/skill-parity.csv`), 57 are in progress and 89 not started, and none has been checked on a device.
Some of the 14 dynamic API calls the static checker cannot resolve are exercised only at runtime.

### Security posture
Authentication uses scrypt password hashes, short-lived access tokens, rotating refresh tokens, per-account and per-IP
rate limits, request-size limits, centre isolation on every query, append-only audit, clinical revision history and
encrypted credentials. None of this has had an independent review.

---

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Render deploy fails with `InsufficientPrivilege` / "permission denied to create role" (log code `MIGRATION_FAILED`) | The database owner cannot create the restricted role. Set `DATABASE_SINGLE_ROLE=true` in Render and redeploy. The API then runs as the owner (the audit history is no longer protected from the application) and logs `SINGLE_DATABASE_ROLE` at start. |
| Deploy fails with "must be configured" / `ValueError` at start | A required variable is missing or invalid. The message names it (e.g. `PUBLIC_APP_URL` must be an HTTPS origin; `ALLOWED_ORIGINS` must include it). |
| Build fails on the Python version | Change `PYTHON_VERSION` in `render.yaml` to a version Render currently offers (3.13.x). |
| The site loads but login says it cannot reach the server | `EXPO_PUBLIC_API_BASE_URL` is wrong or you did not redeploy Pages after changing it; or the service is asleep (wait up to a minute). |
| Browser console: blocked by CORS or CSP | `ALLOWED_ORIGINS` must equal the Pages origin exactly; custom API domains must be added to `_headers`. |
| Uploads fail with `SCANNER_NOT_CONFIGURED` | `ALLOW_UNSCANNED_UPLOADS` is not `true` and no scanner is configured. |
| `/ready` reports storage unavailable | Wrong `R2_*` values, or the API token is not scoped to that bucket. |
| `Refusing to overwrite existing Backend/.env` | Delete or edit the existing file; the generator never replaces secrets. |
| The APK shows "You're offline" while online | Wrong `NAIVISENSE_APP_URL` baked into the APK, or the server is waking up. Tap *Try again*. |
| Photo from the camera is rejected as too large | Photos must be 5 MB or smaller; lower the camera resolution or choose from the gallery. |

---

## Contributing and git conventions

* One commit per change, with a message that says what changed and why.
* Do not add co-author or tool-attribution lines to commits or pull requests.
* Run the checks in [Testing](#testing) before pushing.
