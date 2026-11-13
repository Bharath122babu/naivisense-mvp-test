"""Upgrade old local SQLite schemas with the same reviewed migrations.

Fresh test databases use metadata. Production always runs Alembic explicitly.
"""
from pathlib import Path
from sqlalchemy import inspect

def upgrade_local(engine):
    inspector=inspect(engine)
    center_columns={c['name'] for c in inspector.get_columns('center_profiles')}
    session_columns={c['name'] for c in inspector.get_columns('sessions')} if inspector.has_table('sessions') else set()
    # Existing development DBs were created from metadata without a revision.
    # Stamp the known pre-spec schema, then run the normal migration.
    from alembic.config import Config
    from alembic import command
    config=Config(str(Path(__file__).resolve().parents[1]/'alembic.ini'))
    config.set_main_option('script_location',str(Path(__file__).resolve().parents[1]/'alembic'))
    config.attributes['keep_log_keeper']=True
    with engine.begin() as connection:
        config.attributes['connection']=connection
        if not inspector.has_table('alembic_version'):
            retired = all(inspector.has_table(table) and 'retired_at' in {c['name'] for c in inspector.get_columns(table)}
                          for table in ('home_plans', 'diet_plans'))
            foundation = retired and all(inspector.has_table(table) for table in ('consent_events','media_assets','ai_generation_runs')) and 'intake_schema_versions' in {c['name'] for c in inspector.get_columns('children')}
            active_threads = foundation and any(index['name']=='uq_chat_thread_one_active'
                for index in inspector.get_indexes('chat_threads'))
            provenance = active_threads and inspector.has_table('form_drafts') and 'metadata_encrypted' in {c['name'] for c in inspector.get_columns('chat_messages')}
            calendar = provenance and inspector.has_table('calendar_connections') and inspector.has_table('calendar_bindings')
            consent = calendar and inspector.has_table('child_consents')
            reminders = consent and inspector.has_table('smart_reminders')
            revision = ('0018_smart_reminders_and_escalations' if reminders else
                        '0017_digital_consent_system' if consent else
                        '0016_calendar_status_width' if calendar else
                        '0014_chat_provenance' if provenance else
                        '0013_active_chat_threads' if active_threads else
                        '0012_data_foundation' if foundation else
                        '0011_plan_retirement' if retired and inspector.has_table('clinical_revisions') else
                        '0010_clinical_revisions' if inspector.has_table('clinical_revisions') else
                        '0009_resource_revisions' if inspector.has_table('resource_revisions') else
                        '0008_centre_membership' if inspector.has_table('centre_join_requests') else
                        '0007_session_workflows' if 'notes_published' in session_columns else
                        '0006_centre_approval' if 'status' in center_columns else
                        '0005_spec_fixes' if 'timezone' in center_columns else '0004_reliability')
            command.stamp(config, revision)
        command.upgrade(config,'head')
