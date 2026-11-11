"""Data-copy safety: identity relationships, JSON, timestamps and atomic refusal."""
from datetime import datetime, timezone
import importlib.util
from pathlib import Path

import pytest
import sqlalchemy as sa
import os
import uuid

spec = importlib.util.spec_from_file_location('database_copy', Path(__file__).resolve().parents[2] / 'tools/migrate_sqlite_to_postgres.py')
copy = importlib.util.module_from_spec(spec)
spec.loader.exec_module(copy)


def fixture_databases(tmp_path):
    metadata = sa.MetaData()
    users = sa.Table('users', metadata,
                     sa.Column('id', sa.String, primary_key=True),
                     sa.Column('parent', sa.String, sa.ForeignKey('users.id')),
                     sa.Column('settings', sa.JSON), sa.Column('active', sa.Boolean),
                     sa.Column('created', sa.DateTime(timezone=True)))
    records = sa.Table('records', metadata,
                       sa.Column('id', sa.String, primary_key=True),
                       sa.Column('owner', sa.String, sa.ForeignKey('users.id')))
    source = sa.create_engine('sqlite:///' + str(tmp_path / 'source.db'))
    target = sa.create_engine('sqlite:///' + str(tmp_path / 'target.db'))
    @sa.event.listens_for(target, 'connect')
    def foreign_keys(connection, _):
        connection.execute('pragma foreign_keys=on')
    metadata.create_all(source)
    metadata.create_all(target)
    now = datetime(2026, 10, 17, tzinfo=timezone.utc)
    with source.begin() as conn:
        conn.execute(users.insert(), [
            {'id': 'z-root', 'parent': None, 'settings': {'words': ['care', 'ಮಗು']}, 'active': True, 'created': now},
            {'id': 'a-child', 'parent': 'z-root', 'settings': {'nested': {'score': 0.25}}, 'active': False, 'created': now},
        ])
        conn.execute(records.insert(), {'id': 'record', 'owner': 'a-child'})
    return source, target, metadata, users, records


def test_copy_preserves_self_references_json_dates_and_false_values(tmp_path):
    source, target, metadata, users, records = fixture_databases(tmp_path)
    try:
        with source.connect() as original, target.begin() as destination:
            result = copy.transfer(original, destination, metadata)
        assert result['users']['rows'] == 2 and result['records']['rows'] == 1
        with target.connect() as conn:
            assert conn.scalar(sa.select(users.c.settings).where(users.c.id == 'z-root')) == {'words': ['care', 'ಮಗು']}
            assert conn.scalar(sa.select(users.c.active).where(users.c.id == 'a-child')) is False
            assert conn.scalar(sa.select(records.c.owner)) == 'a-child'
            assert not conn.exec_driver_sql('pragma foreign_key_check').all()
        with source.connect() as conn:
            assert conn.scalar(sa.select(sa.func.count()).select_from(users)) == 2
    finally:
        source.dispose(); target.dispose()


def test_existing_target_is_refused_without_overwrite(tmp_path):
    source, target, metadata, users, records = fixture_databases(tmp_path)
    try:
        with target.begin() as conn:
            conn.execute(users.insert(), {'id': 'existing', 'parent': None})
        with pytest.raises(ValueError, match='Target contains'), source.connect() as original, target.begin() as destination:
            copy.transfer(original, destination, metadata)
        with target.connect() as conn:
            assert conn.scalars(sa.select(users.c.id)).all() == ['existing']
            assert conn.scalar(sa.select(sa.func.count()).select_from(records)) == 0
    finally:
        source.dispose(); target.dispose()


def test_later_foreign_key_failure_rolls_back_earlier_tables(tmp_path):
    source, target, metadata, users, records = fixture_databases(tmp_path)
    try:
        # Legacy source is intentionally corrupt; target never disables its FKs.
        with source.begin() as conn:
            conn.execute(records.update().values(owner='missing'))
        with pytest.raises(sa.exc.IntegrityError), source.connect() as original, target.begin() as destination:
            copy.transfer(original, destination, metadata)
        with target.connect() as conn:
            assert conn.scalar(sa.select(sa.func.count()).select_from(users)) == 0
            assert conn.scalar(sa.select(sa.func.count()).select_from(records)) == 0
    finally:
        source.dispose(); target.dispose()


def test_self_reference_cycle_is_refused_and_timezone_hashes_match():
    metadata = sa.MetaData()
    users = sa.Table('users', metadata, sa.Column('id', sa.String, primary_key=True),
                     sa.Column('parent', sa.String, sa.ForeignKey('users.id')))
    with pytest.raises(ValueError, match='cycle or missing'):
        copy.self_reference_order(users, [{'id': 'a', 'parent': 'b'}, {'id': 'b', 'parent': 'a'}])
    assert copy.fingerprint([{'at': datetime(2026, 10, 17)}]) == copy.fingerprint([
        {'at': datetime(2026, 10, 17, tzinfo=timezone.utc)}])


@pytest.mark.skipif(not os.getenv('NAIVISENSE_TEST_POSTGRES_URL'), reason='Requires disposable PostgreSQL')
def test_real_postgres_transfer_preserves_relationships_and_contents(tmp_path):
    url = os.environ['NAIVISENSE_TEST_POSTGRES_URL']
    assert sa.engine.make_url(url).database.endswith('_test')
    source, unused_target, metadata, users, records = fixture_databases(tmp_path)
    control = sa.create_engine(url)
    schema = 'copy_test_' + uuid.uuid4().hex
    target = None
    try:
        with control.begin() as conn:
            conn.execute(sa.text('CREATE SCHEMA ' + schema))
        # Explicit qualification avoids has_table() finding the application's
        # public.users and accidentally skipping this fixture's isolated table.
        target = sa.create_engine(url, execution_options={'schema_translate_map': {None: schema}})
        metadata.create_all(target)
        with source.connect() as original, target.begin() as destination:
            result = copy.transfer(original, destination, metadata)
        assert result['users']['rows'] == 2 and result['records']['rows'] == 1
        with target.connect() as conn:
            assert conn.scalar(sa.select(records.c.owner)) == 'a-child'
            assert conn.scalar(sa.select(users.c.settings).where(users.c.id == 'z-root')) == {'words': ['care', 'ಮಗು']}
    finally:
        if target: target.dispose()
        with control.begin() as conn:
            conn.execute(sa.text('DROP SCHEMA ' + schema + ' CASCADE'))
        control.dispose(); source.dispose(); unused_target.dispose()
