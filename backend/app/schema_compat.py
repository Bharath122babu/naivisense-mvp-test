"""Upgrade old local SQLite schemas with the same reviewed migrations.

Fresh test databases use metadata. Production always runs Alembic explicitly.
"""
from pathlib import Path
from sqlalchemy import inspect

def upgrade_local(engine):
    inspector=inspect(engine)
    center_columns={c['name'] for c in inspector.get_columns('center_profiles')}
    session_columns={c['name'] for c in inspector.get_columns('sessions')} if inspector.has_table('sessions') else set()
    if 'status' in center_columns and 'notes_published' in session_columns and inspector.has_table('centre_join_requests') and inspector.has_table('clinical_revisions'):return
    # Existing development DBs were created from metadata without a revision.
    # Stamp the known pre-spec schema, then run the normal migration.
    from alembic.config import Config
    from alembic import command
    config=Config(str(Path(__file__).resolve().parents[1]/'alembic.ini'))
    config.set_main_option('script_location',str(Path(__file__).resolve().parents[1]/'alembic'))
    config.attributes['keep_log_keeper']=True
    with engine.begin() as connection:
        config.attributes['connection']=connection
        if not inspector.has_table('alembic_version'):command.stamp(config,'0009_resource_revisions' if inspector.has_table('resource_revisions') else '0008_centre_membership' if inspector.has_table('centre_join_requests') else ('0007_session_workflows' if 'notes_published' in session_columns else ('0006_centre_approval' if 'status' in center_columns else ('0005_spec_fixes' if 'timezone' in center_columns else '0004_reliability'))))
        command.upgrade(config,'head')
