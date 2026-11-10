# NaiviSense — React Native + FastAPI (Flutter-free)

**Status: integrated development source; NOT production-certified.**

This deliverable contains the **Expo/React Native TypeScript frontend**, the actual **FastAPI Python backend**, a PostgreSQL/Redis Docker Compose development stack, source-level API contract checks, isolated API client tests, and a disposable end-to-end HTTP smoke test. **There is no Flutter/Dart project or compiled Flutter bundle in this release.**

The package has no embedded credentials, database dumps, or real patient records. It does **not** include generated Android APK/AAB or iOS IPA files. Native builds, full Expo typechecking, production PostgreSQL/Redis runtime, and full Flutter feature equivalence have **not** been established.

## Layout

- `expo/` — React Native application using Expo Router, HTTPS release guard and native bearer-token storage.
- `backend/` — FastAPI app, SQLAlchemy models, Alembic migrations, security and clinical endpoints.
- `compose.dev.yml` — local-only PostgreSQL/Redis/migration/API stack (no frontend web server).
- `tools/` — secret generator, startup scripts and disposable backend/mobile-client HTTP integration tests.
- `migration/` — source API route registry, static route/method checks and remaining parity ledger. This is *metadata*, not Flutter application code.
- `RELEASE_GATES.md` — executed checks and outstanding deployment blockers.

## Local setup: Windows + Android emulator

Install **Docker Desktop**, **Node.js/npm**, and **Android Studio**. Ensure Docker Desktop is running.

PowerShell, from the extracted repository root:

```powershell
python tools/generate_dev_env.py
./tools/start_local_backend.ps1
```

These commands create `.env.dev` containing randomly generated **development-only** secrets, start PostgreSQL, Redis, run Alembic migrations and start FastAPI on the host's **127.0.0.1:8000**. The generator refuses to overwrite an existing secret file. The API will fail closed if its database or Redis is not ready.

Confirm backend HTTP readiness:

```powershell
Invoke-RestMethod http://127.0.0.1:8000/ready
```

For Android Emulator, the backend is accessible from Android at `10.0.2.2:8000`. Set the frontend environment:

```powershell
cd expo
Copy-Item .env.example .env
# .env should contain EXPO_PUBLIC_API_BASE_URL=http://10.0.2.2:8000/api/v1
npm install
npm run typecheck
npm run test:contracts
npm run test:static
npx expo-doctor
npx expo start --clear
```

Then launch the emulator and select Android in Expo. Depending on your native dependencies and environment, use a compatible Expo development build instead of Expo Go. **An installed client is not verified until this succeeds on the target device.**

## Linux/macOS backend setup

```bash
python3 tools/generate_dev_env.py
./tools/start_local_backend.sh
```

On iOS Simulator (macOS), use `EXPO_PUBLIC_API_BASE_URL=http://127.0.0.1:8000/api/v1`. Physical phones require a reachable HTTPS backend; do not use publicly exposed HTTP or a development database with genuine clinical data. For mobile distribution, replace the development URL with your actual TLS-protected API origin and allocate the production Android/iOS identifiers and signing configuration.

## Create the initial administrator

After the backend is ready, create a platform administrator **through the backend owner-only interactive bootstrap**, not by hard-coding credentials into the app:

```powershell
docker compose --env-file .env.dev -f compose.dev.yml run --rm migrate python -m scripts.create_platform_admin --name "Local Admin" --phone "+919000000001" --email "local-admin@example.invalid"
```

The command prompts privately for a password. It must only run against your *local test database*; create real production administrator accounts using your approved operational process.

## Reproducible HTTP client ↔ backend test

The disposable integration test starts an **isolated FastAPI process with SQLite**, seeds a synthetic account, then exercises the **same compiled TypeScript `ApiClient`** that is used by the mobile application. It checks `/health`, `/ready`, 401 responses for anonymous endpoints, invalid login denial, authenticated login, bearer-authenticated `/auth/me`, and logout. It destroys its generated account and SQLite database afterward.

```bash
python tools/run_disposable_integration.py
```

It does **not** use or touch the Compose PostgreSQL database. The separate no-secrets health check against a running Compose backend can be executed with:

```bash
cd expo && npm run test:contracts && cd ..
node tools/live_mobile_backend_smoke.cjs
```

If your terminal is in Windows PowerShell, use `cd expo; npm run test:contracts; cd ..; node tools/live_mobile_backend_smoke.cjs`.

## Security and limitations

- Development HTTP is only for test accounts on a trusted local machine or emulator. Production mobile API traffic requires HTTPS.
- API access control and clinical data isolation are enforced server-side; UI visibility is not authorization.
- Bearer tokens are stored using Expo SecureStore; never copy them into `EXPO_PUBLIC_*` fields.
- Rotating refresh tokens, logout, and idempotency behavior have isolated tests and a disposable HTTP flow; that is not a full clinical security audit.
- Local SQLite smoke tests are not equivalent to PostgreSQL transaction, migration, RLS and Redis tests.
- Many source-level migrations remain unverified; review `migration/skill-parity.csv` before further release work.

**Do not give this app access to real families' or children's medical data or distribute it as a production app without completing the release gates.**
