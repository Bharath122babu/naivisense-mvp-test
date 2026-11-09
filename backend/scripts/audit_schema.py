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
    upgrade=next(node for node in tree.body if isinstance(node,ast.FunctionDef) and node.name=='upgrade')
    parents={child:parent for parent in ast.walk(upgrade) for child in ast.iter_child_nodes(parent)}
    helpers={node.name:node for node in ast.walk(tree) if isinstance(node,ast.FunctionDef) and node.name not in {'upgrade','downgrade'}}

    def column_names(node):
        if isinstance(node,ast.Starred):return column_names(node.value)
        if isinstance(node,(ast.List,ast.Tuple)):
            return [name for child in node.elts for name in column_names(child)]
        if isinstance(node,ast.Call):
            if isinstance(node.func,ast.Attribute) and node.func.attr=='Column':
                return [ast.literal_eval(node.args[0])]
            if isinstance(node.func,ast.Name) and node.func.id in helpers:
                returns=[item for item in helpers[node.func.id].body if isinstance(item,ast.Return)]
                if len(returns)!=1:raise RuntimeError('Unsupported column helper in '+incremental.name)
                return column_names(returns[0].value)
        if isinstance(node,ast.Name):
            parent=parents.get(node)
            while parent:
                if isinstance(parent,ast.For) and isinstance(parent.target,ast.Name) and parent.target.id==node.id:
                    return column_names(parent.iter)
                parent=parents.get(parent)
            raise RuntimeError('Unresolved migration column '+node.id+' in '+incremental.name)
        return []

    for node in ast.walk(upgrade):
        if isinstance(node,ast.Call) and isinstance(node.func,ast.Attribute) and node.func.attr=='create_table':
            table_name=ast.literal_eval(node.args[0])
            columns=[]
            for column in node.args[1:]:
                columns.extend(name+' COLUMN' for name in column_names(column))
            blocks[table_name]='\n'.join(columns)
        if isinstance(node,ast.Call) and isinstance(node.func,ast.Attribute) and node.func.attr=='add_column':
            table_name=ast.literal_eval(node.args[0])
            names=column_names(node.args[1])
            if not names:raise RuntimeError('Unresolved added column in '+incremental.name)
            blocks[table_name]+='\n'+'\n'.join(name+' COLUMN' for name in names)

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
