"""Run synthetic load in an isolated Linux namespace; no host ports or live data."""
import argparse
import json
import os
import secrets
import subprocess
import time
from verify_hardening import command, PROJECT, OUTPUT


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--users', type=int, choices=[50, 250, 1000], default=1000)
    parser.add_argument('--duration', type=int, default=30)
    args = parser.parse_args()
    if not 30 <= args.duration <= 1800:
        parser.error('Duration must be 30–1800 seconds')
    token = secrets.token_hex(6)
    image = 'naivisense-backend-verification:20261103'
    subprocess.run(['docker', 'build', '-t', image, '-f', str(PROJECT/'tools/Dockerfile.verification'),
                    str(PROJECT)], check=True)
    owned = []
    environment = os.environ.copy()
    environment.update(CI='true', ENVIRONMENT='development', PUBLIC_TEST_MODE='false',
        POSTGRES_PASSWORD=secrets.token_hex(24), AUTO_CREATE_SCHEMA='false',
        REQUIRE_POSTGRES='false', REQUIRE_MANAGED_DATA='false', MEDIA_STORAGE_BACKEND='local',
        SERVE_FRONTEND='false', API_WORKERS='2', API_REPLICAS='1',
        AI_GENERATION_PROVIDER='gemini', AI_APPROVED_PROVIDERS='gemini',
        AUTO_SCHEDULE_RECURRING_SESSIONS='false', SOCKET_CONNECT_IP_PER_MINUTE='10000',
        LOG_DIR='/tmp/logs', UPLOAD_DIR='/tmp/uploads', PYTHONPATH='/source/backend',
        GEMINI_API_KEY='', DEEPSEEK_API_KEY='', MIMO_API_KEY='', RECOVERY_SMTP_HOST='',
        RECOVERY_SMTP_PASSWORD='', GOOGLE_CLIENT_ID='', GOOGLE_CLIENT_SECRET='', CLAMAV_HOST='')
    for key in ('JWT_ACCESS_SECRET','JWT_REFRESH_SECRET','FIELD_ENCRYPTION_KEY','GOOGLE_OAUTH_STATE_SECRET'):
        environment[key] = secrets.token_hex(32)
    pg = 'naivisense-linux-capacity-pg-' + token
    try:
        command(['docker','run','-d','--rm','--name',pg,'--label','naivisense.capacity='+token,
            '--memory','768m','-e','POSTGRES_PASSWORD','-e','POSTGRES_USER=capacity_owner',
            '-e','POSTGRES_DB=naivisense_capacity_test','pgvector/pgvector:pg17'],env=environment)
        owned.append(pg)
        for _ in range(45):
            if command(['docker','exec',pg,'pg_isready','-U','capacity_owner',
                        '-d','naivisense_capacity_test'],check=False).returncode == 0:
                break
            time.sleep(1)
        else:
            raise RuntimeError('Disposable Linux PostgreSQL did not become ready')
        broker = 'naivisense-linux-capacity-redis-' + token
        command(['docker','run','-d','--rm','--name',broker,'--label','naivisense.capacity='+token,
            '--network','container:'+pg,'--memory','192m','redis:7-alpine','redis-server',
            '--save','','--appendonly','no','--maxmemory','128mb','--maxmemory-policy','noeviction'])
        owned.append(broker)
        environment.update(DATABASE_URL='postgresql+psycopg://capacity_owner:'+
            environment['POSTGRES_PASSWORD']+'@127.0.0.1:5432/naivisense_capacity_test',
            REDIS_URL='redis://127.0.0.1:6379/14')
        # Pass only enumerated synthetic settings. Never pass the user's host env wholesale.
        keys = ['CI','ENVIRONMENT','PUBLIC_TEST_MODE','AUTO_CREATE_SCHEMA','REQUIRE_POSTGRES',
            'REQUIRE_MANAGED_DATA','MEDIA_STORAGE_BACKEND','SERVE_FRONTEND','API_WORKERS','API_REPLICAS',
            'AI_GENERATION_PROVIDER','AI_APPROVED_PROVIDERS','AUTO_SCHEDULE_RECURRING_SESSIONS',
            'SOCKET_CONNECT_IP_PER_MINUTE','LOG_DIR','UPLOAD_DIR','PYTHONPATH','GEMINI_API_KEY',
            'DEEPSEEK_API_KEY','MIMO_API_KEY','RECOVERY_SMTP_HOST','RECOVERY_SMTP_PASSWORD',
            'GOOGLE_CLIENT_ID','GOOGLE_CLIENT_SECRET','CLAMAV_HOST','JWT_ACCESS_SECRET',
            'JWT_REFRESH_SECRET','FIELD_ENCRYPTION_KEY','GOOGLE_OAUTH_STATE_SECRET','DATABASE_URL','REDIS_URL']
        common = ['docker','run','--rm','--network','container:'+pg,'--memory','2g',
            '--label','naivisense.capacity='+token,'--mount',f'type=bind,source={PROJECT},target=/source,readonly',
            '--mount',f'type=bind,source={OUTPUT},target=/evidence']
        for key in keys:
            common += ['-e',key]
        migration = subprocess.run(common+['-w','/source/backend',image,'python','-m','alembic',
                                   'upgrade','head'],env=environment)
        if migration.returncode:
            return migration.returncode
        runner = 'naivisense-linux-capacity-runner-' + token
        owned.append(runner)
        report = f'/evidence/CAPACITY_LINUX_{args.users}_{args.duration}.json'
        return subprocess.run(common+['--name',runner,image,'python','tools/verify_staging_capacity.py',
            '--users',str(args.users),'--duration',str(args.duration),'--output',report],env=environment).returncode
    finally:
        for name in reversed(owned):
            inspected = command(['docker','inspect','--format','{{json .Config.Labels}}',name],check=False)
            if inspected.returncode == 0 and json.loads(inspected.stdout or '{}').get('naivisense.capacity') == token:
                command(['docker','stop','--time','5',name],check=False)
        print('Only this Linux verification invocation\'s labelled containers were stopped.',flush=True)


if __name__ == '__main__':
    raise SystemExit(main())
