"""Verify that the frozen baseline migration still matches the portable ORM schema.

The pgvector `knowledge_chunks.embedding` column is migration-owned because SQLite
is used for portable tests; it is checked separately in this script.
"""
from __future__ import annotations

import re
import ast
import sys
from pathlib import Path

BACKEND_ROOT = Path(__file__).resolve().parents[1]
if str(BACKEND_ROOT) not in sys.path:
    sys.path.insert(0, str(BACKEND_ROOT))

from app import models  # noqa: F401,E402
from app.db import Base  # noqa: E402

migration = BACKEND_ROOT / "alembic" / "versions" / "0001_python_postgres.py"
source = migration.read_text()
blocks = dict(re.findall(r"CREATE TABLE\s+([a-z_]+)\s*\((.*?)\n\);", source, re.S))
# Include explicit tables added by incremental Alembic migrations.
for incremental in sorted(migration.parent.glob('*.py')):
    if incremental==migration: continue
    tree=ast.parse(incremental.read_text())
    for node in ast.walk(tree):
        if isinstance(node,ast.Call) and isinstance(node.func,ast.Attribute) and node.func.attr=='create_table':
            table_name=ast.literal_eval(node.args[0])
            columns=[]
            for column in node.args[1:]:
                if isinstance(column,ast.Call) and isinstance(column.func,ast.Attribute) and column.func.attr=='Column':
                    columns.append(ast.literal_eval(column.args[0])+' COLUMN')
            blocks[table_name]='\n'.join(columns)
        if isinstance(node,ast.Call) and isinstance(node.func,ast.Attribute) and node.func.attr=='add_column':
            table_name=ast.literal_eval(node.args[0])
            column_name=ast.literal_eval(node.args[1].args[0])
            blocks[table_name]+='\n'+column_name+' COLUMN'

orm_tables = set(Base.metadata.tables)
migration_tables = set(blocks)
errors: list[str] = []

if orm_tables != migration_tables:
    errors.append(f"missing tables: {sorted(orm_tables-migration_tables)}")
    errors.append(f"extra tables: {sorted(migration_tables-orm_tables)}")

for name, table in Base.metadata.tables.items():
    body = blocks.get(name, "")
    migration_columns: set[str] = set()
    for raw in body.splitlines():
        line = raw.strip().rstrip(",")
        if not line or line.startswith(("PRIMARY KEY", "FOREIGN KEY", "UNIQUE", "CONSTRAINT")):
            continue
        match = re.match(r"([a-z_][a-z0-9_]*)\s+", line)
        if match:
            migration_columns.add(match.group(1))
    orm_columns = {column.name for column in table.columns}
    if name == "knowledge_chunks":
        migration_columns.discard("embedding")
    if migration_columns != orm_columns:
        errors.append(
            f"{name}: missing={sorted(orm_columns-migration_columns)} "
            f"extra={sorted(migration_columns-orm_columns)}"
        )

required_sql = [
    "CREATE EXTENSION IF NOT EXISTS vector",
    "embedding vector(768)",
    "USING hnsw (embedding vector_cosine_ops)",
    "uq_home_plan_one_active",
    "uq_diet_plan_one_active",
]
for needle in required_sql:
    if needle not in source:
        errors.append(f"migration missing required SQL: {needle}")

if errors:
    print("schema_audit=FAILED")
    for error in errors:
        print(error)
    raise SystemExit(1)

print(f"schema_audit=ok orm_tables={len(orm_tables)} migration_tables={len(migration_tables)} vector_dimensions=768")
