#!/usr/bin/env python3
"""NaiviSense local development launcher.

Starts FastAPI with the saved local PostgreSQL profile, or SQLite on a fresh
development checkout, and builds/serves Flutter web from the same origin.
With --tunnel, one cloudflared/ngrok
URL exposes both frontend and API, so no hard-coded public API URL is needed.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import secrets
import shutil
import signal
import subprocess
import sys
import time
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[1]
BACKEND = ROOT / "backend"
FRONTEND = ROOT / "naivisense"
LOCAL = ROOT / ".local"
VENV = ROOT / ".venv-local"
STAMP = VENV / ".requirements.sha256"


def load_local_database_env(env, path=None):
    """Read a dedicated PostgreSQL profile and reject loss of a required profile."""
    from urllib.parse import urlsplit
    path = path or LOCAL / 'database.env'
    marker = path.with_suffix('.required')
    if path.is_symlink() or marker.is_symlink():
        raise ValueError('Local database configuration must be a regular private file')
    if marker.exists() and marker.read_text(encoding='utf-8').strip() != 'postgresql':
        raise ValueError('Local database requirement marker is invalid')
    if not path.is_file():
        if marker.exists():
            raise ValueError('Restore the required PostgreSQL profile before starting')
        return
    values = {}
    for line in path.read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        if '=' not in line:
            raise ValueError('Local database configuration requires KEY=value entries')
        key, value = line.split('=', 1)
        key, value = key.strip(), value.strip().strip('"\'')
        if key not in {'DATABASE_URL', 'REQUIRE_POSTGRES', 'AUTO_CREATE_SCHEMA'} or key in values:
            raise ValueError('Unsupported or duplicate local database setting')
        values[key] = value
    try:
        url = urlsplit(values.get('DATABASE_URL', ''))
        valid = (url.scheme in {'postgres', 'postgresql', 'postgresql+psycopg'}
                 and url.hostname and url.username and url.path.strip('/'))
    except ValueError:
        valid = False
    if (not valid or values.get('REQUIRE_POSTGRES', 'true').lower() != 'true'
            or values.get('AUTO_CREATE_SCHEMA', 'false').lower() != 'false'):
        raise ValueError('Local database profile requires migrated PostgreSQL')
    env.update(DATABASE_URL=values['DATABASE_URL'], REQUIRE_POSTGRES='true', AUTO_CREATE_SCHEMA='false')


def load_local_ai_env(env, path=None):
    """Read only the local Gemini settings; never log or expand secret values."""
    import re
    path = path or LOCAL / 'ai.env'
    if not path.is_file():
        return
    allowed = {'GEMINI_API_KEY', 'GEMINI_MODEL', 'AI_GENERATION_PROVIDER'}
    values = {}
    for line in path.read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        if '=' not in line:
            raise ValueError('Local AI configuration requires KEY=value entries')
        key, value = line.split('=', 1)
        key = key.strip(); value = value.strip().strip('\"\'')
        if key not in allowed:
            raise ValueError('Unsupported setting in local AI configuration')
        if value:
            values[key] = value
    if values.get('AI_GENERATION_PROVIDER', 'gemini') != 'gemini':
        raise ValueError('The local AI file currently supports Gemini only')
    if not re.fullmatch(r'[A-Za-z0-9_.-]+', values.get('GEMINI_MODEL', 'gemini-3.5-flash-lite')):
        raise ValueError('Local Gemini model must be a model identifier')
    env.update(values)


def _venv_python() -> Path:
    return VENV / ("Scripts/python.exe" if os.name == "nt" else "bin/python")


def load_local_google_env(env, path=None):
    """Load private OAuth settings without logging credentials."""
    from urllib.parse import urlsplit
    path = path or LOCAL / 'google.env'
    if not path.exists():
        return
    if not path.is_file() or path.is_symlink():
        raise ValueError('Google configuration must be a regular private file')
    values = {}
    allowed = {'GOOGLE_CLIENT_ID', 'GOOGLE_CLIENT_SECRET', 'GOOGLE_REDIRECT_URI', 'PUBLIC_APP_URL'}
    for line in path.read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        if '=' not in line:
            raise ValueError('Google configuration requires KEY=value entries')
        key, value = line.split('=', 1)
        key, value = key.strip(), value.strip().strip('\"\'')
        if key not in allowed or key in values or not value:
            raise ValueError('Invalid or duplicate Google configuration setting')
        values[key] = value
    if not all(values.get(key) for key in ('GOOGLE_CLIENT_ID', 'GOOGLE_CLIENT_SECRET', 'GOOGLE_REDIRECT_URI')):
        raise ValueError('Google configuration requires client ID, secret and redirect URI')
    for key in ('GOOGLE_REDIRECT_URI', 'PUBLIC_APP_URL'):
        if key not in values:
            continue
        parsed = urlsplit(values[key])
        if (not parsed.hostname or parsed.username or parsed.password or parsed.query or parsed.fragment
                or not (parsed.scheme == 'https' or parsed.scheme == 'http' and parsed.hostname in {'localhost', '127.0.0.1'})):
            raise ValueError('Google URLs must use HTTPS or local HTTP without credentials, query or fragment')
    env.update(values)


def _requirements_digest() -> str:
    h = hashlib.sha256()
    for name in ("requirements.lock",):
        h.update((BACKEND / name).read_bytes())
    return h.hexdigest()


def ensure_python_env() -> None:
    """Create/update a project-local venv, then re-exec inside it once."""
    if os.environ.get("NAIVISENSE_LOCAL_VENV") == "1":
        return
    py = _venv_python()
    if not py.exists():
        print("[setup] Creating local Python environment...")
        subprocess.check_call([sys.executable, "-m", "venv", str(VENV)])
    digest = _requirements_digest()
    installed = STAMP.read_text().strip() if STAMP.exists() else ""
    if installed != digest:
        print("[setup] Installing backend dependencies...")
        subprocess.check_call([str(py), "-m", "pip", "install", "-r", str(BACKEND / "requirements.lock")])
        STAMP.write_text(digest)
    env = os.environ.copy()
    env["NAIVISENSE_LOCAL_VENV"] = "1"
    command = [str(py), str(Path(__file__).resolve()), *sys.argv[1:]]
    if os.name == "nt":
        # Windows execve starts a replacement process without keeping this
        # console launcher attached to its output or exit status.
        raise SystemExit(subprocess.call(command, env=env))
    os.execve(str(py), command, env)


def ensure_dev_secrets() -> dict[str, str]:
    LOCAL.mkdir(parents=True, exist_ok=True)
    path = LOCAL / "dev_secrets.json"
    if path.exists():
        try:
            data = json.loads(path.read_text())
            if isinstance(data, dict) and all(isinstance(data.get(k), str) and len(data[k]) >= 32
                                             for k in ("access", "refresh", "field", "oauth")):
                return data
        except Exception:
            pass
        raise ValueError('Restore the original local signing and encryption keys before starting')
    if any((LOCAL / name).exists() for name in ('database.env', 'database.required', 'naivisense.db')):
        raise ValueError('Existing data requires its original signing and encryption keys')
    data = {k: secrets.token_urlsafe(48) for k in ("access", "refresh", "field", "oauth")}
    path.write_text(json.dumps(data, indent=2))
    return data


def build_web(skip_build: bool) -> Path:
    dist = FRONTEND / "build" / "web"
    if skip_build:
        if not (dist / "index.html").is_file():
            raise SystemExit("--no-build was used, but naivisense/build/web/index.html does not exist.")
        return dist
    sdk = Path.home() / '.naivisense' / 'toolchains' / 'flutter-sdk'
    if not sdk.is_dir(): sdk = LOCAL / 'flutter-sdk'
    local_flutter = sdk / "bin" / ("flutter.bat" if os.name == "nt" else "flutter")
    flutter = shutil.which("flutter") or (str(local_flutter) if local_flutter.is_file() else None)
    if not flutter:
        raise SystemExit(
            "Flutter is not on PATH. Install Flutter, then rerun this command. "
            "For API-only mode use --api-only."
        )
    package_config = FRONTEND / ".dart_tool" / "package_config.json"
    dependencies_current = package_config.is_file() and all(
        package_config.stat().st_mtime >= (FRONTEND / name).stat().st_mtime
        for name in ("pubspec.yaml", "pubspec.lock")
    )
    if not dependencies_current:
        print("[frontend] Resolving Flutter packages...")
        subprocess.check_call([flutter, "pub", "get"], cwd=FRONTEND)
    print("[frontend] Building Flutter web for same-origin API/socket access...")
    subprocess.check_call([flutter, "build", "web", "--release", "--no-pub", "--no-web-resources-cdn"], cwd=FRONTEND)
    if not (dist / "index.html").is_file():
        raise SystemExit("Flutter build finished but build/web/index.html is missing.")
    return dist


def wait_for_health(port: int, proc: subprocess.Popen) -> None:
    url = f"http://127.0.0.1:{port}/health"
    for _ in range(80):
        if proc.poll() is not None:
            raise SystemExit(f"Backend exited early with code {proc.returncode}.")
        try:
            with urlopen(url, timeout=0.5) as r:  # noqa: S310 - local fixed URL
                if r.status == 200:
                    return
        except Exception:
            time.sleep(0.25)
    raise SystemExit("Backend did not become healthy.")


def start_tunnel(port: int) -> subprocess.Popen:
    cloudflared = shutil.which("cloudflared")
    if cloudflared:
        print("[tunnel] Starting Cloudflare Quick Tunnel. The public HTTPS URL will appear below.")
        return subprocess.Popen(
            [cloudflared, "tunnel", "--url", f"http://127.0.0.1:{port}", "--no-autoupdate"],
            cwd=ROOT,
        )
    ngrok = shutil.which("ngrok")
    if ngrok:
        print("[tunnel] cloudflared not found; starting ngrok instead.")
        return subprocess.Popen([ngrok, "http", str(port)], cwd=ROOT)
    raise SystemExit(
        "Tunnel requested, but neither cloudflared nor ngrok is installed.\n"
        "Windows: winget install --id Cloudflare.cloudflared -e\n"
        "Then rerun start_tunnel.bat (or python tools/run_local.py --tunnel)."
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Run NaiviSense locally with optional one-URL tunnel.")
    parser.add_argument("--port", type=int, default=8000)
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--tunnel", action="store_true", help="Expose the same frontend/API origin using cloudflared or ngrok.")
    parser.add_argument("--no-build", action="store_true", help="Reuse an existing Flutter build/web output.")
    parser.add_argument("--api-only", action="store_true", help="Start only the backend; do not build/serve Flutter web.")
    args = parser.parse_args()

    ensure_python_env()
    LOCAL.mkdir(parents=True, exist_ok=True)
    (LOCAL / "uploads").mkdir(parents=True, exist_ok=True)
    secrets_data = ensure_dev_secrets()

    database_env = {}
    load_local_database_env(database_env)
    dist = None if args.api_only else build_web(args.no_build)

    env = os.environ.copy()
    env.update(
        {
            "ENVIRONMENT": "development",
            "DATABASE_URL": f"sqlite:///{(LOCAL / 'naivisense.db').as_posix()}",
            "AUTO_CREATE_SCHEMA": "true",
            "UPLOAD_DIR": str((LOCAL / "uploads").resolve()),
            "JWT_ACCESS_SECRET": secrets_data["access"],
            "JWT_REFRESH_SECRET": secrets_data["refresh"],
            "FIELD_ENCRYPTION_KEY": secrets_data["field"],
            "GOOGLE_OAUTH_STATE_SECRET": secrets_data["oauth"],
            "ALLOWED_ORIGINS": f"http://localhost:{args.port},http://127.0.0.1:{args.port}",
            "TUNNEL_MODE": "true" if args.tunnel else "false",
            "SERVE_FRONTEND": "false" if args.api_only else "true",
            "FRONTEND_DIST": "" if dist is None else str(dist.resolve()),
            "LOG_DIR": str((LOCAL / 'logs').resolve()),
        }
    )

    env.update(database_env)
    load_local_ai_env(env)
    load_local_google_env(env)
    backend_cmd = [
        sys.executable,
        "-m",
        "scripts.serve",
        "--host",
        args.host,
        "--port",
        str(args.port),
    ]
    database_name = 'PostgreSQL' if database_env else 'SQLite'
    print(f"[backend] Starting FastAPI + {database_name}...")
    backend = subprocess.Popen(backend_cmd, cwd=BACKEND, env=env)
    tunnel = None

    def stop(*_):
        for proc in (tunnel, backend):
            if proc and proc.poll() is None:
                proc.terminate()
        deadline = time.time() + 4
        for proc in (tunnel, backend):
            if not proc:
                continue
            while proc.poll() is None and time.time() < deadline:
                time.sleep(0.1)
            if proc.poll() is None:
                proc.kill()

    signal.signal(signal.SIGINT, stop)
    if hasattr(signal, "SIGTERM"):
        signal.signal(signal.SIGTERM, stop)

    try:
        wait_for_health(args.port, backend)
        if args.api_only:
            print(f"[ready] API: http://127.0.0.1:{args.port}/api/v1")
            print(f"[ready] Docs: http://127.0.0.1:{args.port}/docs")
        else:
            print(f"[ready] App:  http://127.0.0.1:{args.port}")
            print(f"[ready] API:  http://127.0.0.1:{args.port}/api/v1")
            print(f"[ready] Docs: http://127.0.0.1:{args.port}/docs")
        if args.tunnel:
            tunnel = start_tunnel(args.port)
            return_code = tunnel.wait()
            if return_code != 0:
                return return_code
        else:
            return backend.wait()
    finally:
        stop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
