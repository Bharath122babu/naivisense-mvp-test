"""Run against the migrated staging database, never against SQLite."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from sqlalchemy import inspect,text
from app.schema_version import CURRENT_REVISION
from app.db import engine,Base
from app import models
from app.config import get_settings
from app.services.database_policy import require_runtime_role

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
        require_runtime_role(db)
print('PostgreSQL migrations, tables, pgvector and configured role checks passed')
