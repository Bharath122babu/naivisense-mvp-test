"""Regressions for the implementation baseline's observed safety failures."""
from datetime import datetime, timedelta, timezone
import json
from unittest.mock import patch

import pytest

from app import models
from app.db import SessionLocal
from app.errors import AppError
from app.security import decrypt_secret, encrypt_secret
from app.services import ai_context, jobs, readiness
from test_backend import bootstrap, home_payload


@pytest.fixture
def family(client):
    return bootstrap(client, 'Execution safety')


@pytest.mark.parametrize('legacy', [False, True])
def test_replay_checks_current_assignment_and_preserves_committed_dedupe(client, family, legacy):
    path = '/api/v1/home-plans'
    body = home_payload(family['child']['_id'])
    headers = family['T'] | {'Idempotency-Key': 'revoked-plan-123'}
    first = client.post(path, headers=headers, json=body)
    assert first.status_code == 200, first.text
    with SessionLocal() as db:
        operation = db.query(models.Operation).filter_by(actor_id=family['therapist']['_id']).one()
        if legacy:
            operation.response_encrypted = encrypt_secret(json.dumps(first.json()))
        assignment = db.query(models.ChildTherapist).filter_by(child_id=family['child']['_id'], therapist_id=family['therapist']['_id']).one()
        therapy_type = assignment.therapy_type
        db.delete(assignment)
        db.commit()
    for _ in range(2):
        assert client.post(path, headers=headers, json=body).status_code == 403
    with SessionLocal() as db:
        assert db.query(models.HomePlan).filter_by(child_id=family['child']['_id']).count() == 1
        assert db.query(models.Operation).filter_by(actor_id=family['therapist']['_id']).one().status == 'done'
        db.add(models.ChildTherapist(child_id=family['child']['_id'], therapist_id=family['therapist']['_id'], therapy_type=therapy_type))
        db.commit()
    restored = client.post(path, headers=headers, json=body)
    assert restored.status_code == 200 and restored.json() == first.json()


def test_replay_does_not_disclose_changed_or_deleted_resource(client, family):
    body = home_payload(family['child']['_id'])
    headers = family['T'] | {'Idempotency-Key': 'changed-plan-123'}
    first = client.post('/api/v1/home-plans', headers=headers, json=body)
    assert first.status_code == 200
    with SessionLocal() as db:
        db.get(models.HomePlan, first.json()['_id']).title = 'Changed plan'
        db.commit()
    result = client.post('/api/v1/home-plans', headers=headers, json=body)
    assert result.status_code == 403 and 'Changed plan' not in result.text


def session_notice(client, family):
    response = client.post('/api/v1/sessions', headers=family['T'], json={
        'child_id': family['child']['_id'], 'scheduled_at': '2036-04-01T10:00:00Z',
        'duration_min': 45, 'type': 'speech', 'mode': 'offline'})
    assert response.status_code == 201, response.text
    with SessionLocal() as db:
        row = db.query(models.Job).filter_by(kind='email').filter(models.Job.dedupe_key.like('scheduled:' + response.json()['_id'] + ':%')).one()
        return json.loads(decrypt_secret(row.payload_encrypted))


@pytest.mark.parametrize('change', ['guardian', 'email', 'deleted', 'session'])
def test_session_email_revalidates_current_resource_and_recipient(client, family, change):
    payload = session_notice(client, family)
    with patch('app.services.mail.send_center_email', return_value=True) as sender:
        jobs._sync_dispatch('email', payload)
        assert sender.call_count == 1
        sender.reset_mock()
        with SessionLocal() as db:
            parent = db.get(models.User, family['parent']['_id'])
            if change == 'guardian':
                replacement = bootstrap(client, 'Other notice guardian')
                # A foreign-centre identity must never be used even by corrupt data.
                db.get(models.Child, family['child']['_id']).parent_id = replacement['parent']['_id']
            elif change == 'email':
                parent.email = 'replacement@example.test'
            elif change == 'deleted':
                parent.deleted_at = datetime.now(timezone.utc)
            else:
                db.get(models.Session, payload['session_id']).status = 'cancelled'
            db.commit()
        jobs._sync_dispatch('email', payload)
        assert not sender.called


def test_unscoped_legacy_email_is_suppressed(client):
    with patch('app.services.mail.send_center_email') as sender:
        jobs._sync_dispatch('email', {'center_id': 'a' * 24, 'to': 'old@example.test', 'subject': 'old', 'body': 'private'})
        sender.assert_not_called()


def test_calendar_metadata_does_not_suppress_a_current_session_notice(client,family):
    payload=session_notice(client,family)
    with SessionLocal() as db:
        db.get(models.Session,payload['session_id']).calendar_sync_status='synced';db.commit()
    with patch('app.services.mail.send_center_email',return_value=True) as sender:
        jobs._sync_dispatch('email',payload)
        assert sender.call_count==1


def test_ai_required_facts_survive_every_bound_and_chat_path(client, family):
    facts = {'allergies': ['restriction ' + str(i) for i in range(47)],
             'dietary_restrictions': 'complete restriction ' * 150,
             'medications': {'details': ['record ' + str(i) for i in range(45)]}}
    with SessionLocal() as db:
        child = db.get(models.Child, family['child']['_id'])
        child.medical = facts
        db.commit()
        actor = db.get(models.User, family['therapist']['_id'])
        for context in (ai_context.ai_child_context(db, actor, child, 'diet'), ai_context.chat_child_context(db, actor, child)):
            assert context['allergies'] == facts['allergies']
            assert context['dietary_restrictions'] == facts['dietary_restrictions']
            assert context['medical_history']['medications'] == facts['medications']


def test_ai_oversized_required_block_rejects_before_provider():
    with pytest.raises(AppError) as error:
        ai_context.bounded_context({'medical_history': {'allergies': ['required ' * 1000] * 50}})
    assert error.value.code == 'AI_CONTEXT_TOO_LARGE'
    context = ai_context.bounded_context({'safety': 'Required ' * 400, 'optional': ['note ' * 400] * 80})
    assert context['safety'] == 'Required ' * 400
    assert context['context_omissions'] and len(json.dumps(context, ensure_ascii=False)) <= ai_context.CONTEXT_LIMIT


def test_unresolved_failed_jobs_do_not_age_out_of_alerts_or_cleanup(client):
    old = datetime.now(timezone.utc) - timedelta(days=40)
    with SessionLocal() as db:
        row = models.Job(kind='email', dedupe_key='old-unresolved-execution', payload_encrypted=encrypt_secret('{}'),
                         status='failed', attempts=5, available_at=old, created_at=old, updated_at=old)
        db.add(row)
        db.commit()
        ident = row.id
    assert readiness.failed_jobs() >= 1
    jobs.cleanup()
    with SessionLocal() as db:
        assert db.get(models.Job, ident).status == 'failed'
        # Leave other tests' unresolved failures intact.
        db.delete(db.get(models.Job, ident))
        db.commit()
