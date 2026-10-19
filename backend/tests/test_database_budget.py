from dataclasses import replace
import pytest
from sqlalchemy import create_engine
from sqlalchemy.exc import TimeoutError
from app.config import get_settings
from app.db import engine_options


def test_connection_budget_counts_every_worker_replica_and_reserve():
    settings=replace(get_settings(),database_pool_size=4,database_max_overflow=1,
                     api_workers=2,api_replicas=3,database_admin_reserve=2,database_connection_budget=32)
    settings.validate_database_budget()
    with pytest.raises(RuntimeError,match='exceed'):
        replace(settings,database_connection_budget=31).validate_database_budget()
    with pytest.raises(RuntimeError,match='bounded'):
        replace(settings,database_max_overflow=-1).validate_database_budget()
    with pytest.raises(RuntimeError,match='bounded'):
        replace(settings,database_idle_timeout_ms=-1).validate_database_budget()
    replace(settings,database_idle_timeout_ms=15000).validate_database_budget()


def test_exhausted_pool_times_out_instead_of_unbounded_overflow(tmp_path):
    settings=replace(get_settings(),database_url='sqlite:///'+str(tmp_path/'bounded.db'),
                     database_pool_size=1,database_max_overflow=0,database_pool_timeout=0.02)
    engine=create_engine(settings.database_url,**engine_options(settings))
    try:
        with engine.connect():
            with pytest.raises(TimeoutError):
                engine.connect()
        with engine.connect() as connection:
            assert connection.exec_driver_sql('SELECT 1').scalar_one()==1
    finally:engine.dispose()


def test_postgres_runtime_has_transaction_local_timeouts():
    from app.db import engine
    if engine.dialect.name!='postgresql':pytest.skip('Requires disposable PostgreSQL')
    with engine.connect() as db:
        assert db.exec_driver_sql('SHOW statement_timeout').scalar_one()=='15s'
        assert db.exec_driver_sql('SHOW lock_timeout').scalar_one()=='2s'
        assert db.exec_driver_sql('SHOW idle_in_transaction_session_timeout').scalar_one()=='0'
