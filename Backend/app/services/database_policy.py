"""Check effective runtime privileges when starting or probing production."""
from sqlalchemy import text


def require_runtime_role(connection):
    elevated = connection.execute(text('''
        SELECT EXISTS (
            SELECT 1 FROM pg_roles
            WHERE (rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls)
              AND (rolname = current_user OR pg_has_role(current_user, oid, 'MEMBER'))
        )
    ''')).scalar_one()
    if elevated:
        raise RuntimeError('Production API must use a database role without administrative privileges or memberships')
    protected = connection.execute(text('''
        SELECT has_schema_privilege(current_user, 'public', 'CREATE')
            OR has_table_privilege(current_user, 'alembic_version', 'INSERT,UPDATE,DELETE,TRUNCATE')
            OR has_table_privilege(current_user, 'audit_events', 'UPDATE,DELETE,TRUNCATE')
            OR has_table_privilege(current_user, 'clinical_revisions', 'UPDATE,DELETE,TRUNCATE')
            OR has_table_privilege(current_user, 'consent_events', 'UPDATE,DELETE,TRUNCATE')
    ''')).scalar_one()
    if protected:
        raise RuntimeError('Production API database role can modify protected schema or history')
