# NaiviSense Backend

FastAPI service. Deployed to Render; the full setup, configuration reference and troubleshooting are in the
[root README](../README.md).

```bash
python3.13 -m venv .venv && source .venv/bin/activate
pip install -r requirements.lock -r requirements-dev.txt
python tools/generate_dev_env.py --sqlite      # or without --sqlite for PostgreSQL + Redis
python -m scripts.serve                        # http://127.0.0.1:8000  (GET /ready)
pytest -q
```

| Path | What it is |
|---|---|
| `app/main.py` | Application, middleware (security headers, rate limits, request admission, audit), `/health`, `/ready` |
| `app/routers/` | HTTP endpoints, one module per area |
| `app/services/` | Business logic: storage (local, Vercel Blob, R2), AI context and consent, jobs, calendar, mail |
| `app/tenancy.py` | Centre isolation and per-role visibility of children |
| `alembic/versions/` | Database migrations (PostgreSQL; SQLite is created from the models for local use) |
| `scripts/render_start.sh` | Render start command: migrate as owner, then run as the restricted role |
| `scripts/create_platform_admin.py` | Create the first platform administrator (interactive) |
| `tools/export_route_registry.py` | Regenerates `Frontend/scripts/backend-routes.json` after route changes |
