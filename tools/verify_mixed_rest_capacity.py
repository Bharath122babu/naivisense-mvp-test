"""Short, isolated PostgreSQL/Redis REST probe; never runs on a real database.

250 virtual clients share three synthetic families and make one request every
six seconds. This is a measured workload, not a production capacity guarantee.
No uploads, external AI, Calendar, email, or real care records are involved.
"""
from __future__ import annotations
import asyncio
from collections import Counter
from datetime import datetime, timedelta, timezone
import itertools
import json
import os
from pathlib import Path
import resource
import subprocess
import sys
import time
import httpx
from sqlalchemy.engine import make_url


async def exercise(origin, families, session_ids):
    latencies, statuses = [], Counter()
    started = time.monotonic()
    async with httpx.AsyncClient(base_url=origin, timeout=15,
            limits=httpx.Limits(max_connections=250, max_keepalive_connections=50)) as client:
        async def virtual(index):
            family = families[index % len(families)]
            child = family['child']['_id']
            await asyncio.sleep(index * 6 / 250)
            for turn in range(4):
                sequence = index * 4 + turn
                choice = sequence % 10
                if choice == 0:
                    method, path, headers, payload = 'PUT', f'/sessions/{session_ids[index % 3]}/note-draft', family['T'], {'notes': 'Synthetic capacity draft', 'attention_score': None}
                else:
                    method, payload = 'GET', None
                    path, headers = [('/children?limit=25', family['H']),
                        (f'/sessions?childId={child}&limit=25', family['P']),
                        ('/notifications?limit=25', family['P']),
                        ('/session-feedback/pending?limit=25', family['P']),
                        (f'/home-plans/active?childId={child}', family['P']),
                        (f'/diet-plans/active?childId={child}', family['P']),
                        ('/session-change-requests?limit=25', family['H']),
                        ('/session-follow-ups?limit=25', family['T']),
                        ('/session-feedback/summary', family['H'])][choice - 1]
                before = time.monotonic()
                try:
                    response = await client.request(method, '/api/v1' + path, headers=headers, json=payload)
                    statuses[str(response.status_code)] += 1
                except httpx.HTTPError as error:
                    statuses[type(error).__name__] += 1
                latencies.append((time.monotonic() - before) * 1000)
                target = started + index * 6 / 250 + (turn + 1) * 6
                await asyncio.sleep(max(0, target - time.monotonic()))
        await asyncio.gather(*(virtual(i) for i in range(250)))
    elapsed = time.monotonic() - started
    values = sorted(latencies)
    percentile = lambda fraction: round(values[min(len(values) - 1, int(len(values) * fraction))], 1)
    return {'virtual_clients': 250, 'synthetic_families': 3,
        'requests': len(values), 'write_percent': 10, 'request_interval_seconds': 6,
        'elapsed_seconds': round(elapsed, 1), 'requests_per_second': round(len(values) / elapsed, 1),
        'status_counts': dict(statuses), 'latency_ms': {'p50': percentile(.5), 'p95': percentile(.95), 'p99': percentile(.99), 'max': round(max(values), 1)},
        'limits': 'Short localhost REST probe, three shared families; excludes uploads, external AI, browser/phone, internet latency, soak and failover.'}


def main():
    url = os.environ.get('DATABASE_URL', '')
    parsed = make_url(url)
    if parsed.get_backend_name() != 'postgresql' or not (parsed.database or '').endswith('_test'):
        raise RuntimeError('Only an explicitly supplied disposable PostgreSQL _test database is allowed')
    if not os.environ.get('REDIS_URL'):
        raise RuntimeError('Supply disposable Redis for this probe')
    root = Path(__file__).resolve().parents[1]
    sys.path[:0] = [str(root / 'backend'), str(root / 'backend/tests')]
    origin = 'http://127.0.0.1:8021'
    output = root / '.capacity-server.log'
    with output.open('w') as log:
        server = subprocess.Popen([sys.executable, '-m', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', '8021', '--no-access-log'], cwd=root / 'backend', stdout=log, stderr=log)
        try:
            with httpx.Client(base_url=origin, timeout=15) as client:
                for _ in range(60):
                    try:
                        if client.get('/ready').status_code == 200: break
                    except httpx.HTTPError: pass
                    time.sleep(.25)
                else: raise RuntimeError('Isolated capacity server did not become ready')
                import test_backend
                test_backend._counter = itertools.count(7500)
                families = [test_backend.bootstrap(client, f'Capacity {i}') for i in range(3)]
                from app import models
                from app.db import SessionLocal
                ids = []
                for family in families:
                    child = family['child']['_id']
                    client.post('/api/v1/home-plans', headers=family['T'], json=test_backend.home_payload(child)).raise_for_status()
                    client.post('/api/v1/diet-plans', headers=family['T'], json=test_backend.diet_payload(child)).raise_for_status()
                    with SessionLocal() as db:
                        for day in range(50):
                            start = datetime.now(timezone.utc) - timedelta(days=day + 1)
                            session = models.Session(center_id=family['center']['id'], child_id=child,
                                therapist_id=family['therapist']['_id'], scheduled_at=start,
                                end_at=start + timedelta(minutes=45), type='speech', status='completed', notes={'communication_score': 6, 'homework': 'Practice'})
                            db.add(session)
                            if day == 0: db.flush(); ids.append(session.id)
                        db.commit()
            before = resource.getrusage(resource.RUSAGE_CHILDREN)
            report = asyncio.run(exercise(origin, families, ids))
            health = httpx.get(origin + '/ready', timeout=15)
            report['ready_after'] = health.status_code
        finally:
            server.terminate()
            try: server.wait(timeout=15)
            except subprocess.TimeoutExpired: server.kill(); server.wait()
    after = resource.getrusage(resource.RUSAGE_CHILDREN)
    report['server_peak_rss_mib'] = round(after.ru_maxrss / 1024, 1)
    report['server_cpu_seconds'] = round(after.ru_utime + after.ru_stime - before.ru_utime - before.ru_stime, 1)
    print(json.dumps(report, indent=2))
    if report['ready_after'] != 200 or any(k != '200' for k in report['status_counts']):
        raise SystemExit(1)


if __name__ == '__main__':
    main()
