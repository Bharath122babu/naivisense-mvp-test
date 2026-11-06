#!/usr/bin/env python3
"""Encrypted Docker backups and restore drills to a new, isolated test project.

Requires the backend Python dependencies and BACKUP_ENCRYPTION_KEY (64 hex
characters). Production restore is deliberately not supported by this tool.
"""
import argparse
import hashlib
import hmac
import io
import json
import os
import re
import runpy
import subprocess
from datetime import datetime,timezone
from pathlib import Path
from cryptography.hazmat.primitives.ciphers import Cipher,algorithms,modes
from dotenv import dotenv_values

ROOT=Path(__file__).resolve().parents[1]
MAGIC=b'NSBACKUP1'
CHUNK=1024*1024
FILES=('database.dump.enc','uploads.tar.enc','credentials.json.enc')


def backup_key():
    value=os.environ.get('BACKUP_ENCRYPTION_KEY','')
    if not re.fullmatch(r'[0-9a-fA-F]{64}',value):
        raise ValueError('Set a separate 32-byte hex BACKUP_ENCRYPTION_KEY')
    return bytes.fromhex(value)


def encrypt_stream(source,target,key,aad):
    nonce=os.urandom(12)
    encryptor=Cipher(algorithms.AES(key),modes.GCM(nonce)).encryptor()
    encryptor.authenticate_additional_data(aad)
    target.write(MAGIC+nonce)
    while chunk:=source.read(CHUNK):target.write(encryptor.update(chunk))
    target.write(encryptor.finalize()+encryptor.tag)


def decrypt_stream(source,target,key,aad):
    # Authenticate before callers restore any external state (verify_bundle).
    source.seek(0,2);size=source.tell()
    if size<len(MAGIC)+12+16:raise ValueError('Truncated backup')
    source.seek(-16,2);tag=source.read(16);source.seek(0)
    if source.read(len(MAGIC))!=MAGIC:raise ValueError('Unknown backup format')
    nonce=source.read(12)
    decryptor=Cipher(algorithms.AES(key),modes.GCM(nonce,tag)).decryptor()
    decryptor.authenticate_additional_data(aad)
    remaining=size-len(MAGIC)-12-16
    while remaining:
        chunk=source.read(min(CHUNK,remaining))
        if not chunk:raise ValueError('Truncated backup')
        remaining-=len(chunk);target.write(decryptor.update(chunk))
    target.write(decryptor.finalize())


class Discard:
    def write(self,data):return len(data)


def digest(path):
    with Path(path).open('rb') as source:return hashlib.file_digest(source,'sha256').hexdigest()


def manifest_mac(manifest,key):
    content={k:v for k,v in manifest.items() if k!='authentication'}
    return hmac.new(key,json.dumps(content,sort_keys=True,separators=(',',':')).encode(),'sha256').hexdigest()


def _run(command):
    result=subprocess.run(command,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=300)
    if result.returncode:raise RuntimeError('Backup/restore command failed; inspect local Docker service health')
    return result.stdout


def _export(command,path,key,aad):
    with subprocess.Popen(command,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL) as process:
        try:
            with path.open('xb') as target:encrypt_stream(process.stdout,target,key,aad)
            if process.wait(timeout=300):raise RuntimeError('Backup export failed')
        except BaseException:
            process.kill();process.wait();raise


def _import(command,path,key,aad):
    with subprocess.Popen(command,cwd=ROOT,stdin=subprocess.PIPE,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL) as process:
        try:
            with path.open('rb') as source:decrypt_stream(source,process.stdin,key,aad)
            process.stdin.close()
            if process.wait(timeout=300):raise RuntimeError('Restore import failed')
        except BaseException:
            process.kill();process.wait();raise


def compose(env_file,project=None):
    base=['docker','compose','--env-file',str(Path(env_file).resolve()),'-f',str(ROOT/'docker-compose.production.yml')]
    if project:base+=['--project-name',project]
    return base


def create_backup(env_file,output,key,project=None):
    config=dotenv_values(env_file)
    field_key=config.get('FIELD_ENCRYPTION_KEY')
    if not field_key or len(field_key)<32:raise ValueError('A configured field-encryption key is required')
    if hashlib.sha256(field_key.encode()).digest()==hashlib.sha256(key.hex().encode()).digest():
        raise ValueError('Backup and field-encryption keys must be separate')
    output=Path(output).resolve();output.mkdir(mode=0o700,parents=True,exist_ok=False)
    base=compose(env_file,project)
    backup_id=os.urandom(16).hex()
    api_running=bool(_run(base+['ps','--status','running','--quiet','api']).strip())
    stopped=False
    try:
        # The application is the sole writer. Pause all its workers for a
        # consistent database/media pair and resume even when export fails.
        if api_running:
            _run(base+['stop','api']);stopped=True
        _export(base+['exec','-T','db','pg_dump','-U','naivisense_owner','-d','naivisense','-Fc','--no-owner','--no-acl'],
            output/FILES[0],key,(backup_id+FILES[0]).encode())
        _export(base+['run','--rm','--no-deps','-T','api','python','-m','scripts.backup_media','export'],
            output/FILES[1],key,(backup_id+FILES[1]).encode())
        metadata=json.dumps({'field_encryption_key':field_key}).encode()
        with (output/FILES[2]).open('xb') as target:
            encrypt_stream(io.BytesIO(metadata),target,key,(backup_id+FILES[2]).encode())
        manifest={'version':1,'backup_id':backup_id,'created_at':datetime.now(timezone.utc).isoformat(),
            'files':{name:digest(output/name) for name in FILES}}
        manifest['authentication']=manifest_mac(manifest,key)
        # Write the completion marker only after all encrypted exports succeed.
        (output/'manifest.json').write_text(json.dumps(manifest,indent=2))
        verify_bundle(output,key)
    finally:
        if stopped:_run(base+['start','api'])
    return output


