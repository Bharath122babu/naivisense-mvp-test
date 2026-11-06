"""Stop and restart only newly owned disposable dependencies; never use live data."""
import argparse
from contextlib import ExitStack
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import sys
import tempfile
import time

import httpx
from verify_hardening import PROJECT, OUTPUT, source_identity
from verify_staging_capacity import stop_owned_server

PHASE='initialization'


def phase(value):
    global PHASE
    PHASE=value
    print('Dependency rehearsal phase: '+value,flush=True)


def docker(arguments, environment=None):
    result=subprocess.run(['docker',*arguments],env=environment,capture_output=True,text=True,timeout=120)
    if result.returncode:raise RuntimeError('Disposable dependency command failed; provider diagnostics suppressed')
    return result.stdout.strip()


def owned(name,token):
    labels=json.loads(docker(['inspect','--format','{{json .Config.Labels}}',name]))
    if labels.get('naivisense.outage')!=token:raise RuntimeError('Dependency ownership changed')


def response(origin,path,expected,code=None):
    result=httpx.get(origin+path,timeout=12)
    if result.status_code!=expected:raise RuntimeError('Unexpected dependency readiness status')
    if code and result.json().get('error',{}).get('code')!=code:
        raise RuntimeError('Unexpected dependency error contract')
    return {'status':result.status_code,'code':code}


def wait_ready(origin,server):
    for _ in range(100):
        if server.poll() is not None:raise RuntimeError('Disposable API exited unexpectedly')
        try:
            if httpx.get(origin+'/ready',timeout=3).status_code==200:return
        except httpx.HTTPError:pass
        time.sleep(.2)
    raise RuntimeError('Disposable API did not recover readiness')


