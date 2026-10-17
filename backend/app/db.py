from __future__ import annotations
from sqlalchemy import create_engine, event
from sqlalchemy.orm import DeclarativeBase, sessionmaker
from .config import get_settings

class Base(DeclarativeBase):
    pass

settings=get_settings()
def engine_options(configuration):
    sqlite=configuration.database_url.startswith('sqlite')
    options=dict(pool_pre_ping=True, pool_recycle=300, hide_parameters=True, future=True,
                 connect_args={'check_same_thread':False} if sqlite else {'connect_timeout':5})
    # Preserve SQLite memory-engine compatibility; production uses PostgreSQL.
    if not sqlite or ':memory:' not in configuration.database_url:
        options.update(pool_size=configuration.database_pool_size,
                       max_overflow=configuration.database_max_overflow,
                       pool_timeout=configuration.database_pool_timeout)
    return options

engine=create_engine(settings.database_url, **engine_options(settings))
if engine.dialect.name=='postgresql':
    @event.listens_for(engine, 'begin')
    def _transaction_limits(connection):
        # Transaction-local settings also work with managed transaction poolers;
        # they neither leak into another tenant's connection nor affect the
        # separate migration/backup engines.
        connection.exec_driver_sql(
            "SELECT set_config('statement_timeout',%s,true), "
            "set_config('lock_timeout',%s,true), "
            "set_config('idle_in_transaction_session_timeout',%s,true)",
            (str(settings.database_statement_timeout_ms),str(settings.database_lock_timeout_ms),
             str(settings.database_idle_timeout_ms)))
if settings.database_url.startswith("sqlite"):
    @event.listens_for(engine, "connect")
    def _sqlite_fk(dbapi_connection, _):
        cur=dbapi_connection.cursor(); cur.execute("PRAGMA foreign_keys=ON"); cur.close()
SessionLocal=sessionmaker(bind=engine, autoflush=False, expire_on_commit=False, future=True)

def get_db():
    db=SessionLocal()
    try:
        yield db
    finally:
        db.close()
