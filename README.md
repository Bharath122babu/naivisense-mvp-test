# NaiviSense

NaiviSense connects centre heads, therapists, specialists and parents around a child’s care. The project includes a Flutter app for Android, iOS and responsive web, plus a FastAPI backend.

## Centre-head navigation

- **Home** — centre overview, enrollment actions, recent sessions and searchable people directories. Therapist cards show the average and count of parent session reviews, separate from clinical progress.
- **AI Workspace** — choose a child for clinical AI chat, manage reviewed references and check AI availability.
- **Reviews & Feedback** — opens session reviews, feedback-related change requests and follow-ups directly. Calendar, payments, verification, notifications, profile and settings stay in the centre menu.

This three-destination layout currently applies to centre heads. Parent and clinician screens retain their existing navigation.

AI requests use the selected child’s authorized server-side context. Provider configuration, consent and access checks still apply; an unavailable AI service does not prevent manual care work. Child records live in the database, not Markdown files. The backend builds a bounded JSON context for each question. Parent chat includes published care plans, accepted goals, selected profile/safety information and recent completion/verification records; private clinical notes stay excluded. Parent-visible session and assessment summaries are not yet part of the parent chat context.

## Run locally

Use Python 3.12 or 3.13 and Flutter 3.47.5 on your PATH. From the repository root:

```sh
python tools/run_local.py --host 127.0.0.1
```

The launcher creates its Python environment, builds Flutter web and serves the app and API together at **http://127.0.0.1:8000**. Use `--api-only` for backend development, or `--no-build` after an existing web build. Stop it with Ctrl+C.

When configured, the launcher reads its PostgreSQL connection from the ignored
`.local/database.env` file. A `.local/database.required` marker prevents startup
if that profile is lost. Preserve `.local/dev_secrets.json` with the database
configuration. Existing data requires its original encryption key, and startup
rejects missing or damaged keys.
A fresh development checkout without a database profile uses the SQLite fixture
workflow below.

### Fictional care cohort on a fresh checkout

Before the first launch, create the demo database using the committed synthetic fixture:

```sh
python -m venv .venv-local
# Windows
.venv-local\Scripts\python -m pip install -r backend/requirements.lock
.venv-local\Scripts\python tools/seed_synthetic_demo.py
# macOS / Linux: use .venv-local/bin/python for the same two commands.
```

Then run the local launcher. The seed command refuses to overwrite an existing database. It creates 17 accounts and 10 children with synthetic care history. An existing populated checkout can use its current data directly.

The demo includes session ratings and replies, pending and decided change requests, open and resolved follow-ups, published and draft progress reviews, and nutrition requests. All examples are fictional and linked to the existing children, parents and clinicians. Some completed sessions remain unreviewed so parents can try submitting feedback.

For an older local SDG database with missing workflow examples, preview the counts with `python tools/fill_synthetic_workflows.py`. Stop the local app, then run the same command with `--apply` and restart it. This tool requires a marked synthetic database under `.local`, creates a SQLite backup, preserves accounts and booked sessions, and avoids duplicating its examples when repeated.

## Synthetic account sign-in

Enter the **10-digit number** below; the sign-in screen supplies `+91`. All listed accounts use **`12345678abcd`**. These credentials are for the synthetic local demo only; a production deployment creates its own accounts.

| Role | Login number | Name |
| --- | --- | --- |
| Platform admin | 9000000001 | Arjun Rao |
| Centre head | 9000000002 | Drishya Sen |
| Lead therapist | 9000000003 | Meera Kulkarni |
| Therapist | 9000000004 | Rahul Menon |
| Therapist | 9000000005 | Kavya Iyer |
| Therapist | 9000000006 | Nikhil Bhat |
| Dietician | 9000000007 | Rhea Narayan |
| Clinical psychologist | 9000000008 | Sahana Rao |
| Parent | 9000000009 | Naveen Nandan |
| Parent | 9000000010 | Leela Dev |
| Parent | 9000000011 | Rohit Shetty |
| Parent | 9000000012 | Pooja Prakash |
| Parent | 9000000013 | Neha Arora |
| Parent | 9000000014 | Vikram Varma |
| Parent | 9000000015 | Rina Bose |
| Parent | 9000000016 | Manoj Pillai |
| Parent | 9000000017 | Asha Malik |

