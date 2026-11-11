"""Copy a frozen SQLite snapshot into an empty, migrated PostgreSQL database.

This never deletes target rows, migrates schemas, changes encryption keys or
switches the live application. Stop application writes and take a fresh SQLite
backup before the final copy; keep the old database for rollback.
"""
from __future__ import annotations

import argparse
from datetime import date, datetime, timezone
import hashlib
import json
from pathlib import Path
import sqlite3
import sys

from dotenv import dotenv_values
from sqlalchemy import create_engine, func, inspect, select, text
from sqlalchemy.engine import make_url

ROOT = Path(__file__).resolve().parents[1]


def canonical(value):
    if isinstance(value, datetime):
        return (value.replace(tzinfo=timezone.utc) if value.tzinfo is None
                else value.astimezone(timezone.utc)).isoformat()
    if isinstance(value, date):
        return value.isoformat()
    if isinstance(value, dict):
        return {key: canonical(item) for key, item in value.items()}
    if isinstance(value, (tuple, list)):
        return [canonical(item) for item in value]
    return value


def fingerprint(rows):
    encoded = json.dumps(canonical(rows), sort_keys=True, ensure_ascii=False,
                         separators=(',', ':'), allow_nan=False).encode()
    return hashlib.sha256(encoded).hexdigest()


def self_reference_order(table, rows):
    """Insert centre heads before staff without disabling foreign keys."""
    constraints = [fk for fk in table.foreign_key_constraints
                   if fk.referred_table is table]
    pending = list(rows)
    ordered = []
    present = {tuple(fk.column_keys): set() for fk in constraints}
    while pending:
        ready = []
        for row in pending:
            if all(any(row[column] is None for column in fk.column_keys)
                   or tuple(row[column] for column in fk.column_keys)
                   in present[tuple(fk.column_keys)] for fk in constraints):
                ready.append(row)
        if not ready:
            raise ValueError('Self-references contain a cycle or missing row: ' + table.name)
        for row in ready:
            ordered.append(row)
            pending.remove(row)
            for fk in constraints:
                present[tuple(fk.column_keys)].add(
                    tuple(row[element.column.name] for element in fk.elements))
    return ordered


def transfer(source_connection, target_connection, metadata):
    """Caller owns the target transaction; verification failure rolls it back."""
    tables = list(metadata.sorted_tables)
    if any(target_connection.scalar(select(func.count()).select_from(table)) for table in tables):
        raise ValueError('Target contains application rows; refusing to merge or replace data')
    report = {}
    for table in tables:
        query = select(table).order_by(*table.primary_key.columns)
        rows = [dict(row) for row in source_connection.execute(query).mappings()]
        ordered = self_reference_order(table, rows)
        for offset in range(0, len(ordered), 250):
            target_connection.execute(table.insert(), ordered[offset:offset + 250])
        copied = [dict(row) for row in target_connection.execute(query).mappings()]
        if len(copied) != len(rows) or fingerprint(copied) != fingerprint(rows):
            raise ValueError('Post-copy content verification failed: ' + table.name)
        report[table.name] = {'rows': len(rows), 'content_sha256': fingerprint(rows)}
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--source-sha256', required=True)
    parser.add_argument('--env-file', type=Path, required=True)
    parser.add_argument('--expected-host', required=True)
    parser.add_argument('--expected-database', required=True)
    parser.add_argument('--receipt', type=Path, required=True)
    parser.add_argument('--execute', action='store_true')
    args = parser.parse_args(argv)
    source_path = args.source.resolve(strict=True)
    if args.source.is_symlink() or hashlib.sha256(source_path.read_bytes()).hexdigest() != args.source_sha256:
        raise ValueError('Source is not the pinned backup snapshot')
    values = dotenv_values(args.env_file)
    target_url = make_url(values['MIGRATION_DATABASE_URL'])
    if (target_url.drivername != 'postgresql+psycopg'
            or target_url.host != args.expected_host
            or target_url.database != args.expected_database):
        raise ValueError('Destination does not match the explicitly named PostgreSQL target')
    if (source_path.with_name(source_path.name + '-wal').exists()
            or source_path.with_name(source_path.name + '-journal').exists()):
        raise ValueError('Use a frozen backup snapshot, not a running SQLite database')
    with sqlite3.connect(source_path.as_uri() + '?mode=ro', uri=True) as source:
        if source.execute('pragma integrity_check').fetchone()[0] != 'ok' or source.execute('pragma foreign_key_check').fetchall():
            raise ValueError('Source SQLite integrity/foreign-key check failed')
    sys.path.insert(0, str(ROOT / 'backend'))
    from app.db import Base
    from app import models  # noqa: F401 — register all model tables
    from app.schema_version import CURRENT_REVISION
    source_engine = create_engine('sqlite+pysqlite://', creator=lambda: sqlite3.connect(
        source_path.as_uri() + '?mode=ro', uri=True))
    target_engine = create_engine(target_url, hide_parameters=True,
                                  connect_args={'connect_timeout': 15}, pool_pre_ping=True)
    try:
        source_tables = set(inspect(source_engine).get_table_names())
        expected = set(Base.metadata.tables)
        if source_tables - expected - {'alembic_version'} or not expected <= source_tables:
            raise ValueError('Source tables differ from the current application schema')
        with target_engine.connect() as target:
            if target.scalar(text('select version_num from alembic_version')) != CURRENT_REVISION:
                raise ValueError('Apply and review current Alembic migrations separately first')
            if any(target.scalar(select(func.count()).select_from(table)) for table in Base.metadata.sorted_tables):
                raise ValueError('Target is not empty; refusing to overwrite it')
        if not args.execute:
            print(json.dumps({'preflight_passed': True, 'copied': False, 'revision': CURRENT_REVISION}))
            return
        if args.receipt.exists():
            raise ValueError('Receipt exists; inspect it before repeating a copy')
        with source_engine.connect() as source, target_engine.begin() as target:
            # Serialize this tool across invocations without blocking normal app work.
            if not target.scalar(text('select pg_try_advisory_xact_lock(629145617)')):
                raise ValueError('A database copy is already running')
            tables = transfer(source, target, Base.metadata)
            if hashlib.sha256(source_path.read_bytes()).hexdigest() != args.source_sha256:
                raise ValueError('Source changed during transfer')
        receipt = {'copied': True, 'revision': CURRENT_REVISION,
                   'source_sha256': args.source_sha256, 'tables': tables,
                   'source_preserved': True, 'encryption_key_changed': False,
                   'live_application_switched': False}
        args.receipt.parent.mkdir(parents=True, exist_ok=True)
        args.receipt.write_text(json.dumps(receipt, indent=2) + '\n')
        print(json.dumps({'copied': True, 'tables': len(tables),
                          'rows': sum(item['rows'] for item in tables.values())}))
    finally:
        source_engine.dispose()
        target_engine.dispose()


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        # Driver errors may include passwords, URLs, SQL parameters or records.
        print(json.dumps({'copied': False, 'error_type': type(error).__name__,
                          'message': 'Copy refused or rolled back; inspect the named inputs and private operator context'}))
        raise SystemExit(1) from None
