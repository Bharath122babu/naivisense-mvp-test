"""Verify backend hardening on disposable SQLite or labelled Docker services.

Only containers created by this invocation are stopped. Application secrets,
existing databases, deployments and existing containers are never selected.
"""
from pathlib import Path
import argparse
import json
import hashlib
from datetime import datetime,timezone
import os
import secrets
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
PROJECT=ROOT
OUTPUT=ROOT/'docs/verification'
OUTPUT.mkdir(parents=True,exist_ok=True)


def source_identity():
    files=[*sorted((PROJECT/'backend').rglob('*.py')),PROJECT/'backend/requirements.lock']
    return {p.relative_to(PROJECT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in files
            if '__pycache__' not in p.parts}


def command(args,*,env=None,check=True):
    result=subprocess.run(args,env=env,capture_output=True,text=True,timeout=120)
    if check and result.returncode:
        # Do not echo arguments/environment containing ephemeral credentials.
        raise RuntimeError('Verification setup command failed: '+result.stderr[-2000:])
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--mode',choices=('sqlite','postgres'),required=True)
    parser.add_argument('--selection',nargs='*')
    parser.add_argument('--receipt-label',default='')
    args=parser.parse_args()
    started_at=datetime.now(timezone.utc).isoformat()
    source_start=source_identity()
    token=secrets.token_hex(6)
    containers=[]
    environment=os.environ.copy()
    for name in ('NAIVISENSE_TEST_POSTGRES_URL','NAIVISENSE_TEST_REDIS_URL','NAIVISENSE_REQUIRE_INTEGRATION'):
        environment.pop(name,None)
    environment.update(PYTHONPATH=str(PROJECT/'backend'),PYTHONDONTWRITEBYTECODE='1',PYTHONUNBUFFERED='1',
        ENVIRONMENT='development',PUBLIC_TEST_MODE='false',REDIS_URL='',MEDIA_STORAGE_BACKEND='local',
        SERVE_FRONTEND='false',API_WORKERS='1',API_REPLICAS='1',REQUIRE_POSTGRES='false',REQUIRE_MANAGED_DATA='false',
        AUTO_SCHEDULE_RECURRING_SESSIONS='false')
    if args.receipt_label and not args.receipt_label.replace('_','').isalnum():
        parser.error('Receipt label must contain letters, digits or underscores')
    stem='HARDENING_'+args.mode.upper()+('_'+args.receipt_label if args.receipt_label else '')
    receipt=OUTPUT/(stem+'.xml')
    try:
        if args.mode=='postgres':
            password=secrets.token_hex(24)
            name='naivisense-hardening-pg-'+token
            docker_env=environment|{'POSTGRES_PASSWORD':password}
            command(['docker','run','--detach','--rm','--name',name,'--label','naivisense.hardening='+token,
                '--memory','768m','--publish','127.0.0.1::5432',
                '--env','POSTGRES_DB=naivisense_hardening_test','--env','POSTGRES_USER=hardening_owner',
                '--env','POSTGRES_PASSWORD','pgvector/pgvector:pg17'],env=docker_env)
            containers.append(name)
            port=command(['docker','port',name,'5432/tcp']).stdout.strip().split(':')[-1]
            for _ in range(45):
                if command(['docker','exec',name,'pg_isready','-U','hardening_owner','-d','naivisense_hardening_test'],check=False).returncode==0:break
                time.sleep(1)
            else:raise RuntimeError('Disposable PostgreSQL did not become ready')
            url=f'postgresql+psycopg://hardening_owner:{password}@127.0.0.1:{port}/naivisense_hardening_test'
            redis='naivisense-hardening-redis-'+token
            command(['docker','run','--detach','--rm','--name',redis,'--label','naivisense.hardening='+token,
                '--memory','192m','--publish','127.0.0.1::6379','redis:7-alpine','redis-server',
                '--save','','--appendonly','no','--maxmemory','128mb','--maxmemory-policy','noeviction'])
            containers.append(redis)
            redis_port=command(['docker','port',redis,'6379/tcp']).stdout.strip().split(':')[-1]
            environment.update(DATABASE_URL=url,AUTO_CREATE_SCHEMA='false',
                NAIVISENSE_TEST_POSTGRES_URL=url,NAIVISENSE_TEST_REDIS_URL=f'redis://127.0.0.1:{redis_port}/0',
                NAIVISENSE_REQUIRE_INTEGRATION='true')
            print('Disposable PostgreSQL17/pgvector and Redis7 started on loopback; applying migrations to new test database.',flush=True)
            result=subprocess.run([sys.executable,'-m','alembic','upgrade','head'],cwd=PROJECT/'backend',env=environment)
            if result.returncode:return result.returncode
        print('Running backend tests on '+args.mode+'; external providers disabled by test fixtures.',flush=True)
        commandline=[sys.executable,'-m','pytest','-q','-p','no:cacheprovider','--junitxml='+str(receipt),
            *(args.selection or ['backend/tests'])]
        result=subprocess.run(commandline,cwd=PROJECT,env=environment)
        summary={'mode':args.mode,'exit_code':result.returncode,'providers_contacted':False,
            'started_at':started_at,'completed_at':datetime.now(timezone.utc).isoformat(),
            'source_sha256':source_start,'source_unchanged_during_run':source_start==source_identity(),
            'receipt':str(receipt),'selection':args.selection or ['backend/tests']}
        if receipt.is_file():
            suite=next(ET.parse(receipt).getroot().iter('testsuite'))
            summary.update({key:suite.attrib[key] for key in ('tests','failures','errors','skipped','time')})
        (OUTPUT/(stem+'.json')).write_text(json.dumps(summary,indent=2)+'\n',encoding='utf-8')
        return result.returncode
    finally:
        for name in reversed(containers):
            labels=command(['docker','inspect','--format','{{json .Config.Labels}}',name],check=False)
            if labels.returncode==0 and json.loads(labels.stdout or '{}').get('naivisense.hardening')==token:
                command(['docker','stop','--time','5',name],check=False)
        if containers:print('Only this invocation\'s disposable containers were stopped.',flush=True)


if __name__=='__main__':
    raise SystemExit(main())
