"""Migrate with owner credentials; restrict the separate application role."""
import os
from alembic import command
from alembic.config import Config
import psycopg
from psycopg import sql
from app.log_keeper import configure_logging, log_event
from app.config import _database_url

def configure_runtime_role(conn,password,role_name='naivisense_app'):
    if len(password)<32: raise RuntimeError('RUNTIME_DB_PASSWORD must contain at least 32 random URL-safe characters')
    role=sql.Identifier(role_name)
    if not conn.execute('SELECT 1 FROM pg_roles WHERE rolname=%s',(role_name,)).fetchone():
        conn.execute(sql.SQL('CREATE ROLE {} LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION').format(role))
    # Managed owners cannot ALTER BYPASSRLS, including setting it to false.
    # New SQL roles default to NOBYPASSRLS. Refuse unsafe existing roles instead
    # of granting them application access or relying on a superuser downgrade.
    unsafe=conn.execute('SELECT rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls FROM pg_roles WHERE rolname=%s',(role_name,)).fetchone()
    inherited=conn.execute('''SELECT EXISTS (
        SELECT 1 FROM pg_roles parent WHERE parent.rolname<>%s
        AND (parent.rolsuper OR parent.rolcreatedb OR parent.rolcreaterole OR parent.rolreplication OR parent.rolbypassrls)
        AND pg_has_role(%s,parent.oid,'MEMBER'))''',(role_name,role_name)).fetchone()
    if not unsafe or unsafe[0] or inherited[0]:
        raise RuntimeError('Runtime database role must have no elevated privileges or administrative memberships')
    conn.execute(sql.SQL('ALTER ROLE {} PASSWORD {}').format(role,sql.Literal(password)))
    conn.execute(sql.SQL('GRANT CONNECT ON DATABASE {} TO {}').format(sql.Identifier(conn.info.dbname),role))
    conn.execute('REVOKE CREATE ON SCHEMA public FROM PUBLIC')
    conn.execute(sql.SQL('REVOKE CREATE ON SCHEMA public FROM {}').format(role))
    conn.execute(sql.SQL('GRANT USAGE ON SCHEMA public TO {}').format(role))
    conn.execute(sql.SQL('GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO {}').format(role))
    conn.execute(sql.SQL('GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO {}').format(role))
    conn.execute(sql.SQL('REVOKE INSERT, UPDATE, DELETE ON alembic_version FROM {}').format(role))
    conn.execute(sql.SQL('REVOKE UPDATE, DELETE ON audit_events, clinical_revisions, consent_events FROM {}').format(role))


def main():
    url=_database_url()
    if not url.startswith('postgresql+psycopg://'):
        raise RuntimeError('Production migrations require an explicit PostgreSQL DATABASE_URL')
    password=os.environ['RUNTIME_DB_PASSWORD']
    if len(password)<32: raise RuntimeError('RUNTIME_DB_PASSWORD must contain at least 32 random URL-safe characters')
    migration=Config('alembic.ini')
    migration.attributes['keep_log_keeper']=True
    command.upgrade(migration,'head')
    with psycopg.connect(url.replace('postgresql+psycopg://','postgresql://',1),connect_timeout=15) as conn:
        configure_runtime_role(conn,password)
    log_event('MIGRATIONS_COMPLETE',component='migration',dedupe=False)

if __name__=='__main__':
    configure_logging()
    try:main()
    except Exception as error:
        log_event('MIGRATION_FAILED',error=error,component='migration',dedupe=False)
        raise SystemExit(1) from None
