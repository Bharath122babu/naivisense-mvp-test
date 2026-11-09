"""Exercise the incremental data migration against a portable legacy schema."""
from datetime import datetime,timezone
from pathlib import Path
import sqlalchemy as sa
import os,uuid,pytest
from alembic.config import Config
from alembic import command
from app.db import Base
from app.schema_version import CURRENT_REVISION


def test_calendar_delivery_states_fit_the_migrated_column(client):
    from app.db import engine
    column=next(c for c in sa.inspect(engine).get_columns('sessions') if c['name']=='calendar_sync_status')
    # SQLite does not enforce VARCHAR lengths; inspect it too so local checks
    # catch this PostgreSQL write failure before cancellation reaches CI.
    required={'cancellation_pending','connection_changed','cleanup_required','action_required'}
    assert column['type'].length>=max(map(len,required))


def test_status_width_migration_preserves_sqlite_session_references(tmp_path):
    import importlib.util
    from alembic.migration import MigrationContext
    from alembic.operations import Operations
    path=Path(__file__).resolve().parents[1]/'alembic/versions/0016_calendar_status_width.py'
    spec=importlib.util.spec_from_file_location('calendar_status_width',path)
    migration=importlib.util.module_from_spec(spec);spec.loader.exec_module(migration)
    local=sa.create_engine('sqlite:///'+str(tmp_path/'status-width.db'))
    try:
        with local.begin() as db:
            db.exec_driver_sql('PRAGMA foreign_keys=ON')
            db.exec_driver_sql('CREATE TABLE sessions (id TEXT PRIMARY KEY, calendar_sync_status VARCHAR(16) NOT NULL)')
            db.exec_driver_sql('CREATE TABLE attendance (session_id TEXT REFERENCES sessions(id))')
            db.exec_driver_sql("INSERT INTO sessions VALUES ('existing', 'synced')")
            db.exec_driver_sql("INSERT INTO attendance VALUES ('existing')")
            with Operations.context(MigrationContext.configure(db)):
                migration.upgrade()
                assert db.exec_driver_sql('SELECT * FROM attendance').all()==[('existing',)]
                assert db.exec_driver_sql('SELECT * FROM sessions').all()==[('existing','synced')]
                db.exec_driver_sql("UPDATE sessions SET calendar_sync_status='cancellation_pending'")
                with pytest.raises(RuntimeError,match='must not be truncated'):
                    migration.downgrade()
                assert db.exec_driver_sql('SELECT calendar_sync_status FROM sessions').scalar_one()=='cancellation_pending'
    finally:
        local.dispose()

def legacy_schema(engine,create=True):
    metadata=sa.MetaData()
    added={'center_profiles':{'address','city','contact_phone','contact_email','timezone','geofence_m','centre_code','status','status_reason','reviewed_by','reviewed_at','registration_number','registration_doc_url'},'sessions':{'notes_published','outcome_reason','follow_up_owner','follow_up_due','follow_up_status','follow_up_resolution'},'users':{'must_change_password'},'home_task_logs':{'log_date'},'meal_logs':{'log_date'},'goals':{'version'},'reviews':{'version'},'home_plans':{'retired_at'},'diet_plans':{'retired_at'}}
    added['children']={'birth_date','intake_schema_versions'}
    added['chat_messages']={'metadata_encrypted'}
    for table in Base.metadata.sorted_tables:
        if table.name in {'consent_events','media_assets','ai_generation_runs','form_drafts','calendar_connections','calendar_bindings'}:continue
        if table.name in {'invitations','centre_code_sequences','session_feedback','session_change_requests','session_note_drafts','ai_leases','centre_join_requests','resource_revisions','clinical_revisions'}:continue
        columns=[column._copy() for column in table.columns if column.name not in added.get(table.name,set())]
        sa.Table(table.name,metadata,*columns)
    if create:metadata.create_all(engine)
    return metadata

def migration_config(connection,schema=None):
    root=Path(__file__).resolve().parents[1];config=Config(str(root/'alembic.ini'))
    config.set_main_option('script_location',str(root/'alembic'));config.attributes['connection']=connection
    config.attributes['keep_log_keeper']=True;config.attributes['version_table_schema']=schema
    return config


