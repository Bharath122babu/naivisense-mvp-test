"""Encrypted backup, unsafe-restore and actionable monitor regressions."""
import importlib.util
import io
import json
import tarfile
from pathlib import Path
from datetime import datetime,timedelta,timezone
import pytest
from cryptography.exceptions import InvalidTag
from scripts.backup_media import export_media,restore_media

ROOT=Path(__file__).resolve().parents[2]


def load(name):
    spec=importlib.util.spec_from_file_location(name,ROOT/'tools'/f'{name}.py')
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    return module


backup=load('backup_restore');monitor=load('check_operations')


def test_operations_diagnostics_redact_generated_secrets(monkeypatch):
    monkeypatch.syspath_prepend(str(ROOT/'tools'))
    operations=load('verify_operations')
    password='private-ci-password-0123456789'
    output=operations.redact('postgresql://user:'+password+'@db/test failed', [password])
    assert password not in output
    assert '[REDACTED-CI-SECRET]' in output


def test_operations_rehearsal_refuses_non_ci_before_docker(monkeypatch):
    monkeypatch.syspath_prepend(str(ROOT/'tools'))
    operations=load('verify_operations')
    monkeypatch.delenv('CI',raising=False)
    def forbidden(*args,**kwargs):raise AssertionError('Docker must not run')
    monkeypatch.setattr(operations.subprocess,'run',forbidden)
    with pytest.raises(RuntimeError,match='only enabled in CI'):
        operations.main()


def bundle(root,key,metadata=None):
    ident='a'*32
    for name in backup.FILES:
        payload=json.dumps(metadata or {'field_encryption_key':'synthetic-field-key'}).encode() if 'credentials' in name else b'synthetic protected records'*100000
        with (root/name).open('wb') as output:
            backup.encrypt_stream(io.BytesIO(payload),output,key,(ident+name).encode())
    manifest={'version':1,'backup_id':ident,'created_at':datetime.now(timezone.utc).isoformat(),
        'files':{name:backup.digest(root/name) for name in backup.FILES}}
    manifest['authentication']=backup.manifest_mac(manifest,key)
    (root/'manifest.json').write_text(json.dumps(manifest))


def test_encrypted_bundle_round_trip_and_wrong_key(tmp_path):
    key=b'k'*32;bundle(tmp_path,key)
    manifest,metadata=backup.verify_bundle(tmp_path,key)
    assert metadata['field_encryption_key']=='synthetic-field-key'
    assert manifest['version']==1
    assert b'synthetic protected' not in (tmp_path/backup.FILES[0]).read_bytes()
    with pytest.raises(ValueError,match='authentication'):backup.verify_bundle(tmp_path,b'x'*32)


def test_tampered_ciphertext_even_with_changed_checksum_is_rejected(tmp_path):
    key=b'k'*32;bundle(tmp_path,key)
    path=tmp_path/backup.FILES[0];data=bytearray(path.read_bytes());data[100]^=1;path.write_bytes(data)
    manifest=json.loads((tmp_path/'manifest.json').read_text());manifest['files'][backup.FILES[0]]=backup.digest(path)
    manifest['authentication']=backup.manifest_mac(manifest,key)
    (tmp_path/'manifest.json').write_text(json.dumps(manifest))
    with pytest.raises(InvalidTag):backup.verify_bundle(tmp_path,key)


@pytest.mark.parametrize('project',['naivisense-production','restore-test','UPPER-restore-test','bad/restore-test'])
def test_restore_refuses_unsafe_project_before_commands(tmp_path,monkeypatch,project):
    def forbidden(*a):raise AssertionError('No Docker commands on invalid target')
    monkeypatch.setattr(backup,'_run',forbidden)
    with pytest.raises(ValueError,match='isolated project'):
        backup.restore_drill(tmp_path/'env',tmp_path,project,b'k'*32)


def test_large_media_inventory_has_a_configurable_metadata_budget(tmp_path,monkeypatch):
    key=b'k'*32
    metadata={'field_encryption_key':'synthetic-field-key',
        'media_inventory':{f'photos/{index:032x}.webp':{'bytes':100,'sha256':'a'*64} for index in range(1000)}}
    bundle(tmp_path,key,metadata)
    assert (tmp_path/backup.FILES[2]).stat().st_size>16384
    assert backup.verify_bundle(tmp_path,key)[1]==metadata
    monkeypatch.setenv('BACKUP_MAX_METADATA_BYTES','16384')
    with pytest.raises(ValueError,match='configured capacity'):backup.verify_bundle(tmp_path,key)
    monkeypatch.setenv('BACKUP_MAX_METADATA_BYTES','0')
    with pytest.raises(ValueError,match='positive'):backup.verify_bundle(tmp_path,key)


def test_restore_refuses_existing_target_even_with_safe_name(tmp_path,monkeypatch):
    key=b'k'*32;bundle(tmp_path,key)
    env=tmp_path/'env';env.write_text('FIELD_ENCRYPTION_KEY=synthetic-field-key\n')
    commands=[]
    def run(command):commands.append(command);return b'existing-container'
    monkeypatch.setattr(backup,'_run',run)
    with pytest.raises(ValueError,match='already exists'):
        backup.restore_drill(env,tmp_path,'fresh-restore-test',key)
    assert len(commands)==1 and 'up' not in commands[0]


