"""Managed recovery rejects unsafe media and accidental local/live restore targets."""
import importlib.util
import io
from pathlib import Path
import tarfile
import hashlib
import json
import sys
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


def test_failed_database_command_never_prints_upstream_secrets(recovery,tmp_path,capsys):
    key=bytes.fromhex('a'*64);marker='private provider diagnostic'
    with pytest.raises(RuntimeError,match='encrypted operator diagnostic'):
        recovery.stream_command([sys.executable,'-c',"import sys;sys.stderr.write('private provider diagnostic');sys.exit(1)"],tmp_path/'partial.enc',key,b'test')
    encrypted=(tmp_path/'backup-diagnostic.enc').read_bytes()
    assert marker.encode() not in encrypted and marker not in capsys.readouterr().err
    result=io.BytesIO();recovery.decrypt_stream(io.BytesIO(encrypted),result,key,recovery.DIAGNOSTIC_AAD)
    assert json.loads(result.getvalue())['stderr']==marker


def test_restore_keeps_all_data_and_constraints_when_schema_already_exists(recovery):
    toc='1; 2615 2200 SCHEMA - public owner\n2; 1259 1001 TABLE public users owner\n3; 0 1001 TABLE DATA public users owner\n4; 2606 1002 CONSTRAINT public users users_pkey owner\n'
    selected=recovery.restore_list(toc)
    assert 'SCHEMA - public' not in selected
    assert selected==toc.split('\n',1)[1]
    with pytest.raises(ValueError,match='Unexpected'):
        recovery.restore_list(toc+toc.split('\n',1)[0]+'\n')


@pytest.mark.parametrize('category,extension', [('videos','avi'),('photos','webp'),('documents','webp'),('evidence','webp')])
def test_recovery_covers_every_newly_accepted_format(recovery,category,extension):
    name=category+'/'+'a'*32+'.'+extension;content=b'recovered format'
    expected={name:{'bytes':len(content),'sha256':hashlib.sha256(content).hexdigest()}}
    recovery.verify_media(archive(name,content),expected)
    assert recovery.media_references({'nested':[{'url':'/api/v1/media/'+name+'?expires=1'}]})=={name}


def test_unknown_media_format_fails_inventory_instead_of_silent_omission(recovery):
    with pytest.raises(ValueError,match='Unrecognized'):
        recovery.media_references({'url':'/api/v1/media/videos/'+'a'*32+'.unsupported'})


def test_backup_capacity_is_explicit_and_configurable(recovery,monkeypatch):
    monkeypatch.setenv('MANAGED_BACKUP_MAX_BYTES',str(512*1024*1024))
    assert recovery.capacity_limit()==512*1024*1024
    monkeypatch.setenv('MANAGED_BACKUP_MAX_BYTES','0')
    with pytest.raises(ValueError,match='positive'):recovery.capacity_limit()
