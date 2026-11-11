"""Encrypted off-host backup and isolated restore for owned PostgreSQL + Blob.

Runs on a trusted CI runner with Docker. It never restores into a supplied URL,
changes the live database or starts restored application/email workers.
"""
from __future__ import annotations

import argparse
from contextlib import contextmanager, nullcontext
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import tarfile
import tempfile
import time
from urllib.parse import urlsplit,unquote

import certifi
import psycopg
from psycopg import sql
from backup_restore import (FILES,backup_key,encrypt_stream,decrypt_stream,
    digest,manifest_mac,verify_bundle)
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'backend'))
from app.media_catalog import MEDIA,references as media_references

IMAGE='pgvector/pgvector:pg18'
LIMIT=128*1024*1024  # Default CI allowance; not a production capacity claim.
PHASE='initialization'
DIAGNOSTIC_AAD=b'naivisense-managed-recovery-diagnostic-v1'


def phase(value):
    global PHASE
    PHASE=value
    print('Managed recovery phase: '+value,flush=True)


def capacity_limit():
    value=int(os.environ.get('MANAGED_BACKUP_MAX_BYTES',str(LIMIT)))
    if value<=0:raise ValueError('Managed backup capacity must be positive')
    return value


def stream_command(command,path,key,aad,*,restore=False):
    """Keep upstream diagnostics encrypted, including failed pg_dump output."""
    with tempfile.TemporaryFile() as errors,subprocess.Popen(command,
            stdin=subprocess.PIPE if restore else subprocess.DEVNULL,
            stdout=subprocess.DEVNULL if restore else subprocess.PIPE,stderr=errors) as process:
        try:
            if restore:
                with path.open('rb') as source:decrypt_stream(source,process.stdin,key,aad)
                process.stdin.close()
            else:
                with path.open('xb') as target:encrypt_stream(process.stdout,target,key,aad)
            if process.wait(timeout=300):raise RuntimeError('PostgreSQL recovery command failed')
        except BaseException:
            if process.poll() is None:process.kill()
            process.wait();errors.seek(0)
            details=json.dumps({'phase':PHASE,'exit_code':process.returncode,'stderr':errors.read(65536).decode(errors='replace')}).encode()
            with (path.parent/'backup-diagnostic.enc').open('wb') as target:
                encrypt_stream(io.BytesIO(details),target,key,DIAGNOSTIC_AAD)
            raise RuntimeError('PostgreSQL recovery command failed; encrypted operator diagnostic recorded') from None


def docker(args):
    result=subprocess.run(['docker',*args],capture_output=True,timeout=180)
    if result.returncode:raise RuntimeError('Isolated backup container operation failed')
    return result.stdout.decode().strip()


def inventory(db):
    """Content hashes and media references from one exported read-only snapshot."""
    report={};media=set()
    tables=db.execute("select tablename from pg_tables where schemaname='public' order by tablename").fetchall()
    for (table,) in tables:
        rows=db.execute(sql.SQL('select row_to_json(t)::text from public.{} t').format(sql.Identifier(table))).fetchall()
        encoded=[]
        for (row,) in rows:
            value=json.dumps(json.loads(row),sort_keys=True,separators=(',',':'),ensure_ascii=False)
            encoded.append(value)
            record=json.loads(row)
            if table not in {'jobs','audit_events','operations','ai_calls'} and not (table=='media_assets' and record.get('state')=='deleted'):
                media.update(media_references(record))
        report[table]={'rows':len(rows),'sha256':hashlib.sha256('\n'.join(sorted(encoded)).encode()).hexdigest()}
    if 'alembic_version' not in report:raise ValueError('A migrated application database is required')
    return report,sorted(media)


@contextmanager
def provider():
    # Explicit credentials avoid inheriting an unrelated OIDC account.
    from vercel.api import session
    from vercel.blob import sync as blob
    import httpx
    token=os.environ['BLOB_READ_WRITE_TOKEN'];store=os.environ['BLOB_STORE_ID']
    with session(service_options=[blob.SyncBlobServiceOptions(base_url='https://vercel.com/api/blob',
            credentials_factory=lambda:blob.BlobCredentials(token=token,store_id=store))],
            httpx_client_factory=lambda:httpx.Client(timeout=httpx.Timeout(60,connect=10),follow_redirects=False)):
        yield blob