@pytest.mark.parametrize('scheme',['postgres://','postgresql://','postgresql+psycopg://'])
def test_alembic_uses_installed_psycopg_driver_for_managed_urls(tmp_path,monkeypatch,scheme):
    monkeypatch.setenv('DATABASE_URL',scheme+'app:private-placeholder@db.example.test/care')
    local=sa.create_engine('sqlite:///'+str(tmp_path/'url-routing.db'))
    try:
        with local.connect() as connection:
            config=migration_config(connection)
            command.current(config)
            assert config.get_main_option('sqlalchemy.url')=='postgresql+psycopg://app:private-placeholder@db.example.test/care'
    finally:
        local.dispose()

@pytest.fixture(params=['sqlite','postgres'])
def legacy_engine(request,tmp_path):
    if request.param=='sqlite':
        engine=sa.create_engine('sqlite:///'+str(tmp_path/'legacy.db'))
        try:yield engine,None
        finally:engine.dispose()
        return
    url=os.environ.get('NAIVISENSE_TEST_POSTGRES_URL')
    if not url:pytest.skip('Requires disposable PostgreSQL for seeded migration checks')
    parsed=sa.engine.make_url(url)
    assert parsed.get_backend_name()=='postgresql' and parsed.database.endswith('_test')
    schema='migration_test_'+uuid.uuid4().hex
    control=sa.create_engine(url)
    with control.begin() as connection:connection.execute(sa.text('CREATE SCHEMA '+schema))
    engine=sa.create_engine(url,connect_args={'options':'-csearch_path='+schema+',public'})
    try:
        with engine.begin() as connection:command.upgrade(migration_config(connection,schema),'0004_reliability')
        yield engine,schema
    finally:
        engine.dispose()
        # Only the uniquely generated test schema is removed, never public.
        with control.begin() as connection:connection.execute(sa.text('DROP SCHEMA '+schema+' CASCADE'))
        control.dispose()