def verify_bundle(path,key):
    path=Path(path)
    metadata_limit=int(os.environ.get('BACKUP_MAX_METADATA_BYTES',str(16*1024*1024)))
    if metadata_limit<=0:raise ValueError('Backup metadata capacity must be positive')
    manifest=json.loads((path/'manifest.json').read_text())
    if not hmac.compare_digest(str(manifest.get('authentication','')),manifest_mac(manifest,key)):
        raise ValueError('Backup manifest authentication failed')
    if manifest.get('version')!=1 or set(manifest.get('files',{}))!=set(FILES) or not re.fullmatch(r'[0-9a-f]{32}',manifest.get('backup_id','')):
        raise ValueError('Invalid backup manifest')
    metadata=None
    for name in FILES:
        source_path=path/name
        if source_path.is_symlink() or digest(source_path)!=manifest['files'][name]:raise ValueError('Backup checksum mismatch')
        target=io.BytesIO() if name==FILES[2] else Discard()
        if name==FILES[2] and source_path.stat().st_size>metadata_limit:
            raise ValueError('Backup metadata exceeds its configured capacity')
        with source_path.open('rb') as source:decrypt_stream(source,target,key,(manifest['backup_id']+name).encode())
        if name==FILES[2]:metadata=json.loads(target.getvalue())
    if not isinstance(metadata,dict) or not isinstance(metadata.get('field_encryption_key'),str):raise ValueError('Missing recovery key')
    return manifest,metadata


def restore_drill(env_file,path,project,key,on_target_reserved=None):
    if not re.fullmatch(r'[a-z][a-z0-9-]*-restore-test',project):
        raise ValueError('Restore target must be an isolated project ending in -restore-test')
    manifest,metadata=verify_bundle(path,key)
    config=dotenv_values(env_file)
    if config.get('FIELD_ENCRYPTION_KEY')!=metadata['field_encryption_key']:
        raise ValueError('Restore configuration must use the backed-up field-encryption key')
    base=compose(env_file,project)
    # Refuse any existing containers OR leftover volumes; never overwrite a
    # running or previously used environment, even if its name looks safe.
    if _run(base+['ps','--all','--quiet']).strip() or _run(['docker','volume','ls','-q','--filter','label=com.docker.compose.project='+project]).strip():
        raise ValueError('Restore project already exists; choose a new isolated name')
    if on_target_reserved is not None:on_target_reserved()
    path=Path(path)
    _run(base+['up','-d','--wait','--wait-timeout','120','db'])
    _import(base+['exec','-T','db','pg_restore','-U','naivisense_owner','-d','naivisense','--no-owner','--no-acl','--exit-on-error'],
        path/FILES[0],key,(manifest['backup_id']+FILES[0]).encode())
    _import(base+['run','--rm','--no-deps','-T','api','python','-m','scripts.backup_media','restore'],
        path/FILES[1],key,(manifest['backup_id']+FILES[1]).encode())
    _run(base+['run','--rm','--no-deps','-T','migrate'])
    _run(base+['run','--rm','--no-deps','-T','api','python','scripts/check_postgres.py'])
    # Do not start the API, worker or proxy: restored email jobs must not send
    # patient email, and restore drills must not bind production ports.
    revision=runpy.run_path(str(ROOT/'backend/app/schema_version.py'))['CURRENT_REVISION']
    return {'project':project,'status':'restored','revision':revision}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    commands=parser.add_subparsers(dest='action',required=True)
    create=commands.add_parser('backup');create.add_argument('--env-file',required=True);create.add_argument('--output',required=True)
    create.add_argument('--maintenance',action='store_true',help='Acknowledge that writes pause during the backup')
    verify=commands.add_parser('verify');verify.add_argument('path')
    restore=commands.add_parser('restore-test');restore.add_argument('path');restore.add_argument('--env-file',required=True);restore.add_argument('--project',required=True)
    args=parser.parse_args();key=backup_key()
    if args.action=='backup':
        if not args.maintenance:parser.error('backup requires --maintenance to acknowledge the write pause')
        create_backup(args.env_file,args.output,key);print('Encrypted backup created and authenticated')
    elif args.action=='verify':verify_bundle(args.path,key);print('All backup components authenticated')
    else:print(json.dumps(restore_drill(args.env_file,args.path,args.project,key)))


if __name__=='__main__':
    try:main()
    except Exception:
        # Provider output, file names and secrets must not enter shared logs.
        print('Backup/restore failed. Check configuration, key, target isolation and Docker health.',file=__import__('sys').stderr)
        raise SystemExit(1)