@contextmanager
def media_stream(relative,blob):
    if blob is not None:
        prefix=os.environ.get('BLOB_MEDIA_PREFIX','naivisense/media')
        with blob.stream_blob(prefix+'/'+relative,access='private') as download:
            yield download,download.metadata.size
        return
    configured=os.environ.get('UPLOAD_DIR')
    if not configured:raise ValueError('Local media backup requires an explicit UPLOAD_DIR')
    root=Path(configured).resolve(strict=True)
    path=root/relative
    resolved=path.resolve(strict=True)
    if path.is_symlink() or not resolved.is_relative_to(root) or not resolved.is_file():
        raise ValueError('Unsafe local media reference')
    with resolved.open('rb') as content:
        yield iter(lambda:content.read(65536),b''),os.fstat(content.fileno()).st_size


def write_media(target,references):
    backend=os.environ.get('MEDIA_STORAGE_BACKEND','vercel_blob')
    if backend not in {'local','vercel_blob'}:raise ValueError('Unknown media backup backend')
    hashes={};total=0
    # No provider credentials are needed for a cohort with no referenced media.
    with tarfile.open(fileobj=target,mode='w') as archive,\
            (provider() if references and backend=='vercel_blob' else nullcontext(None)) as blob:
        for relative in references:
            if not MEDIA.fullmatch('/api/v1/media/'+relative):raise ValueError('Unsafe media reference')
            with tempfile.TemporaryFile() as content,media_stream(relative,blob) as (download,expected_size):
                size=0;checksum=hashlib.sha256()
                for chunk in download:
                    size+=len(chunk);total+=len(chunk)
                    if total>capacity_limit():raise ValueError('Backup exceeds its configured capacity; configure a larger independent destination')
                    content.write(chunk);checksum.update(chunk)
                if not size or expected_size is not None and size!=expected_size:
                    raise ValueError('Media backup is incomplete')
                content.seek(0);entry=tarfile.TarInfo(relative);entry.size=size;entry.mode=0o600
                archive.addfile(entry,content);hashes[relative]={'bytes':size,'sha256':checksum.hexdigest()}
    return hashes


