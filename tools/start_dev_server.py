"""Run local development backend with SQLite (no Docker required)."""
import os
import sys
from pathlib import Path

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
os.environ['ALLOWED_ORIGINS'] = 'http://localhost:8081,http://localhost:19006,http://localhost:3000,http://127.0.0.1:8081,http://127.0.0.1:3000,http://localhost:8000,http://127.0.0.1:8000'

Path(ROOT / 'backend' / 'uploads').mkdir(parents=True, exist_ok=True)
Path(ROOT / 'backend' / 'logs').mkdir(parents=True, exist_ok=True)

sys.path.insert(0, str(BACKEND))

from app.db import Base, engine, SessionLocal
from app.models import User
from app.security import hash_password

# Initialize schema
Base.metadata.create_all(bind=engine)

# Seed default admin if needed
with SessionLocal() as db:
    admin = db.query(User).filter(User.phone == '+919000000001').first()
    if not admin:
        admin = User(
            name='Local Platform Admin',
            phone='+919000000001',
            email='admin@example.com',
            password_hash=hash_password('12345678abcd'),
            role='platform_admin',
            is_verified=True
        )
        db.add(admin)
        db.commit()
        print('Seeded local admin: +919000000001 / 12345678abcd')

import uvicorn

if __name__ == '__main__':
    print('Starting NaiviSense FastAPI Backend on http://127.0.0.1:8000 ...')
    print('Ready check: http://127.0.0.1:8000/ready')
    print('API Docs:    http://127.0.0.1:8000/docs')
    uvicorn.run('app.main:asgi_app', host='127.0.0.1', port=8000, access_log=True)