def test_incremental_migration_preserves_centres_and_repairs_legacy_data(legacy_engine):
    engine,schema=legacy_engine;old=legacy_schema(engine,create=schema is None)
    head,parent,child,plan,draft,assessment=['1'*24,'2'*24,'3'*24,'4'*24,'7'*24,'8'*24]
    now=datetime.now(timezone.utc)
    with engine.begin() as db:
        db.execute(old.tables['users'].insert(),[{'id':head,'role':'center_head','phone':'9876543210','password_hash':'synthetic','name':'Head','center_id':head},{'id':parent,'role':'parent','phone':'+919876543211','password_hash':'synthetic','name':'Parent','center_id':head}])
        db.execute(old.tables['center_profiles'].insert().values(user_id=head,center_name='Existing Clinic',latitude=28.6139,longitude=77.2090))
        db.execute(old.tables['children'].insert().values(id=child,center_id=head,parent_id=parent,name='Synthetic Child',dob=datetime(2020,1,1),gender='boy'))
        db.execute(old.tables['home_plans'].insert().values(id=plan,center_id=head,child_id=child,therapist_id=head,title='Routine',start_date=now,end_date=now))
        for ident in ['5'*24,'6'*24]:
            db.execute(old.tables['home_task_logs'].insert().values(id=ident,center_id=head,home_plan_id=plan,child_id=child,task_id='t1',logged_by=parent,logged_at=now))
            db.execute(old.tables['verifications'].insert().values(center_id=head,child_id=child,log_id=ident,log_type='home'))
        db.execute(old.tables['ai_drafts'].insert().values(id=draft,center_id=head,child_id=child,generated_by=head,type='diet_plan',status='approved'))
        db.execute(old.tables['assessments'].insert().values(id=assessment,center_id=head,child_id=child,assessed_by=head,previous={'previous':{'previous':{}},'domain_data':{'attention':{}},'overall_score_pct':80}))
        db.execute(old.tables['therapist_profiles'].insert().values(user_id=head,center_id=head,available_slots=[{'day':0,'from_time':'09:00','to_time':'10:00'}]))
        notes={'notes':'Private preserved text','communication_score':6,'attention_score':None,'homework':'Published exercise'}
        db.execute(old.tables['sessions'].insert().values(id='9'*24,center_id=head,child_id=child,therapist_id=head,scheduled_at=now,end_at=now,type='speech',status='completed',notes=notes))
        config=migration_config(db,schema)
        command.stamp(config,'0004_reliability');command.upgrade(config,'head')
        assert db.execute(sa.text('SELECT version_num FROM alembic_version')).scalar_one()==CURRENT_REVISION
        profile=db.execute(sa.text('SELECT latitude,longitude,timezone,geofence_m FROM center_profiles')).one()
        assert tuple(profile)==(28.6139,77.2090,'Asia/Kolkata',500)
        assert db.execute(sa.text('SELECT phone FROM users WHERE id=:id'),{'id':head}).scalar_one()=='+919876543210'
        assert db.execute(sa.text('SELECT count(*) FROM home_task_logs')).scalar_one()==1
        assert db.execute(sa.text('SELECT count(*) FROM verifications')).scalar_one()==1
        assert db.execute(sa.text('SELECT count(*) FROM session_timings')).scalar_one()==1
        assert db.execute(sa.text('SELECT status FROM ai_drafts WHERE id=:id'),{'id':draft}).scalar_one()=='pending'
        import json
        previous=db.execute(sa.text('SELECT previous FROM assessments WHERE id=:id'),{'id':assessment}).scalar_one()
        if isinstance(previous,str):previous=json.loads(previous)
        assert previous=={'overall_score_pct':80}
        constraints=sa.inspect(db).get_unique_constraints('home_task_logs')
        assert any(c['name']=='uq_home_task_day' for c in constraints)
        assert db.execute(sa.text('SELECT status FROM center_profiles')).scalar_one()=='active'
        assert db.execute(sa.text('SELECT centre_code FROM center_profiles')).scalar_one()=='NVS-GEN-0001'
        assert db.execute(sa.text('SELECT value FROM centre_code_sequences WHERE city_code=\'GEN\'')).scalar_one()==1
        assert sa.inspect(db).has_table('invitations')
        preserved=db.execute(sa.text("SELECT notes,notes_published,follow_up_status FROM sessions WHERE id=:id"),{'id':'9'*24}).one()
        payload=json.loads(preserved[0]) if isinstance(preserved[0],str) else preserved[0]
        assert payload==notes and bool(preserved[1]) and preserved[2]=='none'
        assert sa.inspect(db).has_table('session_feedback')

def test_phone_collision_stops_migration_without_changing_data(legacy_engine):
    engine,schema=legacy_engine;old=legacy_schema(engine,create=schema is None)
    with engine.begin() as db:
        db.execute(old.tables['users'].insert(),[{'id':'a'*24,'role':'center_head','phone':'9876543210','password_hash':'synthetic','name':'First'},
            {'id':'b'*24,'role':'center_head','phone':'+919876543210','password_hash':'synthetic','name':'Second'}])
        command.stamp(migration_config(db,schema),'0004_reliability')
    with pytest.raises(RuntimeError,match='Phone collision'):
        with engine.begin() as db:command.upgrade(migration_config(db,schema),'head')
    with engine.connect() as db:
        assert set(db.execute(sa.text('SELECT phone FROM users')).scalars())=={'9876543210','+919876543210'}
        assert db.execute(sa.text('SELECT version_num FROM alembic_version')).scalar_one()=='0004_reliability'
        assert 'timezone' not in {c['name'] for c in sa.inspect(db).get_columns('center_profiles')}

def test_old_local_database_upgrades_before_metadata_creates_new_tables(tmp_path):
    from app.schema_compat import upgrade_local
    engine=sa.create_engine('sqlite:///'+str(tmp_path/'old-local.db'))
    try:
        legacy_schema(engine)
        upgrade_local(engine)
        Base.metadata.create_all(engine)
        assert sa.inspect(engine).has_table('invitations')
        with engine.connect() as db:assert db.execute(sa.text('SELECT version_num FROM alembic_version')).scalar_one()==CURRENT_REVISION
    finally:engine.dispose()


