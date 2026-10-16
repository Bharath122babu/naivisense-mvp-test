"""Managed recovery rejects unsafe media and accidental local/live restore targets."""
import importlib.util
import io
from pathlib import Path
import tarfile
import hashlib
import pytest

ROOT=Path(__file__).resolve().parents[2]


@pytest.fixture
def recovery(monkeypatch):
    monkeypatch.syspath_prepend(str(ROOT/'tools'))
    spec=importlib.util.spec_from_file_location('managed_recovery',ROOT/'tools/managed_backup.py')
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module);return module


def archive(name,content=b'recovered media',link=False):
    target=io.BytesIO()
    with tarfile.open(fileobj=target,mode='w') as tar:
        entry=tarfile.TarInfo(name)
        if link:entry.type=tarfile.SYMTYPE;entry.linkname='/etc/passwd';tar.addfile(entry)
        else:entry.size=len(content);tar.addfile(entry,io.BytesIO(content))
    target.seek(0);return target


def test_recovered_media_content_must_match_encrypted_inventory(recovery):
    name='videos/'+'a'*32+'.mp4';content=b'recovered media'
    expected={name:{'bytes':len(content),'sha256':hashlib.sha256(content).hexdigest()}}
    recovery.verify_media(archive(name),expected)
    with pytest.raises(ValueError,match='differs'):
        recovery.verify_media(archive(name,b'changed media'),expected)


@pytest.mark.parametrize('name,link',[('../outside',False),('videos/'+'a'*32+'.mp4',True)])
def test_recovery_never_extracts_traversal_or_symlinks(recovery,name,link):
    with pytest.raises(ValueError,match='Unsafe'):
        recovery.verify_media(archive(name,link=link),{})


def test_managed_source_cannot_silently_point_to_local_test_database(recovery,monkeypatch,tmp_path):
    monkeypatch.setenv('FIELD_ENCRYPTION_KEY','f'*64)
    monkeypatch.setenv('MANAGED_BACKUP_DATABASE_URL','postgresql://nobody:private@127.0.0.1/live')
    def forbidden(*_,**__):raise AssertionError('No database or Docker operation may run')
    monkeypatch.setattr(recovery.psycopg,'connect',forbidden);monkeypatch.setattr(recovery,'docker',forbidden)
    with pytest.raises(ValueError,match='external PostgreSQL'):
        recovery.create(tmp_path/'bundle',bytes.fromhex('a'*64))
