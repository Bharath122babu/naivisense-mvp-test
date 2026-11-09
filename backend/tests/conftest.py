from __future__ import annotations
import os
from pathlib import Path
import shutil
import tempfile

TEST_ROOT=Path(tempfile.mkdtemp(prefix='naivisense_pytest_'))
DB=TEST_ROOT / 'naivisense.db'
UPLOADS=TEST_ROOT / 'uploads'
POSTGRES_URL=os.environ.get('NAIVISENSE_TEST_POSTGRES_URL')
if os.environ.get('NAIVISENSE_REQUIRE_INTEGRATION')=='true' and (not POSTGRES_URL or not os.environ.get('NAIVISENSE_TEST_REDIS_URL')):
    raise RuntimeError('Required integration checks need disposable PostgreSQL and Redis URLs')
if POSTGRES_URL:
    from sqlalchemy.engine import make_url
    parsed=make_url(POSTGRES_URL)
    if parsed.get_backend_name()!='postgresql' or not (parsed.database or '').endswith('_test'):
        raise RuntimeError('PostgreSQL tests require an explicitly supplied disposable database ending in _test')
os.environ.update({
    'DATABASE_URL': POSTGRES_URL or f'sqlite:///{DB.as_posix()}',
    'AUTO_CREATE_SCHEMA': 'false' if POSTGRES_URL else 'true',
    'ENVIRONMENT': 'development',
    'UPLOAD_DIR': str(UPLOADS),
    'JWT_ACCESS_SECRET': 'a'*48,
    'JWT_REFRESH_SECRET': 'b'*48,
    'GOOGLE_OAUTH_STATE_SECRET': 'c'*48,
    'FIELD_ENCRYPTION_KEY': 'd'*48,
    'RATE_LIMIT_PER_MINUTE': '10000',
    'AUTH_RATE_LIMIT_PER_MINUTE': '10000',
    'GEMINI_API_KEY': '',
    'AI_GENERATION_PROVIDER':'gemini','AI_APPROVED_PROVIDERS':'gemini',
    'DEEPSEEK_API_KEY':'','MIMO_API_KEY':'',
    'CLAMAV_HOST':'',
    'GOOGLE_CLIENT_ID':'','GOOGLE_CLIENT_SECRET':'',
    'RECOVERY_SMTP_HOST':'','RECOVERY_SMTP_USER':'','RECOVERY_SMTP_PASSWORD':'',
    'JOBS_ENABLED': 'false',
    'AUTO_SCHEDULE_RECURRING_SESSIONS': 'false',
    # Legacy fixtures have no availability; dedicated tests exercise strict
    # launch behavior. Production always enforces configured availability.
    'REQUIRE_EXPLICIT_AVAILABILITY': 'false',
    'LOG_DIR': str(TEST_ROOT / 'logs'),
})

import pytest
from fastapi.testclient import TestClient
from app.main import app
from app.schema_version import CURRENT_REVISION
if POSTGRES_URL:
    from app.db import engine
    from sqlalchemy import text
    with engine.connect() as db:
        if db.execute(text('SELECT version_num FROM alembic_version')).scalar_one()!=CURRENT_REVISION:
            raise RuntimeError('Migrate the disposable PostgreSQL test database before pytest')

@pytest.fixture(scope='session')
def client():
    with TestClient(app) as c:
        yield c
    shutil.rmtree(TEST_ROOT, ignore_errors=True)


def pytest_sessionfinish(session,exitstatus):
    if os.environ.get('NAIVISENSE_REQUIRE_INTEGRATION')=='true':
        reporter=session.config.pluginmanager.get_plugin('terminalreporter')
        if reporter and reporter.stats.get('skipped'):
            session.exitstatus=1


@pytest.fixture
def calendar_remote(monkeypatch):
    """Model provider lookup separately from each test's create/update callbacks."""
    from app.services import google_calendar
    seen=set()
    def lookup(db,center,event_id,**kwargs):
        assert not db.in_transaction()
        existed=event_id in seen or event_id=='existing-event'
        seen.add(event_id)
        return {'id':event_id} if existed else None
    monkeypatch.setattr(google_calendar,'get_event',lookup)
    return seen
