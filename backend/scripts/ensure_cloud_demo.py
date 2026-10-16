"""Start the isolated cloud demo once per VM boot, preserving its private data."""
from __future__ import annotations

import fcntl
import json
import os
from pathlib import Path
import subprocess
import time
import urllib.request

if __package__:
    from .cloud_profile import require_private_data_profile
else:
    from cloud_profile import require_private_data_profile

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'private-data'
ORIGIN = 'https://sb-7ocbi5at5sdk.vercel.run'


def healthy() -> bool:
    try:
        with urllib.request.urlopen('http://127.0.0.1:8010/health', timeout=2) as response:
            return response.status == 200
    except Exception:
        return False


def main() -> None:
    # Validate before creating state or accepting an already running old process.
    # Losing .env must never reactivate the preserved pre-cutover SQLite backup.
    require_private_data_profile(DATA / '.env')
    DATA.mkdir(exist_ok=True)
    with (DATA / 'startup.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if not healthy():
            env = os.environ.copy()
            env.update({
                'PUBLIC_APP_URL': ORIGIN,
                'TEAM_TEST_ENV_FILE': str(DATA / '.env'),
                'TEAM_TEST_DATA_DIR': str(DATA),
                'FRONTEND_DIST': str(ROOT / 'naivisense/build/web'),
                'PORT': '8010',
                'PYTHONUNBUFFERED': '1',
            })
            with (DATA / 'boot.log').open('ab') as log:
                subprocess.Popen(
                    [str(ROOT / '.venv/bin/python'), '-m', 'scripts.serve_team_test',
                     '--host', '0.0.0.0'], cwd=ROOT / 'backend', env=env,
                    stdin=subprocess.DEVNULL, stdout=log, stderr=log,
                    start_new_session=True,
                )
            for _ in range(50):
                if healthy():
                    break
                time.sleep(0.5)
            else:
                raise RuntimeError('Cloud demo did not become healthy; inspect private boot log')
    print(json.dumps({'ready': True, 'origin': ORIGIN}))


if __name__ == '__main__':
    main()
