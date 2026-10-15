"""Run on a migrated disposable PostgreSQL DB, never emulate row locks in SQLite."""
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from datetime import datetime, timezone
import pytest
from app.db import SessionLocal, engine
from app import models
from app.services import jobs
from test_backend import bootstrap, register_center, home_payload
from test_reliability import session_body
from test_account_access import admin,pending_centre,token_from

pytestmark=pytest.mark.skipif(engine.dialect.name!='postgresql',reason='Requires real PostgreSQL row locking (postgres-business CI)')

def concurrently(action,n=2):
    gate=Barrier(n)
    def run():gate.wait(timeout=10);return action()
    with ThreadPoolExecutor(max_workers=n) as executor:return list(executor.map(lambda _:run(),range(n)))

def test_overlapping_booking_has_one_winner(client):
    family=bootstrap(client,'PGBooking')
    responses=concurrently(lambda:client.post('/api/v1/sessions',headers=family['T'],json=session_body(family)))
    assert sorted(r.status_code for r in responses)==[201,409]
    with SessionLocal() as db:assert db.query(models.Session).filter_by(child_id=family['child']['_id']).count()==1

def test_refresh_rotation_is_single_use_under_race(client):
    center=register_center(client,'PGRefresh')
    responses=concurrently(lambda:client.post('/api/v1/auth/refresh',json={'refresh_token':center['refresh']}))
    assert sorted(r.status_code for r in responses)==[200,401]

def test_same_draft_approval_is_repeat_safe_under_race(client):
    family=bootstrap(client,'PGApproval')
    with SessionLocal() as db:
        draft=models.AiDraft(center_id=family['center']['id'],child_id=family['child']['_id'],generated_by=family['therapist']['_id'],type='home_plan',structured_content=home_payload(family['child']['_id']))
        db.add(draft);db.commit();ident=draft.id
    responses=concurrently(lambda:client.post('/api/v1/home-plans/drafts/'+ident+'/approve',headers=family['T']))
    assert [r.status_code for r in responses]==[200,200],[r.text for r in responses]
    assert responses[0].json()==responses[1].json()
    with SessionLocal() as db:
        assert db.query(models.HomePlan).filter_by(draft_id=ident).count()==1
        assert db.query(models.HomePlan).filter_by(child_id=family['child']['_id'],is_active=True).count()==1

def test_concurrent_repeat_submission_only_creates_one_payment(client):
    family=bootstrap(client,'PGReplay')
    headers=family['P']|{'Idempotency-Key':'pg-replay-race'}
    body={'amount_paise':500,'child_id':family['child']['_id']}
    responses=concurrently(lambda:client.post('/api/v1/payments',headers=headers,json=body))
    assert all(r.status_code in {200,409} for r in responses)
    replay=client.post('/api/v1/payments',headers=headers,json=body)
    assert replay.status_code==200
    with SessionLocal() as db:assert db.query(models.Payment).filter_by(child_id=family['child']['_id']).count()==1

def test_workers_cannot_claim_same_job_concurrently(client):
    with SessionLocal() as db:
        jobs.enqueue(db,'email',{'center_id':'synthetic'},'postgres-job-race');db.commit()
        ident=db.query(models.Job.id).filter_by(dedupe_key='postgres-job-race').scalar()
    claims=concurrently(lambda:jobs.claim(ident),n=4)
    winners=[x for x in claims if x]
    assert len(winners)==1
    jobs.finish(winners[0])

def test_invitation_activation_has_one_winner(client):
    family=bootstrap(client,'PGInvitation')
    from test_backend import _counter
    n=next(_counter)
    invitation=client.post('/api/v1/users/parents',headers=family['H'],json={'name':'PG invited','phone':f'+91988500{n:04d}'}).json()
    responses=concurrently(lambda:client.post('/api/v1/auth/accept-invite',json={'token':token_from(invitation['invite_url']),'password':'mychosenpass123'}))
    assert sorted(r.status_code for r in responses)==[200,400],[r.text for r in responses]
    with SessionLocal() as db:assert db.query(models.RefreshSession).filter_by(user_id=invitation['_id'],revoked_at=None).count()==1

def test_concurrent_city_approvals_allocate_unique_codes(client,admin):
    first,_=pending_centre(client);second,_=pending_centre(client)
    ids=iter([first['user']['_id'],second['user']['_id']])
    responses=concurrently(lambda:client.post('/api/v1/admin/centres/'+next(ids)+'/approve',headers=admin))
    assert all(r.status_code==200 for r in responses),[r.text for r in responses]
    assert len({r.json()['centre_code'] for r in responses})==2

def test_parent_feedback_race_creates_one_review(client):
    from test_session_workflows import session
    family=bootstrap(client,'PG feedback race');sid=session(family)
    results=concurrently(lambda:client.post(f'/api/v1/sessions/{sid}/feedback',headers=family['P'],json={'rating':4,'comment':'Clear guidance'}))
    assert [r.status_code for r in results]==[200,200],[r.text for r in results]
    with SessionLocal() as db:assert db.query(models.SessionFeedback).filter_by(session_id=sid).count()==1

def test_parent_change_request_race_has_one_pending_request(client):
    from test_session_workflows import session
    family=bootstrap(client,'PG request race');sid=session(family,'scheduled',True)
    results=concurrently(lambda:client.post(f'/api/v1/sessions/{sid}/change-requests',headers=family['P'],json={'kind':'cancel','reason':'Unavailable'}))
    assert sorted(r.status_code for r in results)==[200,409],[r.text for r in results]
    with SessionLocal() as db:assert db.query(models.SessionChangeRequest).filter_by(session_id=sid,status='pending').count()==1