def test_successful_restore_reports_the_current_checked_revision(tmp_path,monkeypatch):
    from app.schema_version import CURRENT_REVISION
    key=b'k'*32;bundle(tmp_path,key)
    env=tmp_path/'env';env.write_text('FIELD_ENCRYPTION_KEY=synthetic-field-key\n')
    monkeypatch.setattr(backup,'_run',lambda command:b'')
    monkeypatch.setattr(backup,'_import',lambda *args:None)
    result=backup.restore_drill(env,tmp_path,'fresh-restore-test',key)
    assert result['status']=='restored'
    assert result['revision']==CURRENT_REVISION


def test_media_restore_round_trip_and_no_overwrite(tmp_path):
    original=tmp_path/'original';original.mkdir();(original/'nested').mkdir()
    (original/'nested'/'synthetic.mp4').write_bytes(b'synthetic-video')
    (original/'.request-spool').mkdir();(original/'.request-spool'/'temporary').write_bytes(b'ignored')
    source=io.BytesIO();export_media(original,source);source.seek(0)
    restored=tmp_path/'restored'
    assert restore_media(restored,source)==1
    assert (restored/'nested'/'synthetic.mp4').read_bytes()==b'synthetic-video'
    assert not (restored/'.request-spool').exists()
    source.seek(0)
    with pytest.raises(ValueError,match='empty target'):restore_media(restored,source)


@pytest.mark.parametrize('name',['../outside','/absolute','nested/../../outside','C:/outside','nested\\outside'])
def test_media_restore_refuses_archive_traversal(tmp_path,name):
    source=io.BytesIO()
    with tarfile.open(fileobj=source,mode='w') as archive:
        info=tarfile.TarInfo(name);info.size=1;archive.addfile(info,io.BytesIO(b'x'))
    source.seek(0)
    with pytest.raises(ValueError,match='Unsafe'):restore_media(tmp_path/'fresh',source)
    assert not (tmp_path/'outside').exists()


def test_monitor_requires_recent_restore_and_retries_failed_alert(tmp_path):
    now=datetime.now(timezone.utc);root=tmp_path/'backups';root.mkdir();entry=root/'one';entry.mkdir()
    (entry/'manifest.json').write_text('{}')
    assert not monitor.backup_ready(root,now=now)
    (entry/'restore-verified.json').write_text(json.dumps({'status':'restored','verified_at':now.isoformat(),'backup_created_at':(now-timedelta(hours=1)).isoformat()}))
    assert monitor.backup_ready(root,now=now)
    assert not monitor.backup_ready(root,now=now+timedelta(hours=30))
    state=tmp_path/'state.json';result={'api':'unavailable','backup':'stale'}
    def failed(*a,**kw):raise OSError('synthetic')
    with pytest.raises(OSError):monitor.record_state(result,state,'https://synthetic.invalid',failed)
    assert not state.exists()
    assert monitor.record_state(result,state)
    assert not monitor.record_state(result,state)


def test_failed_backup_resumes_api_and_never_marks_partial_bundle_complete(tmp_path,monkeypatch):
    env=tmp_path/'env';env.write_text('FIELD_ENCRYPTION_KEY='+('f'*48)+'\n')
    commands=[]
    def run(command):
        commands.append(command)
        return b'running-api' if 'ps' in command else b''
    def failed(*a):raise OSError('synthetic export failure')
    monkeypatch.setattr(backup,'_run',run);monkeypatch.setattr(backup,'_export',failed)
    with pytest.raises(OSError):backup.create_backup(env,tmp_path/'backup',b'k'*32)
    assert commands[-1][-2:]==['start','api']
    assert not (tmp_path/'backup'/'manifest.json').exists()


def nightly_module(monkeypatch):
    monkeypatch.syspath_prepend(str(ROOT/'tools'))
    return load('nightly_backup')


def test_offhost_backup_rejects_local_mount_and_loopback(tmp_path,monkeypatch):
    nightly=nightly_module(monkeypatch)
    monkeypatch.setattr(nightly.os.path,'ismount',lambda path:True)
    info=tmp_path/'mountinfo';target=tmp_path/'backups';target.mkdir()
    line='1 2 0:1 / '+str(target)+' rw - '
    for filesystem,source in [('ext4','/dev/test'),('nfs4','localhost:/backups'),('cifs','//127.0.0.1/backups')]:
        info.write_text(line+filesystem+' '+source+' rw\n')
        with pytest.raises(ValueError,match='Off-host evidence'):nightly.require_network_mount(target,info)
    info.write_text(line+'nfs4 independent-backup-host:/backups rw\n')
    assert nightly.require_network_mount(target,info)==target.resolve()


@pytest.mark.parametrize('reserve',[True,False])
def test_nightly_failed_restore_cleans_only_its_reserved_target(tmp_path,monkeypatch,reserve):
    nightly=nightly_module(monkeypatch);commands=[]
    monkeypatch.setattr(nightly,'create_backup',lambda env,output,key:output.mkdir())
    def failed(*args,on_target_reserved=None):
        if reserve:on_target_reserved()
        raise RuntimeError('synthetic restore failure')
    monkeypatch.setattr(nightly,'restore_drill',failed)
    monkeypatch.setattr(nightly,'_run',lambda command:commands.append(command))
    with pytest.raises(RuntimeError,match='synthetic restore failure'):
        nightly.run_verified_backup(tmp_path/'private.env',tmp_path,b'k'*32)
    assert bool(commands)==reserve
    if commands:assert commands[-1][-2:]==['down','--volumes']
    assert not list(tmp_path.glob('*/restore-verified.json'))


def test_monitor_reports_failed_delivery_jobs_as_unhealthy():
    assert monitor.healthy({'api':'ready','backup':'verified','failed_jobs':0})
    assert not monitor.healthy({'api':'ready','backup':'verified','failed_jobs':1})
