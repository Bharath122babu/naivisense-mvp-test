"""Cloud URL compatibility and explicit refusal of local-database fallback."""
from dataclasses import replace
import pytest
from app.config import Settings, _database_url, get_settings


@pytest.mark.parametrize('scheme', ['postgres://', 'postgresql://', 'postgresql+psycopg://'])
def test_managed_database_url_uses_the_installed_driver(monkeypatch, scheme):
    monkeypatch.setenv('DATABASE_URL', scheme + 'app:private-placeholder@db.example.test/care?sslmode=verify-full')
    assert _database_url() == 'postgresql+psycopg://app:private-placeholder@db.example.test/care?sslmode=verify-full'


def test_local_url_is_preserved(monkeypatch):
    monkeypatch.setenv('DATABASE_URL', 'sqlite:///local-test.db')
    assert _database_url() == 'sqlite:///local-test.db'


@pytest.mark.parametrize('environment',['development','test','testing'])
@pytest.mark.parametrize('guard',['REQUIRE_POSTGRES','REQUIRE_MANAGED_DATA'])
def test_explicit_postgres_guard_is_enforced_before_engine_creation(monkeypatch,environment,guard):
    monkeypatch.setenv('ENVIRONMENT',environment)
    monkeypatch.setenv('PUBLIC_TEST_MODE','false')
    monkeypatch.setenv('REQUIRE_POSTGRES','false')
    monkeypatch.setenv('REQUIRE_MANAGED_DATA','false')
    monkeypatch.setenv(guard,'true')
    monkeypatch.setenv('DATABASE_URL','sqlite:///must-not-create.db')
    get_settings.cache_clear()
    try:
        with pytest.raises(RuntimeError,match='PostgreSQL'):
            get_settings()
    finally:
        get_settings.cache_clear()


def test_managed_test_profile_rejects_sqlite_missing_redis_and_auto_creation():
    settings = Settings(environment='testing', public_test_mode=True, require_managed_data=True,
                        database_url='postgresql+psycopg://app@database/care',
                        redis_url='rediss://redis.example.test:6379/0', auto_create_schema=False,
                        public_app_url='https://care.example.test', allowed_origins='https://care.example.test',
                        jwt_access_secret='a'*48, jwt_refresh_secret='b'*48,
                        google_oauth_state_secret='c'*48, field_encryption_key='d'*48,
                        tunnel_mode=False, api_workers=1)
    settings.validate_public_test()
    with pytest.raises(RuntimeError, match='migrated PostgreSQL'):
        replace(settings, database_url='sqlite:///fallback.db').validate_public_test()
    with pytest.raises(RuntimeError, match='migrated PostgreSQL'):
        replace(settings, auto_create_schema=True).validate_public_test()
    with pytest.raises(RuntimeError, match='explicit Redis'):
        replace(settings, redis_url='').validate_public_test()
    # PostgreSQL can be cut over independently while Redis consent is pending.
    postgres_only = replace(settings, require_managed_data=False, require_postgres=True, redis_url='')
    postgres_only.validate_public_test()
    with pytest.raises(RuntimeError, match='migrated PostgreSQL'):
        replace(postgres_only, database_url='sqlite:///fallback.db').validate_public_test()