## Project structure

| Path | Purpose |
| --- | --- |
| `backend/` | API, services, migrations, tests and synthetic fixtures |
| `naivisense/` | Flutter source, tests, app assets and platform projects |
| `tools/` | Local setup, builds, recovery and developer utilities |
| `deploy/` | Deployment configuration templates and adapters |
| `.github/workflows/` | CI, delivery and backup workflows |
| `docs/PROJECT_GUIDE.md` | Architecture, API integration, configuration and deployment instructions |

## Development checks

```sh
# From naivisense/
flutter pub get --enforce-lockfile
flutter analyze --no-fatal-infos
flutter test --no-pub

# From the root, in the Python environment
python -m pytest backend/tests -q
python tools/build_web.py
```

Backend tests use disposable data. PostgreSQL and Redis integration checks require their isolated test services; see the [project guide](docs/PROJECT_GUIDE.md).

## Configuration and delivery

PostgreSQL with pgvector is the final production database. The reference deployment
uses PostgreSQL 17 and CI covers PostgreSQL 16/17/18. The configured managed
database for the current synthetic cohort uses PostgreSQL 18. Keep
`REQUIRE_POSTGRES=true` and `AUTO_CREATE_SCHEMA=false` for deployed PostgreSQL.
Use the separate migration and restricted runtime credentials. The local launcher
supports a required PostgreSQL profile and an isolated SQLite workflow on fresh
development checkouts.

For the local launcher, put `AI_GENERATION_PROVIDER=gemini`, `GEMINI_MODEL=gemini-3.5-flash-lite` and your `GEMINI_API_KEY` in `.local/ai.env`. The file is ignored by Git; the launcher reads only those three settings. Restart the launcher after changing it. Provider availability and successful generation are separate checks; a timeout remains an error, not a generated answer.

AI chat stays on the selected child until **Change child** is used. It reads role-permitted database records and upcoming appointments. Reference search requires separate Gemini approval and guardian permission. If reference search is unavailable, chat uses the permitted child records.

Apply `alembic upgrade head` before starting a deployed backend. Migration `0013_active_chat_threads` keeps the newest active caregiver conversation for each child, closes older duplicates and preserves their messages. Local SQLite startup applies the same migration automatically. Weekly care items with selected weekdays have a separate completion for each scheduled day. Weekly items with no selected weekdays retain one completion per calendar week.

To refine an existing marked synthetic cohort to the current data contracts, stop the app and run `python tools/fill_synthetic_workflows.py --refine --apply`, then restart it. This retains account IDs, login numbers, passwords, child/family links, assessment results and booked times. It replaces repetitive generated care text, repairs attendance relationships, creates shorter replacement home plans and prunes redundant generated logs. Manual completion submissions are retained. A backup is made first and cross-record checks must pass before commit. Run `python tools/fill_synthetic_workflows.py --verify` for a read-only check. A schema fingerprint makes later model drift fail verification instead of silently accepting an outdated seed.

Copy the appropriate `.env.example` template and configure your own database, private storage, authentication secrets and optional AI providers. DeepSeek, Gemini and Xiaomi MiMo adapters are available; keys stay on the server. iOS signing/builds require macOS and Xcode.

Git contains source, tests, migrations, configuration examples and required app assets. Local databases, credentials, screenshots, logs, generated reports and build output stay outside the branch. CI retains build and test artifacts. See the [project guide](docs/PROJECT_GUIDE.md) for deployment and rollback procedures.
