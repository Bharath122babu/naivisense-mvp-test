"""Fail-closed production credentials, staging isolation and shared-clinic sockets."""
import asyncio
from dataclasses import replace
import importlib.util
from pathlib import Path
from unittest.mock import AsyncMock
from types import SimpleNamespace

import pytest
from app.config import Settings
from app.services.database_policy import require_runtime_role

ROOT = Path(__file__).resolve().parents[2]


@pytest.mark.parametrize('database_url',[None,'sqlite:///must-not-migrate.db'])
def test_production_migration_refuses_missing_or_sqlite_database_before_schema_writes(monkeypatch,database_url):
    from scripts import migrate_production
    if database_url is None:monkeypatch.delenv('DATABASE_URL',raising=False)
    else:monkeypatch.setenv('DATABASE_URL',database_url)
    monkeypatch.setenv('RUNTIME_DB_PASSWORD','x'*48)
    def forbidden(*_):raise AssertionError('Migration must validate its PostgreSQL target before schema writes')
    monkeypatch.setattr(migrate_production.command,'upgrade',forbidden)
    with pytest.raises(RuntimeError,match='PostgreSQL'):
        migrate_production.main()


@pytest.mark.parametrize('answers',[(True,),(False,True)])
def test_runtime_database_role_rejects_administration_or_protected_history(answers):
    values=iter(answers)
    connection=SimpleNamespace(execute=lambda *_:SimpleNamespace(scalar_one=lambda:next(values)))
    with pytest.raises(RuntimeError,match='Production API'):
        require_runtime_role(connection)


def test_runtime_database_role_accepts_restricted_permissions():
    connection=SimpleNamespace(execute=lambda *_:SimpleNamespace(scalar_one=lambda:False))
    require_runtime_role(connection)


def test_readiness_rechecks_database_role_after_privilege_changes(client,monkeypatch):
    from app import main
    from app.schema_version import CURRENT_REVISION
    calls=[]
    class Connection:
        def __enter__(self):return self
        def __exit__(self,*_):pass
        def execute(self,*_):return SimpleNamespace(scalar_one_or_none=lambda:CURRENT_REVISION)
    def changed_role(_):
        calls.append(True)
        raise RuntimeError('Injected privilege drift')
    monkeypatch.setattr(main,'settings',replace(main.settings,environment='production'))
    monkeypatch.setattr(main,'engine',SimpleNamespace(connect=Connection,dialect=SimpleNamespace(name='postgresql')))
    monkeypatch.setattr(main,'require_runtime_role',changed_role)
    result=client.get('/ready')
    assert result.status_code==503 and result.json()['error']['code']=='DATABASE_UNAVAILABLE'
    assert calls==[True]


def production_settings():
    return Settings(environment='production', public_test_mode=False,
                    database_url='postgresql+psycopg://runtime:unpublished-password@db/production',
                    jwt_access_secret='a'*48, jwt_refresh_secret='b'*48,
                    google_oauth_state_secret='c'*48, field_encryption_key='d'*48,
                    public_app_url='https://care.example.test', allowed_origins='https://care.example.test',
                    auto_create_schema=False, jobs_enabled=True, tunnel_mode=False,
                    recovery_smtp_host='smtp.example.test', recovery_smtp_user='sender',
                    recovery_smtp_password='private-placeholder-only', recovery_smtp_from='care@example.test',
                    google_client_id='', google_client_secret='', max_request_bytes=170*1024*1024)


@pytest.mark.parametrize('left,right',[
    ('jwt_access_secret','jwt_refresh_secret'),('jwt_access_secret','google_oauth_state_secret'),
    ('jwt_access_secret','field_encryption_key'),('jwt_refresh_secret','google_oauth_state_secret'),
    ('jwt_refresh_secret','field_encryption_key'),('google_oauth_state_secret','field_encryption_key'),
])
def test_production_rejects_reuse_of_any_security_key(left,right):
    s=production_settings()
    s.validate_production()
    with pytest.raises(RuntimeError,match='must all be different'):
        replace(s,**{right:getattr(s,left)}).validate_production()


def test_capacity_refuses_remote_existing_or_credentialed_environment(monkeypatch):
    spec=importlib.util.spec_from_file_location('capacity_probe',ROOT/'tools/verify_staging_capacity.py')
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    good={'CI':'true','DATABASE_URL':'postgresql+psycopg://test@127.0.0.1/naivisense_capacity_test',
          'REDIS_URL':'redis://127.0.0.1:6379/14','GEMINI_API_KEY':'','GOOGLE_CLIENT_SECRET':'','RECOVERY_SMTP_PASSWORD':''}
    for key,value in good.items():monkeypatch.setenv(key,value)
    module.validate_environment()
    for key,value in [('CI','false'),('DATABASE_URL','postgresql+psycopg://test@remote/naivisense_capacity_test'),
                      ('DATABASE_URL','postgresql+psycopg://test@localhost/production'),
                      ('REDIS_URL','redis://localhost:6379/0'),('GEMINI_API_KEY','real-provider-key')]:
        monkeypatch.setenv(key,value)
        with pytest.raises(RuntimeError,match='credential-free CI'):module.validate_environment()
        monkeypatch.setenv(key,good[key])


def test_socket_connection_uses_configured_ip_budget_and_retains_user_budget(monkeypatch):
    from app import realtime
    calls=[]
    monkeypatch.setattr(realtime,'settings',replace(realtime.settings,socket_connect_ip_per_minute=300))
    monkeypatch.setattr(realtime,'_budget',lambda key,limit:calls.append((key,limit)))
    monkeypatch.setattr(realtime,'_authenticate',lambda token:('synthetic-user','synthetic-centre'))
    monkeypatch.setattr(realtime.sio,'save_session',AsyncMock())
    monkeypatch.setattr(realtime.sio,'enter_room',AsyncMock())
    assert asyncio.run(realtime.connect('sid',{'REMOTE_ADDR':'clinic-network'},{'token':'synthetic'})) is True
    assert calls==[('socket:connect:ip:clinic-network',300),('socket:connect:user:synthetic-user',20)]


def test_socket_ip_rejection_happens_before_authentication(monkeypatch):
    from app import realtime
    def denied(*_):raise RuntimeError('budget exhausted')
    def forbidden(*_):raise AssertionError('Rejected connections must not authenticate')
    monkeypatch.setattr(realtime,'_budget',denied)
    monkeypatch.setattr(realtime,'_authenticate',forbidden)
    assert asyncio.run(realtime.connect('sid',{'REMOTE_ADDR':'clinic-network'},{'token':'synthetic'})) is False
