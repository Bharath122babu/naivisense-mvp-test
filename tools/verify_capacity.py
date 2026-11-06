"""Run the capacity harness against only newly owned disposable services."""
import argparse
import json
import os
import secrets
import subprocess
import sys
import time
from pathlib import Path
from verify_hardening import command,PROJECT,OUTPUT


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--users',type=int,choices=[50,250,1000],default=50)
    parser.add_argument('--duration',type=int,default=30)
    args=parser.parse_args();token=secrets.token_hex(6);owned=[]
    environment=os.environ.copy()
    environment.update(CI='true',ENVIRONMENT='development',PUBLIC_TEST_MODE='false',
        MEDIA_STORAGE_BACKEND='local',SERVE_FRONTEND='false',AUTO_CREATE_SCHEMA='false',
        REQUIRE_POSTGRES='false',REQUIRE_MANAGED_DATA='false',API_WORKERS='2',API_REPLICAS='1',
        AI_GENERATION_PROVIDER='gemini',AI_APPROVED_PROVIDERS='gemini',
        SOCKET_CONNECT_IP_PER_MINUTE='10000',AUTO_SCHEDULE_RECURRING_SESSIONS='false')
    for name in ('GEMINI_API_KEY','DEEPSEEK_API_KEY','MIMO_API_KEY','RECOVERY_SMTP_HOST',
                 'RECOVERY_SMTP_USER','RECOVERY_SMTP_PASSWORD','GOOGLE_CLIENT_ID','GOOGLE_CLIENT_SECRET','CLAMAV_HOST'):
        environment[name]=''
    for name in ('JWT_ACCESS_SECRET','JWT_REFRESH_SECRET','GOOGLE_OAUTH_STATE_SECRET','FIELD_ENCRYPTION_KEY'):
        environment[name]=secrets.token_hex(32)
    for name in ('NAIVISENSE_TEST_POSTGRES_URL','NAIVISENSE_TEST_REDIS_URL','NAIVISENSE_REQUIRE_INTEGRATION'):
        environment.pop(name,None)
    try:
        password=secrets.token_hex(24);pg='naivisense-capacity-pg-'+token
        command(['docker','run','-d','--rm','--name',pg,'--label','naivisense.capacity='+token,
            '--memory','768m','-p','127.0.0.1::5432','-e','POSTGRES_PASSWORD','-e','POSTGRES_USER=capacity_owner',
            '-e','POSTGRES_DB=naivisense_capacity_test','pgvector/pgvector:pg17'],env=environment|{'POSTGRES_PASSWORD':password})
        owned.append(pg)
        port=command(['docker','port',pg,'5432/tcp']).stdout.strip().split(':')[-1]
        for _ in range(45):
            if command(['docker','exec',pg,'pg_isready','-U','capacity_owner','-d','naivisense_capacity_test'],check=False).returncode==0:break
            time.sleep(1)
        else:raise RuntimeError('Disposable capacity database did not become ready')
        redis='naivisense-capacity-redis-'+token
        command(['docker','run','-d','--rm','--name',redis,'--label','naivisense.capacity='+token,
            '--memory','192m','-p','127.0.0.1::6379','redis:7-alpine','redis-server',
            '--save','','--appendonly','no','--maxmemory','128mb','--maxmemory-policy','noeviction'])
        owned.append(redis)
        redis_port=command(['docker','port',redis,'6379/tcp']).stdout.strip().split(':')[-1]
        environment.update(DATABASE_URL=f'postgresql+psycopg://capacity_owner:{password}@127.0.0.1:{port}/naivisense_capacity_test',
            REDIS_URL=f'redis://127.0.0.1:{redis_port}/14',PYTHONPATH=str(PROJECT/'backend'),PYTHONDONTWRITEBYTECODE='1')
        if subprocess.run([sys.executable,'-m','alembic','upgrade','head'],cwd=PROJECT/'backend',env=environment).returncode:
            return 1
        report=OUTPUT/f'CAPACITY_{args.users}_{args.duration}.json'
        print(f'Running {args.users} synthetic users for {args.duration}s on disposable PostgreSQL/Redis; no real providers.',flush=True)
        return subprocess.run([sys.executable,'tools/verify_staging_capacity.py','--users',str(args.users),
            '--duration',str(args.duration),'--output',str(report)],cwd=PROJECT,env=environment).returncode
    finally:
        for name in reversed(owned):
            inspected=command(['docker','inspect','--format','{{json .Config.Labels}}',name],check=False)
            if inspected.returncode==0 and json.loads(inspected.stdout or '{}').get('naivisense.capacity')==token:
                command(['docker','stop','--time','5',name],check=False)
        if owned:print('Only this capacity invocation\'s disposable containers were stopped.',flush=True)


if __name__=='__main__':raise SystemExit(main())
