"""Tests for Clinical Audit Trail, Record Version History, Immutability, and Restoration."""
from datetime import datetime, timezone
import pytest
from app import models
from app.db import SessionLocal
from app.errors import AppError
from app.services.audit import record_audit, query_audit_logs, redact_sensitive
from app.services.clinical_history import (
    get_entity_revisions,
    get_revision_diff,
    restore_revision,
)
from tests.test_backend import bootstrap


def test_redact_sensitive_strips_credentials():
    payload = {
        'username': 'therapist1',
        'password': 'super-secret-password',
        'token': 'jwt.token.here',
        'bearer': 'header_bearer_token',
        'notes': 'Normal clinical note',
        'nested': {
            'refresh_token': 'secret_refresh',
            'status': 'active',
        },
    }
    cleaned = redact_sensitive(payload)
    assert cleaned['username'] == 'therapist1'
    assert cleaned['password'] == '[REDACTED]'
    assert cleaned['token'] == '[REDACTED]'
    assert cleaned['bearer'] == '[REDACTED]'
    assert cleaned['notes'] == 'Normal clinical note'
    assert cleaned['nested']['refresh_token'] == '[REDACTED]'
    assert cleaned['nested']['status'] == 'active'


def test_immutability_prevents_update_or_delete_of_audit_records(client):
    with SessionLocal() as db:
        ev = models.AuditEvent(
            actor_id='test-actor',
            center_id='test-center',
            action='test.action',
            target_id='test-target',
            details={'test': True},
        )
        db.add(ev)
        db.commit()
        ev_id = ev.id

    with SessionLocal() as db:
        record = db.get(models.AuditEvent, ev_id)
        assert record is not None
        record.action = 'modified.action'
        with pytest.raises(AppError) as exc_info:
            db.commit()
        assert exc_info.value.status_code == 403
        assert exc_info.value.code == 'IMMUTABLE_RECORD'
        db.rollback()

    with SessionLocal() as db:
        record = db.get(models.AuditEvent, ev_id)
        assert record is not None
        db.delete(record)
        with pytest.raises(AppError) as exc_info:
            db.commit()
        assert exc_info.value.status_code == 403
        assert exc_info.value.code == 'IMMUTABLE_RECORD'
        db.rollback()


def test_clinical_revision_creation_and_version_tracking(client):
    x = bootstrap(client, 'AuditTest1')
    head_headers = x['H']
    head_id = x['center']['id']

    # 1. Create a child
    res = client.post(
        '/api/v1/children',
        headers=head_headers,
        json={
            'name': 'Audit Baby',
            'dob': '2021-05-10T00:00:00Z',
            'gender': 'boy',
            'diagnosis': ['asd'],
            'severity': 'moderate',
            'parent_id': x['parent']['_id'],
            'therapy_targets': ['speech', 'occupational'],
            'therapists': [
                {
                    'therapist_id': x['therapist']['_id'],
                    'therapy_type': 'speech',
                    'schedule': [{'enrollment_mode': 'offline', 'days': [1], 'from_time': '10:00', 'to_time': '11:00'}],
                }
            ],
        },
    )
    assert res.status_code == 201, res.text
    child_id = res.json()['_id']

    # 2. Check that a ClinicalRevision was created for child creation
    with SessionLocal() as db:
        head_user = db.get(models.User, head_id)
        revisions = get_entity_revisions(db, head_user, 'children', child_id)
        assert len(revisions) >= 1
        operations = [r['operation'] for r in revisions]
        assert 'create' in operations
        initial = next(r for r in reversed(revisions) if r['operation'] == 'create')
        assert initial['resource_id'] == child_id
        assert initial['record_snapshot']['name'] == 'Audit Baby'

    # 3. Update the child record (name and severity)
    res_patch = client.patch(
        f'/api/v1/children/{child_id}',
        headers=head_headers,
        json={'name': 'Audit Child Updated', 'severity': 'mild'},
    )
    assert res_patch.status_code == 200, res_patch.text

    # 4. Check that a revision was generated capturing changes
    with SessionLocal() as db:
        head_user = db.get(models.User, head_id)
        revisions = get_entity_revisions(db, head_user, 'children', child_id)
        assert len(revisions) >= 2
        latest = revisions[0]
        assert latest['operation'] == 'update'
        assert 'name' in latest['changed_fields']
        assert 'severity' in latest['changed_fields']
        assert latest['record_snapshot']['name'] == 'Audit Child Updated'

        # 5. Check version diff API
        v_older = initial['id']
        v_newer = latest['id']
        diff = get_revision_diff(db, head_user, 'children', child_id, v_older, v_newer)
        assert 'name' in diff['diff']
        assert diff['diff']['name']['before'] == 'Audit Baby'
        assert diff['diff']['name']['after'] == 'Audit Child Updated'

        # 6. Test restoration to prior revision
        restore_result = restore_revision(
            db, head_user, 'children', child_id, v_older, reason='Correction of accidental edit'
        )
        assert restore_result['success'] is True
        assert 'name' in restore_result['restored_fields']

    # Verify that child name is restored in live database
    child_get = client.get(f'/api/v1/children/{child_id}', headers=head_headers)
    assert child_get.status_code == 200
    assert child_get.json()['name'] == 'Audit Baby'


def test_audit_logs_rbac_and_isolation(client):
    x = bootstrap(client, 'AuditRbac1')
    y = bootstrap(client, 'AuditRbac2')

    # Parent cannot access audit logs (403)
    p_res = client.get('/api/v1/audit/logs', headers=x['P'])
    assert p_res.status_code == 403

    # Parent cannot access clinical history (403)
    p_hist = client.get(f"/api/v1/audit/history/children/{x['child']['_id']}", headers=x['P'])
    assert p_hist.status_code == 403

    # Centre Head can access audit logs for their own centre
    head_res = client.get('/api/v1/audit/logs', headers=x['H'])
    assert head_res.status_code == 200
    logs = head_res.json()
    assert isinstance(logs, list)

    # Centre B cannot see Centre A's audit logs
    head_b_res = client.get('/api/v1/audit/logs', headers=y['H'])
    assert head_b_res.status_code == 200
    logs_b = head_b_res.json()
    b_center_id = y['center']['id']
    for log in logs_b:
        assert log['center_id'] == b_center_id

    # Cross-centre revision history access is rejected
    cross_res = client.get(f"/api/v1/audit/history/children/{x['child']['_id']}", headers=y['H'])
    assert cross_res.status_code == 404
