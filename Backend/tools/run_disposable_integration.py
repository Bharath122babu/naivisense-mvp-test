"""Offline-capable real HTTP smoke: FastAPI + SQLite + compiled mobile TypeScript client.

Only disposable generated data; no external DB, external provider or patient records.
This is a DEVELOPMENT proof, not a PostgreSQL/Redis or Android/iOS acceptance test.
"""
from __future__ import annotations
import os
from pathlib import Path
import secrets
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
API = ROOT / 'backend'
CLIENT = ROOT / 'expo'

def run() -> int:
    with tempfile.TemporaryDirectory(prefix='naivisense-smoke-') as folder:
        work = Path(folder)
        env = dict(os.environ)
        env.update({
            'ENVIRONMENT': 'testing', 'PUBLIC_TEST_MODE': 'false',
            'DATABASE_URL': 'sqlite:///' + (work/'backend.sqlite3').as_posix(),
            'AUTO_CREATE_SCHEMA': 'true', 'REQUIRE_POSTGRES': 'false',
            'REDIS_URL': '', 'JOBS_ENABLED': 'false',
            'UPLOAD_DIR': (work/'uploads').as_posix(), 'LOG_DIR': (work/'logs').as_posix(),
            'SERVE_FRONTEND': 'false', 'API_WORKERS': '1', 'UPLOAD_CONCURRENCY': '2', 'MAX_REQUEST_BYTES': '10485760',
            'JWT_ACCESS_SECRET': secrets.token_urlsafe(36),
            'JWT_REFRESH_SECRET': secrets.token_urlsafe(36),
            'GOOGLE_OAUTH_STATE_SECRET': secrets.token_urlsafe(36),
            'FIELD_ENCRYPTION_KEY': secrets.token_urlsafe(36),
        })
        (work / 'uploads' / '.request-spool').mkdir(parents=True, exist_ok=True)
        (work / 'logs').mkdir(parents=True, exist_ok=True)
        phone = '+919000000003' 
        password = secrets.token_urlsafe(28)
        with socket.socket() as s:
            s.bind(('127.0.0.1', 0))
            port = s.getsockname()[1]
        env['SMOKE_API_BASE_URL'] = f'http://127.0.0.1:{port}/api/v1'
        env['SMOKE_PHONE'] = phone
        env['SMOKE_PASSWORD'] = password
        print('Starting a disposable development API...', flush=True)
        server = subprocess.Popen([sys.executable,'-m','uvicorn','app.main:asgi_app',
            '--host','127.0.0.1','--port',str(port),'--no-access-log'],cwd=API,env=env,
            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
        try:
            for _ in range(100):
                if server.poll() is not None:
                    raise RuntimeError('Development API failed to start: '+(server.stderr.read()[-1000:] if server.stderr else ''))
                try:
                    with urllib.request.urlopen(f'http://127.0.0.1:{port}/ready',timeout=1) as r:
                        if r.status==200:break
                except Exception:
                    time.sleep(0.15)
            else: raise RuntimeError('Development API did not become ready')
            # Seed ONE local-only platform account; never deliver fixture credentials.
            seed = '''from app.db import SessionLocal
from app.models import User
from app.security import hash_password
with SessionLocal() as db:
    db.add(User(name='Disposable Integration Account',phone=__import__('os').environ['SMOKE_PHONE'],email=None,password_hash=hash_password(__import__('os').environ['SMOKE_PASSWORD']),role='platform_admin',center_id=None,is_verified=True))
    db.commit()
'''
            subprocess.run([sys.executable,'-c',seed],cwd=API,env=env,check=True,
                stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,timeout=15)
            # Compiler uses the installed TypeScript from the project or developer machine.
            tsc_bin = str(CLIENT / 'node_modules/.bin/tsc.cmd') if (CLIENT / 'node_modules/.bin/tsc.cmd').exists() else 'tsc'
            subprocess.run([tsc_bin,'-p','tsconfig.contract-tests.json'],cwd=CLIENT,env=env,check=True,timeout=40,shell=sys.platform.startswith('win'))
            result=subprocess.run(['node',str(ROOT/'tools/live_mobile_backend_smoke.cjs')],cwd=ROOT,
                                  env=env,timeout=45,check=False)
            return result.returncode
        finally:
            server.terminate()
            try: server.communicate(timeout=5)
            except subprocess.TimeoutExpired:server.kill();server.communicate(timeout=5)

if __name__=='__main__':
    try: sys.exit(run())
    except Exception as error:
        print(f'INTEGRATION FAIL: {error}',file=sys.stderr)
        sys.exit(1)
