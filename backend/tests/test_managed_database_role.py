"""A managed database owner can create the API role without superuser ALTERs."""
import os
import secrets
import uuid
import pytest
import psycopg
from psycopg import sql
from sqlalchemy.engine import make_url
from sqlalchemy import create_engine
from sqlalchemy.pool import NullPool
from scripts.migrate_production import configure_runtime_role
from app.services.database_policy import require_runtime_role


@pytest.mark.skipif(not os.getenv('NAIVISENSE_TEST_POSTGRES_URL'), reason='Requires disposable PostgreSQL roles')
def test_runtime_role_has_no_administration_or_audit_rewrite_permissions():
    parsed = make_url(os.environ['NAIVISENSE_TEST_POSTGRES_URL'])
    assert parsed.database.endswith('_test')
    role = 'managed_api_test_' + uuid.uuid4().hex[:12]
    parent = 'managed_parent_test_' + uuid.uuid4().hex[:12]
    password = secrets.token_hex(32)
    url = parsed.set(drivername='postgresql').render_as_string(hide_password=False)
    with psycopg.connect(url, autocommit=True) as owner:
        try:
            with owner.transaction():
                configure_runtime_role(owner, password, role)
            api_url = parsed.set(drivername='postgresql', username=role, password=password).render_as_string(hide_password=False)
            with psycopg.connect(api_url) as app:
                assert app.execute('SELECT rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls FROM pg_roles WHERE rolname=current_user').fetchone() == (False,)
                assert app.execute("SELECT has_table_privilege(current_user,'users','SELECT'),has_table_privilege(current_user,'users','INSERT'),has_schema_privilege(current_user,'public','CREATE'),has_table_privilege(current_user,'audit_events','UPDATE'),has_table_privilege(current_user,'audit_events','DELETE'),has_table_privilege(current_user,'alembic_version','UPDATE')").fetchone() == (True, True, False, False, False, False)
            runtime=create_engine(parsed.set(username=role,password=password),poolclass=NullPool)
            try:
                with runtime.connect() as app:require_runtime_role(app)
                owner.execute(sql.SQL('CREATE ROLE {} NOLOGIN CREATEDB').format(sql.Identifier(parent)))
                owner.execute(sql.SQL('GRANT {} TO {}').format(sql.Identifier(parent),sql.Identifier(role)))
                with runtime.connect() as app,pytest.raises(RuntimeError,match='administrative'):
                    require_runtime_role(app)
                owner.execute(sql.SQL('REVOKE {} FROM {}').format(sql.Identifier(parent),sql.Identifier(role)))
                owner.execute(sql.SQL('GRANT UPDATE ON audit_events TO {}').format(sql.Identifier(role)))
                with runtime.connect() as app,pytest.raises(RuntimeError,match='protected'):
                    require_runtime_role(app)
            finally:
                runtime.dispose()
            # An accidentally elevated role is refused, never silently adopted.
            owner.execute(sql.SQL('ALTER ROLE {} CREATEDB').format(sql.Identifier(role)))
            with pytest.raises(RuntimeError, match='no elevated privileges'), owner.transaction():
                configure_runtime_role(owner, password, role)
        finally:
            # A managed owner can revoke its own grants without SET ROLE or
            # superuser-only cleanup of another role's owned objects.
            owner.execute(sql.SQL('REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM {}').format(sql.Identifier(role)))
            owner.execute(sql.SQL('REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public FROM {}').format(sql.Identifier(role)))
            owner.execute(sql.SQL('REVOKE ALL PRIVILEGES ON SCHEMA public FROM {}').format(sql.Identifier(role)))
            owner.execute(sql.SQL('REVOKE ALL PRIVILEGES ON DATABASE {} FROM {}').format(sql.Identifier(owner.info.dbname),sql.Identifier(role)))
            owner.execute(sql.SQL('DROP ROLE {}').format(sql.Identifier(role)))
            owner.execute(sql.SQL('DROP ROLE IF EXISTS {}').format(sql.Identifier(parent)))
