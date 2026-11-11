"""Run local development backend with SQLite (no Docker required)."""
import os
import sys
from pathlib import Path
import socket
import asyncio

ROOT = Path(__file__).resolve().parents[1]
BACKEND = ROOT / 'backend'

os.environ['ENVIRONMENT'] = 'development'
os.environ['DATABASE_URL'] = f'sqlite:///{ROOT / "backend" / "naivisense.db"}'
os.environ['AUTO_CREATE_SCHEMA'] = 'true'
os.environ['REQUIRE_POSTGRES'] = 'false'
os.environ['REDIS_URL'] = ''
os.environ['JOBS_ENABLED'] = 'false'
os.environ['UPLOAD_DIR'] = str(ROOT / 'backend' / 'uploads')
os.environ['LOG_DIR'] = str(ROOT / 'backend' / 'logs')
os.environ['UPLOAD_CONCURRENCY'] = '2'
os.environ['MAX_REQUEST_BYTES'] = str(10 * 1024 * 1024)
os.environ['JWT_ACCESS_SECRET'] = 'dev-jwt-access-secret-32-bytes-long-naivisense'
os.environ['JWT_REFRESH_SECRET'] = 'dev-jwt-refresh-secret-32-bytes-long-naivisense'
os.environ['FIELD_ENCRYPTION_KEY'] = 'dev-field-encryption-key-32-bytes-long!'
os.environ['ALLOWED_ORIGINS'] = 'http://localhost:8081,http://127.0.0.1:8081,http://localhost:19006,http://127.0.0.1:19006,http://localhost:3000,http://127.0.0.1:3000,http://localhost:8000,http://127.0.0.1:8000'

Path(ROOT / 'backend' / 'uploads').mkdir(parents=True, exist_ok=True)
Path(ROOT / 'backend' / 'logs').mkdir(parents=True, exist_ok=True)

sys.path.insert(0, str(BACKEND))
sys.path.insert(0, str(ROOT))

from app.db import Base, engine
from tools.seed_demo_accounts import seed

# Initialize schema
Base.metadata.create_all(bind=engine)

# Seed all 7 roles
try:
    seed()
except Exception as e:
    print('Seed note:', e)

from app.main import app as fastapi_app

# Enable CORS for Metro development and Chrome Private Network Access
for m in fastapi_app.user_middleware:
    if 'CORS' in str(m.cls):
        m.kwargs['allow_origins'] = [
            'http://localhost:8081', 'http://127.0.0.1:8081',
            'http://localhost:19006', 'http://127.0.0.1:19006',
            'http://localhost:3000', 'http://127.0.0.1:3000',
            'http://localhost:8000', 'http://127.0.0.1:8000',
        ]
        m.kwargs['allow_private_network'] = True

fastapi_app.middleware_stack = fastapi_app.build_middleware_stack()

import uvicorn

if __name__ == '__main__':
    print('Starting NaiviSense FastAPI Backend on http://127.0.0.1:8000 and http://localhost:8000 ...')
    print('Ready check: http://127.0.0.1:8000/ready')
    print('API Docs:    http://127.0.0.1:8000/docs')
    
    sock = None
    try:
        sock = socket.socket(socket.AF_INET6, socket.SOCK_STREAM)
        sock.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
        sock.bind(('::', 8000))
        sock.listen(128)
    except Exception as e:
        print('Dual stack note:', e)
        sock = None

    if sock:
        config = uvicorn.Config(fastapi_app, access_log=True)
        server = uvicorn.Server(config)
        asyncio.run(server.serve(sockets=[sock]))
    else:
        uvicorn.run(fastapi_app, host='0.0.0.0', port=8000, access_log=True)
