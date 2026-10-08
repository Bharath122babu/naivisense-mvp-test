"""Migrate with owner credentials; restrict the separate application role."""
import os
from alembic import command
from alembic.config import Config
import psycopg
from psycopg import sql
from app.log_keeper import configure_logging, log_event

def main():
    password=os.environ['RUNTIME_DB_PASSWORD']
    if len(password)<32: raise RuntimeError('RUNTIME_DB_PASSWORD must contain at least 32 random URL-safe characters')
    migration=Config('alembic.ini')
    migration.attributes['keep_log_keeper']=True
    command.upgrade(migration,'head')
    url=os.environ['DATABASE_URL'].replace('postgresql+psycopg://','postgresql://',1)
    with psycopg.connect(url) as conn:
        role=sql.Identifier('naivisense_app')
        if not conn.execute("SELECT 1 FROM pg_roles WHERE rolname='naivisense_app'").fetchone():
            conn.execute(sql.SQL('CREATE ROLE {} LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION').format(role))
        conn.execute(sql.SQL('ALTER ROLE {} NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD {}').format(role,sql.Literal(password)))
        conn.execute(sql.SQL('GRANT CONNECT ON DATABASE {} TO {}').format(sql.Identifier(conn.info.dbname),role))
        conn.execute('REVOKE CREATE ON SCHEMA public FROM PUBLIC')
        conn.execute(sql.SQL('REVOKE CREATE ON SCHEMA public FROM {}').format(role))
        conn.execute(sql.SQL('GRANT USAGE ON SCHEMA public TO {}').format(role))
        conn.execute(sql.SQL('GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO {}').format(role))
        conn.execute(sql.SQL('GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO {}').format(role))
        conn.execute(sql.SQL('REVOKE INSERT, UPDATE, DELETE ON alembic_version FROM {}').format(role))
        conn.execute(sql.SQL('REVOKE UPDATE, DELETE ON audit_events FROM {}').format(role))
    log_event('MIGRATIONS_COMPLETE',component='migration',dedupe=False)

if __name__=='__main__':
    configure_logging()
    try:main()
    except Exception as error:
        log_event('MIGRATION_FAILED',error=error,component='migration',dedupe=False)
        raise SystemExit(1) from None
