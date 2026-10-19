"""Promote an immutable Docker image after backup; roll back same-schema failures.

Runs on the owned Docker host with its private environment already configured.
It refuses automatic cross-schema promotion: a reviewed migration and compatible
rollback image must be established separately before automatic delivery resumes.
"""
import argparse
import json
import os
from pathlib import Path
import re
import runpy
import tempfile
import time
from urllib.request import urlopen
from dotenv import dotenv_values
import backup_restore as backup
import rollback_production


def command(args):
    return backup._run(args).decode().strip()


def readiness(base,revision,execute,commit=None):
    raw=execute(base+['exec','-T','api','python','-c',
        'import urllib.request; print(urllib.request.urlopen("http://127.0.0.1:8000/ready",timeout=10).read().decode())'])
    value=json.loads(raw)
    if value.get('status')!='ready' or value.get('revision')!=revision:
        raise RuntimeError('Promoted API did not report the expected schema readiness')
    if commit and value.get('release_commit')!=commit:raise RuntimeError('Promoted API did not report the expected source commit')


def promote(env_file,project,commit,*,execute=command,create_backup=backup.create_backup,probe=None):
    if not re.fullmatch('[0-9a-f]{40}',commit):raise ValueError('Promotion requires a full immutable source commit')
    if not re.fullmatch('[a-z][a-z0-9-]{2,60}',project):raise ValueError('Invalid Compose project')
    env_file=Path(env_file).resolve()
    if not env_file.is_file() or env_file.is_symlink():raise ValueError('The private server environment must already exist')
    values=dotenv_values(env_file)
    key=values.get('BACKUP_ENCRYPTION_KEY','')
    if not re.fullmatch('[0-9a-fA-F]{64}',key):raise ValueError('A separate backup encryption key is required')
    origin='https://'+values.get('PUBLIC_DOMAIN','')
    if not re.fullmatch(r'https://[a-z0-9.-]+',origin) or values.get('PUBLIC_DOMAIN','').endswith(('.test','.invalid','.example')):
        if os.environ.get('NAIVISENSE_CI_PROMOTION')!='true':raise ValueError('A real HTTPS public domain must be configured')
    base=backup.compose(env_file,project)
    execute(base+['config','--quiet'])
    container=execute(base+['ps','--status','running','--quiet','api'])
    if not re.fullmatch('[a-f0-9]{12,64}',container):raise ValueError('Exactly one existing deployment is required; bootstrap the host first')
    previous=execute(['docker','inspect','--format','{{.Image}}',container])
    if not re.fullmatch('sha256:[a-f0-9]{64}',previous):raise ValueError('The previous image must be retained locally')
    revision=runpy.run_path(str(backup.ROOT/'backend/app/schema_version.py'))['CURRENT_REVISION']
    actual=execute(base+['exec','-T','api','python','-c',
        'from app.db import engine; from sqlalchemy import text; '
        'c=engine.connect(); print(c.execute(text("SELECT version_num FROM alembic_version")).scalar_one()); c.close()'])
    if actual!=revision:
        raise ValueError('SCHEMA_MIGRATION_REQUIRED: rehearse/apply the reviewed migration and retain a schema-compatible rollback image first')
    readiness(base,revision,execute)
    tag='naivisense:'+commit
    execute(['docker','build','--file',str(backup.ROOT/'Dockerfile.production'),'--build-arg','RELEASE_COMMIT='+commit,
             '--label','org.opencontainers.image.revision='+commit,'--tag',tag,str(backup.ROOT)])
    candidate=execute(['docker','image','inspect','--format','{{.Id}}',tag])
    if not re.fullmatch('sha256:[a-f0-9]{64}',candidate):raise ValueError('Candidate image was not identified immutably')
    image_revision=execute(['docker','run','--rm','--network','none','--entrypoint','python',candidate,
        '-c','from app.schema_version import CURRENT_REVISION; print(CURRENT_REVISION)'])
    if image_revision!=revision:raise ValueError('Candidate image and source schema disagree')
    target=env_file.parent/'release-backups'/commit/(str(time.time_ns()))
    create_backup(env_file,target,bytes.fromhex(key),project=project)
    original=env_file.read_text()
    receipt={'commit':commit,'image':candidate,'previous_image':previous,'revision':revision,
             'backup':str(target),'status':'ready','database_downgraded':False}
    updated=re.sub(r'(?m)^RELEASE_TAG=.*$', 'RELEASE_TAG='+commit,original)
    if updated==original and not re.search(r'(?m)^RELEASE_TAG=',original):updated=original.rstrip()+'\nRELEASE_TAG='+commit+'\n'
    def write_environment(content):
        pending=env_file.with_suffix('.release-pending')
        pending.write_text(content);pending.chmod(0o600);pending.replace(env_file)
    # The existing encrypted backup exporter pauses and resumes all API writers.
    # Never use a local-only image: an override retains volume/project identities.
    with tempfile.TemporaryDirectory(prefix='naivisense-promote-') as folder:
        override=Path(folder)/'image.json'
        def switch(image):
            override.write_text(json.dumps({'services':{'api':{'image':image}}}))
            execute(base+['-f',str(override),'up','-d','--no-deps','--wait','--wait-timeout','180','api'])
            readiness(base,revision,execute,commit if image==candidate else None)
        try:
            switch(candidate)
            if probe:probe(origin,revision)
            else:
                with urlopen(origin+'/ready',timeout=20) as response:value=json.load(response)
                if value.get('status')!='ready' or value.get('revision')!=revision or value.get('release_commit')!=commit:
                    raise RuntimeError('Public HTTPS readiness did not match the promoted source')
            write_environment(updated)
            destination=env_file.parent/'last-deployment.json'
            pending=destination.with_suffix('.pending');pending.write_text(json.dumps(receipt,indent=2));pending.replace(destination)
        except Exception:
            try:
                switch(previous)
                write_environment(original)
            except Exception:raise RuntimeError('Promotion and rollback failed; operator intervention is required') from None
            raise RuntimeError('Promotion failed; the previous image was restored without database downgrade') from None
    return receipt


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--env-file',required=True);parser.add_argument('--project',default='naivisense-production')
    parser.add_argument('--commit',required=True);parser.add_argument('--execute',action='store_true')
    args=parser.parse_args()
    if not args.execute:parser.error('Promotion requires --execute after reviewing CI and migration compatibility')
    try:print(json.dumps(promote(args.env_file,args.project,args.commit)))
    except (ValueError,RuntimeError) as error:print(str(error));raise SystemExit(1)
    except Exception:print('Promotion failed; inspect private host diagnostics');raise SystemExit(1)


if __name__=='__main__':main()
