"""Run an isolated, disposable HTTPS team demo. Never use for real records."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import secrets


def prepare(origin: str, data_dir: Path) -> None:
    data_dir.mkdir(parents=True, exist_ok=True)
    # Loaded before importing app.config: settings read environment at module import.
    from dotenv import load_dotenv
    private_env = Path(os.getenv('TEAM_TEST_ENV_FILE', str(data_dir / '.env')))
    if private_env.is_file():
        load_dotenv(private_env, override=True)
    secret_file = data_dir / 'secrets.json'
    keys = ('JWT_ACCESS_SECRET', 'JWT_REFRESH_SECRET', 'GOOGLE_OAUTH_STATE_SECRET', 'FIELD_ENCRYPTION_KEY')
    if os.getenv('RENDER_EXTERNAL_URL') and not all(os.getenv(key) for key in keys):
        raise RuntimeError('Cloud demo requires four private signing/encryption environment secrets')
    if os.getenv('RENDER_EXTERNAL_URL') and len(os.getenv('TEAM_TEST_ADMIN_PASSWORD', '')) < 12:
        raise RuntimeError('Set a private TEAM_TEST_ADMIN_PASSWORD of at least 12 characters before cloud deployment')
    if secret_file.exists():
        saved = json.loads(secret_file.read_text())
    else:
        saved = {key: secrets.token_urlsafe(48) for key in keys}
        secret_file.write_text(json.dumps(saved), encoding='utf-8')
    for key in keys:
        os.environ.setdefault(key, saved[key])
    os.environ.update({
        'ENVIRONMENT': 'testing', 'PUBLIC_TEST_MODE': 'true',
        'PUBLIC_APP_URL': origin.rstrip('/'), 'ALLOWED_ORIGINS': origin.rstrip('/'),
        'TUNNEL_MODE': 'false', 'API_WORKERS': '1', 'SERVE_FRONTEND': 'true',
        'UPLOAD_DIR': str(data_dir / 'uploads'), 'LOG_DIR': str(data_dir / 'logs'),
    })
    os.environ.setdefault('DATABASE_URL', 'sqlite:///' + (data_dir / 'team-test.db').as_posix())
    for prefix in ('postgresql://', 'postgres://'):
        if os.environ['DATABASE_URL'].startswith(prefix):
            # Managed hosts supply these aliases; the lock uses psycopg 3.
            os.environ['DATABASE_URL'] = 'postgresql+psycopg://' + os.environ['DATABASE_URL'][len(prefix):]
            break
    postgres = os.environ['DATABASE_URL'].startswith(('postgresql://', 'postgresql+psycopg://'))
    # The PostgreSQL demo database must be new and dedicated to this demo.
    os.environ['AUTO_CREATE_SCHEMA'] = 'false' if postgres else 'true'
    os.environ.setdefault('FRONTEND_DIST', str(Path(__file__).resolve().parents[2] / 'naivisense/build/web'))
    # Fits small free servers and the 100 MB Cloudflare proxy request ceiling.
    os.environ.setdefault('UPLOAD_CONCURRENCY', '2')
    os.environ.setdefault('VIDEO_UPLOAD_MAX_BYTES', str(90 * 1024 * 1024))
    os.environ.setdefault('MAX_REQUEST_BYTES', str(95 * 1024 * 1024))
    from app.config import get_settings
    get_settings()  # Fail closed before importing the database or creating accounts.
    from app.db import Base, engine, SessionLocal
    from app import models
    if postgres:
        # Explicit opt-in avoids applying irreversible migrations to an existing DB.
        from sqlalchemy import inspect
        if not inspect(engine).has_table('alembic_version'):
            if inspect(engine).get_table_names():
                raise RuntimeError('Team demo requires an empty dedicated PostgreSQL database')
            from alembic import command
            from alembic.config import Config
            command.upgrade(Config('alembic.ini'), 'head')
        else:
            from sqlalchemy import text
            from app.schema_version import CURRENT_REVISION
            with engine.connect() as connection:
                if connection.execute(text('SELECT version_num FROM alembic_version')).scalar_one() != CURRENT_REVISION:
                    raise RuntimeError('Review and migrate the dedicated demo database separately')
    else:
        from sqlalchemy import inspect
        if inspect(engine).has_table('center_profiles'):
            from app.schema_compat import upgrade_local
            upgrade_local(engine)
        Base.metadata.create_all(engine)
    from app.security import hash_password
    with SessionLocal() as db:
        if not db.query(models.User).filter_by(role='platform_admin').first():
            password = os.getenv('TEAM_TEST_ADMIN_PASSWORD') or secrets.token_urlsafe(20)
            if len(password) < 12:
                raise RuntimeError('TEAM_TEST_ADMIN_PASSWORD must have at least 12 characters')
            phone = '+919000000001'
            admin = models.User(name='Team Test Owner', phone=phone, email=None,
                                password_hash=hash_password(password), role='platform_admin',
                                is_verified=True, must_change_password=True)
            db.add(admin)
            db.commit()
            (data_dir / 'OWNER_LOGIN.txt').write_text(
                f'Disposable test server only. Keep this file private.\nPhone: {phone}\nTemporary password: {password}\n'
                'Change the password at first login. Approve test centres through the admin screen.\n', encoding='utf-8')


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--url', default=os.getenv('RENDER_EXTERNAL_URL') or os.getenv('PUBLIC_APP_URL'))
    parser.add_argument('--data-dir', type=Path, default=Path(os.getenv('TEAM_TEST_DATA_DIR', '.team-test')))
    parser.add_argument('--port', type=int, default=int(os.getenv('PORT', '8010')))
    parser.add_argument('--host', default='127.0.0.1')
    args = parser.parse_args()
    if not args.url:
        parser.error('Supply the public HTTPS origin with --url or PUBLIC_APP_URL')
    prepare(args.url, args.data_dir.resolve())
    from scripts.serve import main as serve
    serve(['--host', args.host, '--port', str(args.port)])


if __name__ == '__main__':
    main()
