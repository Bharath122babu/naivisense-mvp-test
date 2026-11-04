import importlib.util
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
