"""Image rollback must never migrate data or abandon a failed replacement."""
import importlib.util
import json
from pathlib import Path
import pytest

ROOT=Path(__file__).resolve().parents[2]


def helper(monkeypatch):
    monkeypatch.syspath_prepend(str(ROOT/'tools'))
    spec=importlib.util.spec_from_file_location('rollback_tool',ROOT/'tools/rollback_production.py')
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    return module


@pytest.mark.parametrize('failure',['none','schema','readiness'])
def test_rollback_preserves_schema_and_recovers_failed_image(monkeypatch,tmp_path,failure):
    rollback=helper(monkeypatch);calls=[];images=[]
    old='sha256:'+'a'*64;new='sha256:'+'b'*64
    def execute(command):
        calls.append(command)
        if 'ps' in command:return 'c'*64
        if command[:2]==['docker','inspect']:return old
        if command[:3]==['docker','image','inspect']:return '{}'
        if 'run' in command:return 'different_schema' if failure=='schema' else '0008_centre_membership'
        if 'media_storage_backend' in command[-1]:return 'local'
        if 'up' in command:
            override=Path(command[command.index('-f',command.index('-f')+1)+1])
            images.append(json.loads(override.read_text())['services']['api']['image'])
            return ''
        if 'alembic_version' in command[-1]:return '0008_centre_membership'
        if failure=='readiness' and len(images)==1:raise RuntimeError('synthetic unavailable image')
        return json.dumps({'status':'ready','revision':'0008_centre_membership'})
    if failure=='none':
        result=rollback.rollback(tmp_path/'private.env','production',new,'0008_centre_membership',execute)
        assert result['database_changed'] is False and images==[new]
    elif failure=='schema':
        with pytest.raises(ValueError,match='different database schema'):
            rollback.rollback(tmp_path/'private.env','production',new,'0008_centre_membership',execute)
        assert not images
    else:
        with pytest.raises(RuntimeError,match='original serving image was restored'):
            rollback.rollback(tmp_path/'private.env','production',new,'0008_centre_membership',execute)
        assert images==[new,old]
    assert not any(token in {'down','migrate','--volumes'} for command in calls for token in command)


def test_mutable_rollback_tag_rejected_before_docker(monkeypatch,tmp_path):
    rollback=helper(monkeypatch)
    def forbidden(*_):raise AssertionError('Docker must not run')
    with pytest.raises(ValueError,match='immutable'):
        rollback.rollback(tmp_path/'private.env','production','naivisense:latest','0008_centre_membership',forbidden)


def test_blob_rollback_refuses_an_image_without_private_media_support(monkeypatch,tmp_path):
    rollback=helper(monkeypatch);calls=[]
    old='sha256:'+'a'*64;new='sha256:'+'b'*64
    def execute(command):
        calls.append(command)
        if 'ps' in command:return 'c'*64
        if command[:2]==['docker','inspect']:return old
        if command[:3]==['docker','image','inspect']:return '{}'
        if 'media_storage_backend' in command[-1]:return 'vercel_blob'
        if 'SUPPORTED_MEDIA_BACKENDS' in command[-1]:return 'unsupported'
        if 'CURRENT_REVISION' in command[-1]:return '0008_centre_membership'
        raise AssertionError('An incompatible image must never be activated')
    with pytest.raises(ValueError,match='cannot read the active private media'):
        rollback.rollback(tmp_path/'private.env','production',new,'0008_centre_membership',execute)
    assert not any('up' in command for command in calls)
