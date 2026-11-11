#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v docker >/dev/null 2>&1; then
  echo 'Docker Compose is required for the PostgreSQL/Redis development stack.' >&2
  exit 2
fi
if [[ ! -f .env.dev ]]; then
  python3 tools/generate_dev_env.py
fi
docker compose --env-file .env.dev -f compose.dev.yml up --build -d
printf '\nAPI health: http://127.0.0.1:8000/health\nAPI ready: http://127.0.0.1:8000/ready\n'
# Report readiness from server instead of assuming running containers imply a healthy API.
for attempt in {1..30}; do
  if curl -fsS --max-time 2 http://127.0.0.1:8000/ready >/dev/null; then
    echo 'Backend READY (development environment).'
    exit 0
  fi
  sleep 2
done
echo 'Backend NOT READY. Inspect: docker compose --env-file .env.dev -f compose.dev.yml logs api migrate' >&2
exit 1