def test_active_chat_migration_preserves_duplicate_threads_and_messages(tmp_path):
    from app import models
    engine=sa.create_engine('sqlite:///'+str(tmp_path/'chat-duplicates.db'))
    now=datetime.now(timezone.utc)
    threads=models.ChatThread.__table__
    messages=models.ChatMessage.__table__
    try:
        Base.metadata.create_all(engine)
        with engine.begin() as db:
            db.execute(sa.text('DROP INDEX uq_chat_thread_one_active'))
            db.execute(sa.text('ALTER TABLE chat_messages DROP COLUMN metadata_encrypted'))
            for table in ('calendar_bindings','calendar_connections','form_drafts'):db.execute(sa.text('DROP TABLE '+table))
            command.stamp(migration_config(db),'0012_data_foundation')
            scope={'center_id':'centre','parent_id':'parent','child_id':'child','is_active':True}
            db.execute(threads.insert(),[dict(scope,id='older',updated_at=now.replace(year=2020)),
                                         dict(scope,id='newer',updated_at=now)])
            db.execute(messages.insert().values(thread_id='older',role='user',content='Preserved'))
            command.upgrade(migration_config(db),'head')
            assert dict(db.execute(sa.select(threads.c.id,threads.c.is_active)).all())=={'older':False,'newer':True}
            assert db.scalar(sa.select(messages.c.content))=='Preserved'
            with pytest.raises(sa.exc.IntegrityError),db.begin_nested():
                db.execute(threads.insert().values(**scope,id='duplicate'))
    finally:engine.dispose()

def test_membership_upgrade_preserves_existing_accounts_and_children(tmp_path):
    from app.schema_compat import upgrade_local
    engine=sa.create_engine('sqlite:///'+str(tmp_path/'membership-upgrade.db'))
    metadata=sa.MetaData()
    for table in Base.metadata.sorted_tables:
        if table.name in {'consent_events','media_assets','ai_generation_runs','form_drafts','calendar_connections','calendar_bindings'}:continue
        if table.name not in {'centre_join_requests','resource_revisions','clinical_revisions'}:
            sa.Table(table.name,metadata,*[col._copy() for col in table.columns
                if not (table.name in {'goals','reviews'} and col.name=='version')
                and not (table.name in {'home_plans','diet_plans'} and col.name=='retired_at')
                and not (table.name=='children' and col.name in {'birth_date','intake_schema_versions'})
                and not (table.name=='chat_messages' and col.name=='metadata_encrypted')])
    metadata.create_all(engine)
    now=datetime.now(timezone.utc)
    with engine.begin() as db:
        db.execute(metadata.tables['users'].insert(),[
            {'id':'a'*24,'name':'Existing centre','role':'center_head','phone':'+919876543210','password_hash':'preserve-exactly','center_id':None},
            {'id':'b'*24,'name':'Existing parent','role':'parent','phone':'+919876543211','password_hash':'preserve-parent','center_id':'a'*24}])
        db.execute(metadata.tables['center_profiles'].insert().values(user_id='a'*24,center_name='Existing clinic',status='active',centre_code='NVS-GEN-0001'))
        db.execute(metadata.tables['children'].insert().values(id='c'*24,name='Existing child',dob=now,gender='girl',parent_id='b'*24,center_id='a'*24))
    # An older metadata-created SQLite DB has no Alembic version table.
    upgrade_local(engine)
    with engine.connect() as db:
        assert db.execute(sa.text('SELECT version_num FROM alembic_version')).scalar_one()==CURRENT_REVISION
        assert db.execute(sa.text('SELECT password_hash FROM users WHERE id=:id'),{'id':'b'*24}).scalar_one()=='preserve-parent'
        assert db.execute(sa.text('SELECT parent_id FROM children')).scalar_one()=='b'*24
        assert db.execute(sa.text('SELECT count(*) FROM centre_join_requests')).scalar_one()==0
    engine.dispose()
