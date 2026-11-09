"""Bounded, credential-free CI workload; never accepts a remote service origin.

Seeds a fresh, dedicated local PostgreSQL database, starts two ASGI workers and
exercises distinct users, writes, media, authenticated Socket.IO and simulated
AI. Reports are hardware/workload evidence, not a production capacity promise.
"""
from __future__ import annotations

import argparse
import asyncio
from collections import Counter, defaultdict
from contextlib import AsyncExitStack
from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
import platform
import re
from pathlib import Path
import secrets
import signal
import socket
import subprocess
import sys
import tempfile
import time

import httpx
from sqlalchemy.engine import make_url

ROOT = Path(__file__).resolve().parents[1]


def source_identity():
    files = [*sorted((ROOT/'backend').rglob('*.py')), ROOT/'backend/requirements.lock',
             ROOT/'tools/verify_staging_capacity.py', ROOT/'tools/capacity_asgi.py']
    return {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in files if '__pycache__' not in p.parts}


def stop_owned_server(server):
    if os.name=='nt':
        # terminate() leaves Windows worker children holding logs/sockets open.
        # Select only the process tree created by this Popen invocation.
        subprocess.run(['taskkill','/PID',str(server.pid),'/T','/F'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=20)
    else:
        try:os.killpg(server.pid,signal.SIGTERM)
        except ProcessLookupError:pass
    try:server.wait(timeout=20)
    except subprocess.TimeoutExpired:
        if os.name!='nt':
            try:os.killpg(server.pid,signal.SIGKILL)
            except ProcessLookupError:pass
        else:server.kill()
        server.wait(timeout=10)


def validate_environment():
    try:
        db = make_url(os.environ.get('DATABASE_URL', ''))
        from urllib.parse import urlsplit
        redis = urlsplit(os.environ.get('REDIS_URL', ''))
        valid = (os.environ.get('CI') == 'true' and
                 db.get_backend_name() == 'postgresql' and
                 db.database == 'naivisense_capacity_test' and
                 db.host in {'localhost', '127.0.0.1'} and
                 redis.scheme == 'redis' and redis.hostname in {'localhost', '127.0.0.1'} and
                 redis.path == '/14' and not any(os.environ.get(k) for k in
                     ('GEMINI_API_KEY', 'DEEPSEEK_API_KEY','MIMO_API_KEY','GOOGLE_CLIENT_SECRET', 'RECOVERY_SMTP_PASSWORD')))
    except Exception:
        valid = False
    if not valid:
        raise RuntimeError('Capacity verification requires credential-free CI, local naivisense_capacity_test and Redis database 14')


def seed(users):
    from sqlalchemy import inspect, text
    from app import models
    from app.db import SessionLocal, engine
    from app.security import hash_password, issue_access
    from app.schema_version import CURRENT_REVISION
    if not inspect(engine).has_table('alembic_version'):
        raise RuntimeError('Migrate the fresh capacity database first')
    now = datetime.now(timezone.utc)
    password = hash_password(secrets.token_urlsafe(32))
    actors, parents, therapists, centers = [], [], [], []
    with SessionLocal() as db:
        if db.execute(text('SELECT version_num FROM alembic_version')).scalar_one() != CURRENT_REVISION or db.query(models.User).count():
            raise RuntimeError('Capacity seed refuses an outdated or nonempty database')
        for i in range(5):
            u = models.User(role='center_head', name=f'Capacity centre {i}', phone=f'+919600000{i:03}', password_hash=password, is_verified=True)
            db.add(u); db.flush()
            db.add(models.CenterProfile(user_id=u.id, center_name=u.name, status='active', centre_code=f'CAP-{i:05}'))
            centers.append(u)
        clinical_count = max(1, users // 5)
        for i in range(users):
            role = 'therapist' if i < clinical_count else 'parent'
            center = centers[i % len(centers)]
            u = models.User(role=role, name=f'Capacity {role} {i}', phone=f'+919610{i:06}', password_hash=password, center_id=center.id, is_verified=True)
            db.add(u); db.flush()
            profile = models.TherapistProfile if role == 'therapist' else models.ParentProfile
            db.add(profile(user_id=u.id, center_id=center.id))
            session = models.RefreshSession(user_id=u.id, token_hash=secrets.token_hex(32), expires_at=now + timedelta(hours=2))
            db.add(session); db.flush()
            actor = {'id':u.id, 'role':role, 'center':center.id,
                     'headers':{'Authorization':'Bearer ' + issue_access(u, session.id)}}
            actors.append(actor)
            (therapists if role == 'therapist' else parents).append(actor)
        for i, parent in enumerate(parents):
            therapist = therapists[i % len(therapists)]
            assert therapist['center']==parent['center']
            child = models.Child(name=f'Capacity child {i}', dob=now-timedelta(days=2200), gender='boy', parent_id=parent['id'], center_id=parent['center'])
            db.add(child); db.flush()
            db.add(models.ChildTherapist(child_id=child.id, therapist_id=therapist['id'], therapy_type='speech'))
            parent.update(child=child.id, child_name=child.name)
            common={'center_id':parent['center'],'child_id':child.id,'therapist_id':therapist['id'],
                    'title':'Synthetic capacity plan','start_date':now-timedelta(days=30),'end_date':now+timedelta(days=30)}
            db.add(models.HomePlan(**common,tasks=[{'task_id':'capacity-task','title':'Synthetic activity','frequency':'daily'}]))
            db.add(models.DietPlan(**common,meals=[{'meal_id':'capacity-meal','name':'Synthetic meal','foods':[]}]))
            for day in range(20):
                start = now - timedelta(days=day + 1)
                s = models.Session(center_id=parent['center'], child_id=child.id, therapist_id=therapist['id'], scheduled_at=start,
                                   end_at=start+timedelta(minutes=45), type='speech', status='completed',
                                   notes={'communication_score':6, 'homework':'Synthetic workload only'})
                db.add(s); db.flush()
                if day == 0:
                    parent['session'] = s.id
                    therapist.setdefault('child', child.id)
                    therapist.setdefault('child_name', child.name)
                    therapist.setdefault('session', s.id)
        # Every clinical actor needs its own authorized child/session for draft writes.
        for therapist in therapists:
            if 'child' not in therapist:
                parent = next(p for p in parents if p['center'] == therapist['center'])
                therapist.update(child=parent['child'], child_name=parent['child_name'], session=parent['session'])
                db.add(models.ChildTherapist(child_id=parent['child'], therapist_id=therapist['id'], therapy_type='speech'))
                s = models.Session(center_id=therapist['center'], child_id=parent['child'], therapist_id=therapist['id'],
                                   scheduled_at=now-timedelta(days=25), end_at=now-timedelta(days=25)+timedelta(minutes=45),
                                   type='speech', status='completed')
                db.add(s); db.flush(); therapist['session'] = s.id
        db.commit()
    return actors


def summary(values):
    ordered = sorted(values)
    if not ordered:
        return {'requests':0}
    return {'requests':len(values), **{name:round(ordered[min(len(ordered)-1, int(len(ordered)*fraction))], 1)
                                     for name, fraction in [('p50_ms',.5),('p95_ms',.95),('p99_ms',.99)]}, 'max_ms':round(max(values),1)}


def response_allowed(kind,status,error):
    if status in {200,201,204}:return True
    # Concurrent clinical edits must invalidate an in-flight answer. This is a
    # reported safety rejection, never permission to return stale care advice.
    expected={429:'AI_QUOTA_EXCEEDED',503:'AI_BUSY',409:'AI_CONTEXT_CHANGED'}
    return (kind=='ai' and isinstance(error,dict) and error.get('retryable') is True
            and status in expected and error.get('code')==expected[status])


def virtual_action(role, turn):
    """Keep one action per interval, including the initial private-draft read."""
    if role=='therapist':
        if turn==0:return 'restore_draft'
        if turn%5==1:return 'write'
    return 'read'


async def workload(origin, actors, duration, interval):
    import socketio
    from app.db import SessionLocal
    from app import models
    from sqlalchemy import func
    latencies, route_latencies, statuses, failures = defaultdict(list), defaultdict(list), defaultdict(Counter), []
    expected_rejections=Counter()
    sockets, socket_events = [], Counter()
    stop = asyncio.Event()
    max_leases = 0
    max_client_loop_lag = 0.0

    async def client_loop_probe():
        nonlocal max_client_loop_lag
        while not stop.is_set():
            before = time.monotonic()
            await asyncio.sleep(.1)
            max_client_loop_lag = max(max_client_loop_lag, time.monotonic()-before-.1)

    async def request(client, kind, actor, method, path, **kwargs):
        before = time.monotonic()
        route=re.sub(r'/(?:[0-9a-f]{24}|[0-9a-f]{32}\.mp4)(?=/|$)','/:id',path.split('?',1)[0])
        diagnostic={'method':method,'route':route,'at_seconds':round(before-started,3)}
        try:
            # Distinct virtual users share bounded small pools, not one giant
            # pool whose bookkeeping can stall the generator's socket heartbeats.
            transport = clients[int(actor['id'][:8],16) % len(clients)]
            r = await transport.request(method, path, headers=actor['headers'], **kwargs)
            statuses[kind][str(r.status_code)] += 1
            try:error=r.json().get('error',{}) if r.status_code>=400 else {}
            except (ValueError,AttributeError):error={}
            if not isinstance(error,dict):error={}
            code=error.get('code')
            if not isinstance(code,str) or not re.fullmatch('[A-Z_]{1,64}',code):code=None
            if not response_allowed(kind,r.status_code,error):
                failures.append({'kind':kind, 'status':r.status_code,'code':code,**diagnostic})
            elif r.status_code>=400:
                expected_rejections[code]+=1
            return r
        except httpx.HTTPError as error:
            statuses[kind][type(error).__name__] += 1
            failures.append({'kind':kind, 'error':type(error).__name__,**diagnostic})
        finally:
            elapsed=(time.monotonic()-before)*1000
            latencies[kind].append(elapsed)
            route_latencies[method+' '+route].append(elapsed)

    async with AsyncExitStack() as stack:
        clients = [await stack.enter_async_context(httpx.AsyncClient(base_url=origin,timeout=20,
            limits=httpx.Limits(max_connections=35,max_keepalive_connections=25,keepalive_expiry=3)))
            for _ in range(10)]
        client = clients[0]
        # Actual sockets, not HTTP probes. Stagger startup to avoid an artificial SYN flood.
        async def connect(index, actor):
            await asyncio.sleep(index * .02)
            connection = socketio.AsyncClient(reconnection=False, logger=False, engineio_logger=False)
            @connection.event
            async def disconnect(reason):
                if not stop.is_set():
                    socket_events['unplanned_disconnect:'+str(reason)] += 1
            @connection.on('dataChanged')
            async def event(data):
                if 'capacity_actor' in data:
                    socket_events['dataChanged'] += 1
                    if data.get('capacity_actor') != actor['id']:socket_events['wrong_actor'] += 1
                else:socket_events['outbox_resync_events']+=1
            try:
                token = actor['headers']['Authorization'][7:]
                await connection.connect(origin, transports=['websocket'], auth={'token':token}, wait_timeout=20)
                ack = await connection.call('joinRoom', actor['id'], timeout=10)
                if ack != {'ok':True}:
                    raise RuntimeError('Authorized room join failed')
                sockets.append(connection)
            except Exception as error:
                failures.append({'kind':'socket', 'error':type(error).__name__})
                await connection.disconnect()
        await asyncio.gather(*(connect(i,a) for i,a in enumerate(actors)))
        publisher = socketio.AsyncRedisManager(os.environ['REDIS_URL'], channel='naivisense-events', write_only=True)
        try:
            for actor in actors:
                await publisher.emit('dataChanged', {'capacity_actor':actor['id']}, room='user:'+actor['id'])
            for _ in range(100):
                if socket_events['dataChanged'] >= len(actors):break
                await asyncio.sleep(.1)
        finally:
            if publisher.redis is not None:await publisher.redis.aclose()
        started = time.monotonic()

        async def virtual(index, actor):
            await asyncio.sleep(index*interval/len(actors))
            turn = 0
            draft_version = 'none'
            while time.monotonic()-started < duration:
                target = time.monotonic()+interval
                action=virtual_action(actor['role'],turn)
                if action=='restore_draft':
                    restored = await request(client,'read',actor,'GET',f"/api/v1/sessions/{actor['session']}/note-draft")
                    if restored is not None and restored.is_success:
                        draft_version = restored.json()['draft_version']
                elif action=='write':
                    saved = await request(client,'write',actor,'PUT',f"/api/v1/sessions/{actor['session']}/note-draft", json={'notes':'Capacity synthetic draft','attention_score':None,'expected_draft_version':draft_version})
                    if saved is not None and saved.is_success:
                        draft_version = saved.json()['draft_version']
                else:
                    paths = [f"/api/v1/children/{actor['child']}", f"/api/v1/sessions?childId={actor['child']}&limit=20", '/api/v1/notifications?limit=20',
                             f"/api/v1/home-plans/active?childId={actor['child']}", f"/api/v1/diet-plans/active?childId={actor['child']}"]
                    await request(client,'read',actor,'GET',paths[turn % len(paths)])
                turn += 1
                await asyncio.sleep(max(0,target-time.monotonic()))

        async def uploads():
            video = b'\x00\x00\x00\x18ftypmp42' + bytes(5*1024*1024-12)
            index = 0
            while not stop.is_set():
                actor = actors[index % len(actors)]
                response=await request(client,'upload',actor,'POST','/api/v1/videos', data={'title':'Capacity test video','child_id':actor['child']}, files={'video':('capacity.mp4',video,'video/mp4')})
                if response is not None and response.status_code==200:
                    media=await request(client,'media_download',actor,'GET',response.json()['url'])
                    if media is not None and media.status_code==200 and hashlib.sha256(media.content).digest()!=hashlib.sha256(video).digest():
                        failures.append({'kind':'media_download','error':'checksum_mismatch'})
                index += 1
                try: await asyncio.wait_for(stop.wait(),timeout=10)
                except asyncio.TimeoutError: pass

        async def ai():
            clinical = [a for a in actors if a['role']=='therapist']
            # Small deliberate bursts exercise the shared 2-slot lease and overload response.
            while not stop.is_set():
                await asyncio.gather(*(request(client,'ai',a,'POST','/api/v1/ai/chat',json={'child_name':a['child_name'], 'message':'Summarize the supplied test records.'}) for a in clinical[:8]))
                try: await asyncio.wait_for(stop.wait(),timeout=30)
                except asyncio.TimeoutError: pass

        async def leases():
            nonlocal max_leases
            while not stop.is_set():
                def count():
                    with SessionLocal() as db:
                        return db.query(func.count(models.AiLease.slot)).filter(models.AiLease.expires_at>datetime.now(timezone.utc)).scalar()
                max_leases = max(max_leases, await asyncio.to_thread(count))
                try: await asyncio.wait_for(stop.wait(),timeout=.25)
                except asyncio.TimeoutError: pass

        tasks = [asyncio.create_task(fn()) for fn in (uploads,ai,leases,client_loop_probe)]
        try:
            await asyncio.gather(*(virtual(i,a) for i,a in enumerate(actors)))
        finally:
            stop.set()
            await asyncio.gather(*tasks)
        remaining_sockets = sum(c.connected for c in sockets)
        await asyncio.gather(*(c.disconnect() for c in sockets))
        ready = await client.get('/ready')
    result = {'virtual_users':len(actors),'workers':2,'centres':5,'duration_seconds':round(time.monotonic()-started,1),
              'interval_seconds':interval,'socket_connected':len(sockets),'socket_remaining':remaining_sockets,
              'socket_events':dict(socket_events),'max_provider_leases':max_leases,'ready_after':ready.status_code,
              'requests':{kind:{**summary(values),'statuses':dict(statuses[kind])} for kind,values in latencies.items()},
              'routes':{route:summary(values) for route,values in route_latencies.items()},
              'runner':{'platform':platform.platform(),'logical_cpus':os.cpu_count()},
              'max_client_event_loop_lag_ms':round(max_client_loop_lag*1000,1),
              'generator_http_pools':10,
              'generator_total_http_connection_limit':350,
              'expected_ai_rejections':dict(expected_rejections),
              'unexpected_failures':len(failures),'failure_samples':failures[:20],
              'ai_provider':'delayed local simulation; actual Gemini latency/cost/quality not tested',
              'scope':'Localhost CI PostgreSQL/Redis, synthetic records; not the live host or a physical phone.'}
    attempts=sum(sum(counts.values()) for counts in statuses.values())
    successful=sum(count for counts in statuses.values() for status,count in counts.items() if status.isdigit() and 200<=int(status)<300)
    rejected=sum(count for counts in statuses.values() for status,count in counts.items() if status.isdigit() and int(status)>=400)
    result['throughput']={'model':'closed-loop; actual attempts, not an open-loop offered-load guarantee',
        'attempted':attempts,'successful':successful,'http_rejected':rejected,
        'transport_failures':attempts-successful-rejected,
        'attempted_rps':round(attempts/result['duration_seconds'],2),
        'successful_rps':round(successful/result['duration_seconds'],2)}
    result['background_delivery_enabled']=True
    return result


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--users',type=int,default=250,choices=[50,250,1000])
    parser.add_argument('--duration',type=int,default=600)
    parser.add_argument('--interval',type=float,default=6)
    parser.add_argument('--output',type=Path,required=True)
    args = parser.parse_args(argv)
    validate_environment()
    source_start = source_identity()
    if not 30 <= args.duration <= 1800 or not 1 <= args.interval <= 30:
        parser.error('Duration must be 30–1800 seconds and interval 1–30 seconds')
    os.environ.update(NAIVISENSE_CAPACITY_TEST='true',ENVIRONMENT='development',PUBLIC_TEST_MODE='false',AUTO_CREATE_SCHEMA='false',JOBS_ENABLED='true',SERVE_FRONTEND='false',API_WORKERS='2')
    sys.path.insert(0,str(ROOT/'backend'))
    actors = seed(args.users)
    with tempfile.TemporaryDirectory(prefix='naivisense-capacity-') as folder:
        os.environ.update(UPLOAD_DIR=str(Path(folder)/'uploads'),LOG_DIR=str(Path(folder)/'logs'))
        # Settings must be instantiated after these paths, including in the parent process.
        from app.config import get_settings
        get_settings.cache_clear()
        with socket.socket() as listener:
            listener.bind(('127.0.0.1',0)); port=listener.getsockname()[1]
        origin=f'http://127.0.0.1:{port}'
        env=os.environ.copy();env['PYTHONPATH']=os.pathsep.join([str(ROOT/'backend'),str(ROOT/'tools')])
        with (Path(folder)/'server.log').open('w') as log:
            server=subprocess.Popen([sys.executable,'-m','uvicorn','capacity_asgi:asgi_app','--host','127.0.0.1','--port',str(port),'--workers','2','--no-access-log'],cwd=ROOT,env=env,stdout=log,stderr=log,start_new_session=os.name!='nt')
            try:
                for _ in range(100):
                    try:
                        if httpx.get(origin+'/ready',timeout=2).status_code==200:break
                    except httpx.HTTPError:pass
                    time.sleep(.2)
                else:raise RuntimeError('Isolated capacity server did not become ready')
                result=asyncio.run(workload(origin,actors,args.duration,args.interval))
            finally:
                stop_owned_server(server)
                args.output.parent.mkdir(parents=True,exist_ok=True)
                diagnostic=(Path(folder)/'server.log').read_text(errors='replace')[-65536:]
                diagnostic=re.sub(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+','[REDACTED-TOKEN]',diagnostic)
                diagnostic=re.sub(r'postgresql(?:\+psycopg)?://[^\s]+','[REDACTED-DB-URL]',diagnostic)
                args.output.with_suffix('.server.log').write_text(diagnostic)
        result.update(commit=os.environ.get('GITHUB_SHA'),recorded_at=datetime.now(timezone.utc).isoformat(),
                      source_sha256=source_start,source_unchanged_during_run=source_start==source_identity())
        result['passed']=(result['unexpected_failures']==0 and result['socket_connected']==args.users and result['socket_remaining']==args.users
                          and result['socket_events'].get('dataChanged',0)>=args.users and result['socket_events'].get('wrong_actor',0)==0
                          and result['socket_events'].get('outbox_resync_events',0)>0
                          and result['max_client_event_loop_lag_ms']<=1000
                          and result['ready_after']==200 and 0<result['max_provider_leases']<=2
                          and result['requests'].get('ai',{}).get('statuses',{}).get('200',0)>0
                          and all(result['requests'].get(kind,{}).get('p95_ms',float('inf'))<=2000 for kind in ('read','write')))
        args.output.parent.mkdir(parents=True,exist_ok=True)
        args.output.write_text(json.dumps(result,indent=2)+'\n')
        print(json.dumps({k:v for k,v in result.items() if k not in {'source_sha256','routes'}},indent=2))
        if not result['passed']:raise SystemExit(1)


if __name__=='__main__':main()
