import importlib.util
import json
from pathlib import Path
import pytest

spec=importlib.util.spec_from_file_location('local_launcher',Path(__file__).parents[2]/'tools/run_local.py')
launcher=importlib.util.module_from_spec(spec)
spec.loader.exec_module(launcher)

def test_default_generation_model_is_pinned_flash_lite(monkeypatch):
    from app.config import Settings
    monkeypatch.delenv('GEMINI_MODEL',raising=False)
    assert Settings().gemini_model=='gemini-3.5-flash-lite'

def test_local_gemini_file_is_explicit_and_does_not_expand_secrets(tmp_path):
    path=tmp_path/'ai.env'
    path.write_text('GEMINI_API_KEY=test-only-key\nGEMINI_MODEL=gemini-3.5-flash-lite\nAI_GENERATION_PROVIDER=gemini\n',encoding='utf-8')
    env={'DATABASE_URL':'unchanged'}
    launcher.load_local_ai_env(env,path)
    assert env['GEMINI_API_KEY']=='test-only-key' and env['DATABASE_URL']=='unchanged'

@pytest.mark.parametrize('value',['DATABASE_URL=anything','GEMINI_MODEL=https://example.com','AI_GENERATION_PROVIDER=other','not-an-entry'])
def test_local_ai_file_cannot_override_backend_security_settings(tmp_path,value):
    path=tmp_path/'ai.env';path.write_text(value,encoding='utf-8')
    env={'DATABASE_URL':'unchanged'}
    with pytest.raises(ValueError):launcher.load_local_ai_env(env,path)
    assert env=={'DATABASE_URL':'unchanged'}


def test_saved_postgres_profile_preserves_non_database_settings(tmp_path):
    path=tmp_path/'database.env'
    path.write_text("DATABASE_URL='postgresql://app:test-only@db.example.test/current?sslmode=verify-full'\n")
    env={'DATABASE_URL':'sqlite:///old.db','FIELD_ENCRYPTION_KEY':'preserved-private-key'}
    launcher.load_local_database_env(env,path)
    assert env['DATABASE_URL'].startswith('postgresql://')
    assert env['REQUIRE_POSTGRES']=='true' and env['AUTO_CREATE_SCHEMA']=='false'
    assert env['FIELD_ENCRYPTION_KEY']=='preserved-private-key'


def test_required_postgres_profile_loss_does_not_fall_back_to_sqlite(tmp_path):
    path=tmp_path/'database.env'
    path.with_suffix('.required').write_text('postgresql\n')
    env={'DATABASE_URL':'sqlite:///old.db'}
    with pytest.raises(ValueError,match='Restore the required PostgreSQL profile'):
        launcher.load_local_database_env(env,path)
    assert env=={'DATABASE_URL':'sqlite:///old.db'}


@pytest.mark.parametrize('contents',[
    'DATABASE_URL=sqlite:///old.db',
    'DATABASE_URL=postgresql://app@db/current\nAUTO_CREATE_SCHEMA=true',
    'DATABASE_URL=postgresql://app@db/current\nREQUIRE_POSTGRES=false',
    'DATABASE_URL=postgresql://app@db/current\nFIELD_ENCRYPTION_KEY=changed',
    'DATABASE_URL=postgresql://app@db/current\nDATABASE_URL=postgresql://other@db/other',
])
def test_invalid_database_profile_does_not_change_running_configuration(tmp_path,contents):
    path=tmp_path/'database.env';path.write_text(contents)
    env={'DATABASE_URL':'original'}
    with pytest.raises(ValueError):
        launcher.load_local_database_env(env,path)
    assert env=={'DATABASE_URL':'original'}


@pytest.mark.parametrize('existing',['database.env','database.required','naivisense.db'])
def test_existing_database_never_regenerates_a_lost_encryption_key(tmp_path,monkeypatch,existing):
    monkeypatch.setattr(launcher,'LOCAL',tmp_path)
    (tmp_path/existing).write_text('existing private state')
    with pytest.raises(ValueError,match='original signing and encryption keys'):
        launcher.ensure_dev_secrets()
    assert not (tmp_path/'dev_secrets.json').exists()


@pytest.mark.parametrize('contents',['broken-json','{}','{"field":42}'])
def test_corrupt_local_keys_are_preserved_for_recovery(tmp_path,monkeypatch,contents):
    monkeypatch.setattr(launcher,'LOCAL',tmp_path)
    path=tmp_path/'dev_secrets.json';path.write_text(contents)
    with pytest.raises(ValueError,match='Restore the original'):
        launcher.ensure_dev_secrets()
    assert path.read_text()==contents


def test_fresh_local_keys_are_reused_unchanged(tmp_path,monkeypatch):
    monkeypatch.setattr(launcher,'LOCAL',tmp_path)
    created=launcher.ensure_dev_secrets()
    assert all(len(value)>=32 for value in created.values())
    assert launcher.ensure_dev_secrets()==created
    assert json.loads((tmp_path/'dev_secrets.json').read_text())==created
