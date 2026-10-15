# NaiviSense — connected frontend + backend

Latest test release: **1.0.3-test / build 10**, with centre-controlled membership requests and invitations. Read [the account flow, system review and validation](docs/CENTRE_MEMBERSHIP_AND_SYSTEM_REVIEW_2026-10-15.md). Apply migration `0008_centre_membership` before starting an existing deployment with this source.

This tree merges the supplied Flutter frontend with the supplied Python/FastAPI backend and keeps the richer frontend as the UI source of truth. The app uses one API contract under `/api/v1` and Socket.IO on the same server.

Security fixes and release evidence: [1 October release report](docs/SECURITY_RELEASE_2026-10-01.md). Production setup: [deployment runbook](docs/PRODUCTION_DEPLOYMENT.md). The local/tunnel launcher is a development preview; production approval requires the staging and operations gates in the report.

## Fastest local start

### Windows

Double-click or run:

```bat
start_local.bat
```

The launcher creates a project-local Python virtual environment, installs backend requirements, builds Flutter Web, creates development-only secrets and a local SQLite database under `.local/`, then serves **frontend + API + Socket.IO from one origin** at:

- App: `http://127.0.0.1:8000`
- API: `http://127.0.0.1:8000/api/v1`
- Swagger: `http://127.0.0.1:8000/docs`

On the sign-in page, select **New center? Create an account** to register a
new center-head account. New centres wait for platform approval before the
head adds parents and staff. Recipients use an invitation to choose their own
password. Public signup does not create parent or therapist accounts.

For a local demonstration, start the preview once, then create your own platform
administrator from a second terminal in this folder:

```sh
python tools/create_local_admin.py --name "Your name" --phone "+91YOURNUMBER" --email "you@example.com"
```

The command prompts privately for a password. Sign in with that account to review
the pending centre. See [account access fixes and verification](docs/ACCOUNT_ACCESS_FIXES_2026-10-05.md)
for production bootstrap and the remaining database checks.

Requirements for this zero-config development path: Python 3 and Flutter on `PATH`. Internet access is needed the first time Python/Dart packages are installed.

### macOS / Linux

```bash
./start_local.sh
```

or:

```bash
python3 tools/run_local.py
```

## One-URL public tunnel

Install either `cloudflared` (preferred) or `ngrok`, then run:

```bat
start_tunnel.bat
```

or:

```bash
./start_tunnel.sh
```

The launcher builds Flutter Web and serves it from FastAPI before opening the tunnel. The resulting HTTPS URL is the **only URL you need**: browser UI, `/api/v1`, and `/socket.io` all use the same origin. No public tunnel URL has to be hardcoded into Flutter.

On Windows, if `cloudflared` is missing:

```bat
winget install --id Cloudflare.cloudflared -e
```

Then rerun `start_tunnel.bat`.

Useful launcher options:

```bash
python tools/run_local.py --api-only       # backend only
python tools/run_local.py --no-build       # reuse naivisense/build/web
python tools/run_local.py --port 8080      # custom port
python tools/run_local.py --tunnel         # web + API + tunnel
```

## Flutter mobile development

For Flutter Web served by `tools/run_local.py`, API/socket URLs default to the browser's current origin automatically.

For an Android emulator talking directly to a backend on the host machine:

```bash
flutter run \
  --dart-define=NAIVISENSE_API_BASE_URL=http://10.0.2.2:8000/api/v1 \
  --dart-define=NAIVISENSE_SOCKET_URL=http://10.0.2.2:8000
```

For a physical device, use your computer's reachable LAN address or an HTTPS tunnel URL. Debug Android builds allow local HTTP; production deployments should use HTTPS.

## Production/PostgreSQL path

The development launcher intentionally uses SQLite so the complete app can start without Docker/PostgreSQL. The production backend remains PostgreSQL + pgvector with Alembic migrations.

```bash
cp backend/.env.example backend/.env
# fill production secrets/database/integration values
docker compose up --build
```

`AUTO_CREATE_SCHEMA=true` is allowed only for SQLite development/tests. PostgreSQL must use Alembic.

## Repository layout

```text
backend/                 FastAPI + SQLAlchemy + Alembic backend
naivisense/              Flutter frontend
tools/run_local.py       local / tunnel launcher
tools/audit_frontend.py  SDK-independent Dart import/role-routing checks
start_local.*            one-command local start
start_tunnel.*           one-command local + public tunnel start
docs/                    architecture/security/migration notes
AUDIT_REPORT.md           verification performed on this merged tree
```

## Verification commands

```bash
python tools/audit_frontend.py
cd backend
python -m pytest -q
python -m compileall -q app tests scripts alembic
python scripts/audit_routes.py
python scripts/audit_schema.py
```

The latest verified results are in `AUDIT_REPORT.md`.

## Demo login and v1 connection check

The UI requires an account. A fresh local database has none, so protected
`/api/v1` routes correctly return `401` until a user signs in. With the local
server running, create six synthetic accounts (one per supported role):

```bash
python tools/seed_demo.py
```

The generated phone numbers and passwords are saved in `.local/demo_logins.json`
on this computer. This file is excluded from the release archive. Use its
`center_head` entry on the login screen. Run this command only once for each
local database; the script refuses to overwrite existing credentials.

To exercise live authenticated create/read/delete connections through
`127.0.0.1`, run:

```bash
python tools/verify_v1_live.py
```

It performs 3 POST, 4 GET and 3 DELETE checks and saves the result in
`.local/v1_connection_result.json`. See `docs/API_V1_CONNECTION_AUDIT.md` for
the all-route audit, expected status codes, and connection troubleshooting.
Cloudflare Quick Tunnel URLs change when the tunnel restarts.

The release ZIP includes a prebuilt Flutter Web app. On Windows, extract it and
run `start_prebuilt_local.bat` or `start_prebuilt_tunnel.bat` to start without a
Flutter installation. Python 3 and the first-run backend package download are
still needed. To rebuild the release ZIP after a web build, run
`python tools/build_web.py` followed by `python tools/package_release.py`. Packaging rejects a stale web build and updates both checksum files automatically.

## External integrations

Gemini and Google Calendar remain credential-dependent. Configure them through backend environment variables when required; the local application still starts without those credentials and returns explicit integration errors rather than fabricated success.

Clinical/child data is sensitive. Use real production secrets, HTTPS, PostgreSQL migrations, durable encrypted storage/backups and the privacy/security controls required for your deployment before handling real patient data.