def login(origin,expected,code):
    result=httpx.post(origin+'/api/v1/auth/login',json={
        'phone':'+919990000000','password':'unused-synthetic-password'},timeout=12)
    if result.status_code!=expected or result.json().get('error',{}).get('code')!=code:
        raise RuntimeError('Unexpected dependency login contract')
    return {'status':result.status_code,'code':code}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,default=OUTPUT/'DEPENDENCY_OUTAGES.json')
    args=parser.parse_args()
    token=secrets.token_hex(8);containers=[];server=None;proof={};start=source_identity()
    # Enumerate the entire child environment rather than inheriting provider keys.
    environment={key:value for key,value in os.environ.items() if key.upper() in
        {'PATH','SYSTEMROOT','WINDIR','TEMP','TMP','HOME','USERPROFILE','COMSPEC','PATHEXT'}}
    environment.update(ENVIRONMENT='development',PUBLIC_TEST_MODE='false',CI='true',
        REQUIRE_POSTGRES='true',REQUIRE_MANAGED_DATA='true',AUTO_CREATE_SCHEMA='false',
        API_WORKERS='1',API_REPLICAS='1',JOBS_ENABLED='true',SERVE_FRONTEND='false',
        AUTO_SCHEDULE_RECURRING_SESSIONS='false',MEDIA_STORAGE_BACKEND='local',
        PYTHONPATH=str(PROJECT/'backend'),PYTHONUNBUFFERED='1',
        GEMINI_API_KEY='',DEEPSEEK_API_KEY='',MIMO_API_KEY='',
        GOOGLE_CLIENT_ID='',GOOGLE_CLIENT_SECRET='',RECOVERY_SMTP_PASSWORD='')
    for key in ('POSTGRES_PASSWORD','JWT_ACCESS_SECRET','JWT_REFRESH_SECRET',
                'GOOGLE_OAUTH_STATE_SECRET','FIELD_ENCRYPTION_KEY'):
        environment[key]=secrets.token_hex(32)
    # Docker may assign a different ephemeral host port after a restart.
    # Reserve explicit distinct ports so an outage never changes the endpoint.
    with socket.socket() as first,socket.socket() as second:
        first.bind(('127.0.0.1',0));second.bind(('127.0.0.1',0))
        pg_port=first.getsockname()[1];redis_port=second.getsockname()[1]
    try:
        phase('create_disposable_services')
        pg='naivisense-outage-pg-'+token
        docker(['run','-d','--name',pg,'--label','naivisense.outage='+token,'--memory','768m',
            '-p',f'127.0.0.1:{pg_port}:5432','-e','POSTGRES_PASSWORD','-e','POSTGRES_USER=outage_owner',
            '-e','POSTGRES_DB=naivisense_outage_test','pgvector/pgvector:pg18'],environment)
        containers.append(pg)
        for _ in range(50):
            probe=subprocess.run(['docker','exec',pg,'pg_isready','-U','outage_owner',
                '-d','naivisense_outage_test'],capture_output=True,timeout=10)
            if probe.returncode==0:break
            time.sleep(.2)
        else:raise RuntimeError('Disposable PostgreSQL did not start')
        redis='naivisense-outage-redis-'+token
        docker(['run','-d','--name',redis,'--label','naivisense.outage='+token,'--memory','192m',
            '-p',f'127.0.0.1:{redis_port}:6379','redis:7-alpine','redis-server','--save','','--appendonly','no'])
        containers.append(redis)
        pg_port=int(docker(['port',pg,'5432/tcp']).rsplit(':',1)[1])
        redis_port=int(docker(['port',redis,'6379/tcp']).rsplit(':',1)[1])
        environment.update(DATABASE_URL='postgresql+psycopg://outage_owner:'+
            environment['POSTGRES_PASSWORD']+f'@127.0.0.1:{pg_port}/naivisense_outage_test',
            REDIS_URL=f'redis://127.0.0.1:{redis_port}/14')
        with tempfile.TemporaryDirectory(prefix='naivisense-outage-') as temporary,ExitStack() as resources:
            def stop_api():
                nonlocal server
                if server is not None:
                    stop_owned_server(server);server=None
            resources.callback(stop_api)
            folder=Path(temporary)
            environment.update(UPLOAD_DIR=str(folder/'uploads'),LOG_DIR=str(folder/'logs'))
            with (folder/'server.log').open('w') as log:
                phase('migrate_disposable_database')
                migration=subprocess.run([sys.executable,'-m','alembic','upgrade','head'],
                    cwd=PROJECT/'backend',env=environment,stdout=log,stderr=log,timeout=120)
                if migration.returncode:raise RuntimeError('Disposable outage migrations failed')
                with socket.socket() as listener:
                    listener.bind(('127.0.0.1',0));port=listener.getsockname()[1]
                origin=f'http://127.0.0.1:{port}'
                def launch():
                    return subprocess.Popen([sys.executable,'-m','uvicorn','app.main:asgi_app',
                        '--host','127.0.0.1','--port',str(port),'--no-access-log'],
                        cwd=PROJECT/'backend',env=environment,stdout=log,stderr=log,
                        start_new_session=os.name!='nt')
                phase('start_disposable_api')
                server=launch();wait_ready(origin,server)
                proof['baseline']=login(origin,401,'UNAUTHORIZED')
                phase('redis_outage')
                owned(redis,token);docker(['stop','--time','2',redis])
                proof['redis_down_ready']=response(origin,'/ready',503,'REALTIME_BROKER_UNAVAILABLE')
                proof['redis_down_login']=login(origin,503,'RATE_LIMIT_STORE_UNAVAILABLE')
                phase('redis_recovery')
                docker(['start',redis]);wait_ready(origin,server)
                proof['redis_recovered']=login(origin,401,'UNAUTHORIZED')
                phase('postgres_outage')
                owned(pg,token);docker(['stop','--time','2',pg])
                proof['database_down_health']=response(origin,'/health',200)
                proof['database_down_ready']=response(origin,'/ready',503,'DATABASE_UNAVAILABLE')
                proof['database_down_login']=login(origin,503,'DATABASE_UNAVAILABLE')
                phase('postgres_recovery')
                docker(['start',pg]);wait_ready(origin,server)
                proof['database_recovered']=login(origin,401,'UNAUTHORIZED')
                phase('api_restart')
                stop_owned_server(server);server=None
                server=launch();wait_ready(origin,server)
                proof['api_restarted']=login(origin,401,'UNAUTHORIZED')
                stop_owned_server(server);server=None
    finally:
        if sys.exc_info()[0] is None:phase('owned_resource_cleanup')
        else:print('Dependency rehearsal phase: owned_resource_cleanup',flush=True)
        if server is not None:stop_owned_server(server)
        for name in reversed(containers):
            owned(name,token);docker(['rm','-f','-v',name])
    result={'passed':True,'checks':proof,'recorded_at':datetime.now(timezone.utc).isoformat(),
        'source_unchanged_during_run':start==source_identity(),'source_sha256':start,
        'harness_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        'scope':'Disposable local PostgreSQL 18, Redis and API process; no live data or external providers.',
        'owned_resources_removed':True}
    if not result['source_unchanged_during_run']:raise RuntimeError('Application source changed during outage rehearsal')
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(result,indent=2))
    print(json.dumps({key:value for key,value in result.items() if key!='source_sha256'},indent=2))


if __name__=='__main__':
    try:main()
    except Exception as error:
        print('Dependency rehearsal failed in '+PHASE+' ('+type(error).__name__+'); no successful receipt recorded.')
        raise SystemExit(1) from None
