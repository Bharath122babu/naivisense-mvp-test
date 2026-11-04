"""Run against the migrated staging database, never against SQLite."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from sqlalchemy import inspect,text
from app.schema_version import CURRENT_REVISION
from app.db import engine,Base
from app import models
from app.config import get_settings

assert engine.dialect.name=='postgresql','PostgreSQL is required for this check'
inspector=inspect(engine)
for name,table in Base.metadata.tables.items():
    actual={c['name'] for c in inspector.get_columns(name)}
    expected={c.name for c in table.columns}
    if name=='knowledge_chunks':actual.discard('embedding')
    assert actual==expected,(name,actual-expected,expected-actual)
with engine.connect() as db:
    assert db.execute(text('SELECT version_num FROM alembic_version')).scalar_one()==CURRENT_REVISION
    assert db.execute(text("SELECT extname FROM pg_extension WHERE extname='vector'")).scalar_one()=='vector'
    if get_settings().production_like:
        assert db.execute(text('SELECT rolsuper OR rolcreatedb OR rolcreaterole FROM pg_roles WHERE rolname=current_user')).scalar_one() is False
        assert db.execute(text("SELECT has_table_privilege(current_user,'audit_events','DELETE')")).scalar_one() is False
        assert db.execute(text("SELECT has_table_privilege(current_user,'clinical_revisions','UPDATE') OR has_table_privilege(current_user,'clinical_revisions','DELETE')")).scalar_one() is False
        assert db.execute(text("SELECT has_table_privilege(current_user,'consent_events','UPDATE') OR has_table_privilege(current_user,'consent_events','DELETE')")).scalar_one() is False
        assert db.execute(text("SELECT has_table_privilege(current_user,'alembic_version','UPDATE')")).scalar_one() is False
print('PostgreSQL migrations, tables, pgvector and configured role checks passed')
