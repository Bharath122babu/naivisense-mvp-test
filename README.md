# NaiviSense

Centre-managed care coordination: a FastAPI backend and Flutter frontend.

| Folder | Purpose |
| --- | --- |
| `backend/` | API, business services, migrations, tests and sample data |
| `naivisense/` | Flutter frontend: app code, tests, assets and platform projects |
| `docs/PROJECT_GUIDE.md` | The single maintained guide: setup, architecture, AI, configuration, deployment and operations |
| `tools/` | Active development, build, CI and recovery utilities |
| `deploy/` | Hosting adapters, configuration templates and service definitions |
| `.github/` | Test, delivery and managed-backup workflows |

Start locally with `python tools/run_local.py`; use `--api-only` for backend development.
Python 3.13 and Flutter 3.47.5 are the tested toolchain versions.

Read [the project guide](docs/PROJECT_GUIDE.md) for commands and deployment requirements.
Build output, credentials, databases and historical reports are not source code.
Git and GitHub Actions retain change history and verification evidence.