def create(output,key):
    phase('source_configuration')
    output=Path(output);output.mkdir(parents=True,mode=0o700,exist_ok=False)
    backup_id=secrets.token_hex(16);field=os.environ['FIELD_ENCRYPTION_KEY']
    if len(field)<32 or field==key.hex():raise ValueError('Separate field and backup encryption keys are required')
    url=os.environ['MANAGED_BACKUP_DATABASE_URL'].replace('postgresql+psycopg://','postgresql://',1)
    parsed=urlsplit(url)
    if parsed.scheme!='postgresql' or not parsed.hostname or parsed.hostname in {'localhost','127.0.0.1','::1'}:
        raise ValueError('Backup source must be the configured external PostgreSQL database')
    expected=os.environ.get('MANAGED_BACKUP_EXPECTED_DATABASE')
    if expected and unquote(parsed.path.lstrip('/'))!=expected:
        raise ValueError('Backup source does not match the expected database')
    with tempfile.TemporaryDirectory(prefix='naivisense-backup-') as temporary:
        temporary=Path(temporary);os.chmod(temporary,0o700)
        ca=temporary/'ca.pem';ca.write_bytes(Path(certifi.where()).read_bytes())
        credentials={'PGHOST':parsed.hostname,'PGPORT':str(parsed.port or 5432),'PGDATABASE':unquote(parsed.path.lstrip('/')),
            'PGUSER':unquote(parsed.username or ''),'PGPASSWORD':unquote(parsed.password or ''),
            'PGSSLMODE':'verify-full','PGSSLROOTCERT':'/backup/ca.pem','PGCONNECT_TIMEOUT':'15','PGOPTIONS':'-c statement_timeout=240000'}
        if any('\n' in v or '\r' in v for v in credentials.values()):raise ValueError('Invalid database connection settings')
        env=temporary/'postgres.env';env.write_text(''.join(k+'='+v+'\n' for k,v in credentials.items()));os.chmod(env,0o600)
        with psycopg.connect(url,sslmode='verify-full',sslrootcert=certifi.where(),connect_timeout=15) as db:
            db.execute('set transaction isolation level repeatable read read only');db.execute("set local timezone='UTC'")
            snapshot=db.execute('select pg_export_snapshot()').fetchone()[0]
            phase('source_inventory')
            tables,references=inventory(db)
            phase('postgres_dump')
            stream_command(['docker','run','--rm','--env-file',str(env),'--mount','type=bind,src='+str(temporary)+',dst=/backup,readonly',IMAGE,
                'pg_dump','--format=custom','--no-owner','--no-acl','--schema=public','--snapshot='+snapshot],
                output/FILES[0],key,(backup_id+FILES[0]).encode())
            with tempfile.TemporaryFile() as content:
                phase('private_media_export')
                media=write_media(content,references);content.seek(0)
                with (output/FILES[1]).open('xb') as target:encrypt_stream(content,target,key,(backup_id+FILES[1]).encode())
            metadata={'field_encryption_key':field,'database_inventory':tables,'media_inventory':media,
                'source_postgres_major':db.info.server_version//10000,'source_database':db.info.dbname}
            with (output/FILES[2]).open('xb') as target:
                encrypt_stream(io.BytesIO(json.dumps(metadata).encode()),target,key,(backup_id+FILES[2]).encode())
    if sum((output/name).stat().st_size for name in FILES)>capacity_limit():raise ValueError('Encrypted bundle exceeds its configured capacity')
    manifest={'version':1,'backup_id':backup_id,'created_at':datetime.now(timezone.utc).isoformat(),'files':{name:digest(output/name) for name in FILES}}
    manifest['authentication']=manifest_mac(manifest,key);(output/'manifest.json').write_text(json.dumps(manifest,indent=2))
    phase('encrypted_bundle_authentication');verify_bundle(output,key)
    return output


def verify_media(source,expected):
    found={}
    with tarfile.open(fileobj=source,mode='r:') as archive:
        for entry in archive:
            if not entry.isfile() or entry.name in found or not MEDIA.fullmatch('/api/v1/media/'+entry.name):
                raise ValueError('Unsafe or duplicate media in recovery archive')
            with archive.extractfile(entry) as content:
                checksum=hashlib.file_digest(content,'sha256').hexdigest()
            found[entry.name]={'bytes':entry.size,'sha256':checksum}
    if found!=expected:raise ValueError('Recovered media differs from the database snapshot')


def restore_list(toc):
    # The isolated database already has public and its vector extension. Keep
    # every table, data, constraint and sequence entry; skip only CREATE SCHEMA.
    lines=toc.splitlines();schema=re.compile(r'^\d+;\s+\d+\s+\d+\s+SCHEMA\s+-\s+public\s+')
    matched=[line for line in lines if schema.match(line)]
    if len(matched)!=1:raise ValueError('Unexpected public-schema entry in PostgreSQL archive')
    return '\n'.join(line for line in lines if not schema.match(line))+'\n'


def prepare_restore_list(path,key,aad,container):
    with tempfile.TemporaryFile() as content:
        with path.open('rb') as source:decrypt_stream(source,content,key,aad)
        content.seek(0)
        listed=subprocess.run(['docker','exec','-i',container,'pg_restore','--list'],stdin=content,capture_output=True,timeout=120)
    if listed.returncode:raise RuntimeError('PostgreSQL recovery archive could not be inspected')
    selected=restore_list(listed.stdout.decode()).encode()
    copied=subprocess.run(['docker','exec','-i',container,'sh','-c','umask 077; cat > /tmp/recovery.list'],input=selected,capture_output=True,timeout=30)
    if copied.returncode:raise RuntimeError('Isolated restore inventory could not be staged')


def restore_test(path,key):
    phase('isolated_restore_configuration')
    path=Path(path);manifest,metadata=verify_bundle(path,key)
    if metadata.get('source_postgres_major')!=18:raise ValueError('Review the restore image for this PostgreSQL version')
    name='naivisense-managed-restore-test-'+secrets.token_hex(8);password=secrets.token_hex(32);owned=False
    try:
        phase('isolated_container_start')
        # Only a container just created by this invocation may ever be restored or removed.
        container=docker(['run','-d','--name',name,'--label','naivisense.restore-test=true','-e','POSTGRES_PASSWORD='+password,
            '-e','POSTGRES_DB=restore_test','-p','127.0.0.1::5432',IMAGE]);owned=True
        if not re.fullmatch('[a-f0-9]{64}',container):raise RuntimeError('Unknown restore container identity')
        port=json.loads(docker(['inspect','--format','{{json .NetworkSettings.Ports}}',container]))['5432/tcp'][0]['HostPort']
        if not str(port).isdigit():raise RuntimeError('Restore port discovery failed')
        for _ in range(60):
            try:
                with psycopg.connect(host='127.0.0.1',port=int(port),dbname='restore_test',user='postgres',password=password,connect_timeout=2) as db:
                    db.execute('create extension vector')
                break
            except psycopg.OperationalError:time.sleep(1)
        else:raise RuntimeError('Isolated restore database did not become ready')
        phase('restore_archive_inventory')
        prepare_restore_list(path/FILES[0],key,(manifest['backup_id']+FILES[0]).encode(),container)
        phase('postgres_restore')
        stream_command(['docker','exec','-i',container,'pg_restore','-U','postgres','-d','restore_test','--no-owner','--no-acl','--exit-on-error','--use-list=/tmp/recovery.list'],
            path/FILES[0],key,(manifest['backup_id']+FILES[0]).encode(),restore=True)
        phase('restored_content_comparison')
        with psycopg.connect(host='127.0.0.1',port=int(port),dbname='restore_test',user='postgres',password=password,connect_timeout=5) as db:
            db.execute("set local timezone='UTC'");actual,_=inventory(db)
        if actual!=metadata['database_inventory']:raise ValueError('Restored PostgreSQL rows differ from the frozen source snapshot')
        with tempfile.TemporaryFile() as media:
            with (path/FILES[1]).open('rb') as source:decrypt_stream(source,media,key,(manifest['backup_id']+FILES[1]).encode())
            media.seek(0);verify_media(media,metadata['media_inventory'])
        result={'restored':True,'postgres_major':18,'tables':len(actual),'rows':sum(t['rows'] for t in actual.values()),
            'media_objects':len(metadata['media_inventory']),'field_key_recovered':True,'live_database_changed':False,'application_workers_started':False}
    finally:
        if owned:docker(['rm','-f','-v',name])
    # Record success only after the isolated resources were removed successfully.
    result.update(status='restored',verified_at=datetime.now(timezone.utc).isoformat(),
        backup_created_at=manifest['created_at'],backup_id=manifest['backup_id'],
        source_database=metadata.get('source_database'))
    (path/'restore-verified.json').write_text(json.dumps(result,indent=2));return result


def publish_verified(path,key):
    """Upload only encrypted recovery files, then restore their downloaded copy."""
    path=Path(path)
    manifest,_=verify_bundle(path,key)
    receipt=json.loads((path/'restore-verified.json').read_text())
    if receipt.get('status')!='restored' or receipt.get('backup_id')!=manifest['backup_id']:
        raise ValueError('A matching successful restore is required before publication')
    prefix=os.environ.get('MANAGED_BACKUP_DESTINATION_PREFIX','')
    if not re.fullmatch(r'[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*',prefix):
        raise ValueError('An explicit safe backup destination prefix is required')
    prefix+='/'+manifest['backup_id']
    names=(*FILES,'manifest.json','restore-verified.json')
    with tempfile.TemporaryDirectory(prefix='naivisense-offhost-restore-') as temporary,provider() as blob:
        downloaded=Path(temporary)
        phase('offhost_encrypted_publication')
        for name in names:
            local=path/name;size=local.stat().st_size;expected=digest(local)
            if size>capacity_limit():raise ValueError('Backup component exceeds its configured capacity')
            with local.open('rb') as source:
                stored=blob.put_blob(prefix+'/'+name,source,access='private',content_length=size,
                    content_type='application/octet-stream',add_random_suffix=False,allow_overwrite=False)
            if stored.pathname!=prefix+'/'+name:raise ValueError('Backup destination identity mismatch')
            total=0
            with blob.stream_blob(stored.pathname,access='private') as remote,(downloaded/name).open('xb') as target:
                for chunk in remote:
                    total+=len(chunk)
                    if total>size:raise ValueError('Downloaded backup component exceeds its expected size')
                    target.write(chunk)
            if total!=size or digest(downloaded/name)!=expected:
                raise ValueError('Off-host backup content does not match the verified bundle')
        phase('offhost_download_restore')
        restored=restore_test(downloaded,key)
    result={'status':'offhost_verified','backup_id':manifest['backup_id'],
        'backup_created_at':manifest['created_at'],'verified_at':datetime.now(timezone.utc).isoformat(),
        'destination':'private_blob','prefix':prefix,'downloaded_restore':restored}
    (path/'offhost-verified.json').write_text(json.dumps(result,indent=2))
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',required=True)
    parser.add_argument('--publish',action='store_true',help='Publish to configured private Blob and restore its downloaded copy')
    args=parser.parse_args()
    key=backup_key();path=create(args.output,key);print(json.dumps(restore_test(path,key)))
    if args.publish:print(json.dumps(publish_verified(path,key)))


if __name__=='__main__':
    try:main()
    except Exception as error:
        print('Managed backup/restore failed in '+PHASE+' ('+type(error).__name__+'). No verified recovery artifact was published.',file=sys.stderr)
        raise SystemExit(1)
