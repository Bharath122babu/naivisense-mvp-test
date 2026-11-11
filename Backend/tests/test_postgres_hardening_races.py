"""Prove new care locks against real concurrent PostgreSQL transactions."""
import pytest

from app import models
from app.db import SessionLocal, engine
from app.services import recurrence
from test_backend import bootstrap
from test_care_production_fixes import home, endpoint
from test_postgres_concurrency import concurrently
from test_recurring_production_fixes import routine, reserve
from dataclasses import replace
from app.config import get_settings

pytestmark=pytest.mark.skipif(engine.dialect.name!='postgresql',reason='Requires real PostgreSQL row locks')


def test_concurrent_recurrence_creates_one_next_booking(client,monkeypatch):
    family=bootstrap(client,'PG routine repair')
    monkeypatch.setattr(recurrence,'get_settings',lambda:replace(get_settings(),auto_schedule_recurring_sessions=True))
    routine(family)
    results=concurrently(lambda:reserve(family))
    assert sorted(r['assignments'][0]['status'] for r in results)==['existing','scheduled']
    with SessionLocal() as db:
        assert db.query(models.Session).filter_by(child_id=family['child']['_id']).count()==1


def test_review_racing_undo_never_leaves_approved_missing_log(client):
    family=bootstrap(client,'PG review undo')
    plan=home(client,family)
    created=client.post(endpoint(plan),headers=family['P'])
    assert created.status_code==200,created.text
    ident=created.json()['log']['_id']
    from concurrent.futures import ThreadPoolExecutor
    from threading import Barrier
    gate=Barrier(2)
    def review():
        gate.wait(timeout=10)
        return client.post('/api/v1/verification/'+ident,headers=family['T'],json={'status':'approved'})
    def undo():
        gate.wait(timeout=10)
        return client.delete(endpoint(plan),headers=family['P'])
    with ThreadPoolExecutor(max_workers=2) as pool:
        a=pool.submit(review);b=pool.submit(undo)
        reviewed,undone=a.result(),b.result()
    with SessionLocal() as db:
        log=db.get(models.HomeTaskLog,ident)
        verification=db.query(models.Verification).filter_by(log_id=ident).first()
        if reviewed.status_code==200:
            assert undone.status_code==409 and log.status=='approved' and verification.status=='approved'
        else:
            assert reviewed.status_code==404 and undone.status_code==204
            assert log is None and verification is None
