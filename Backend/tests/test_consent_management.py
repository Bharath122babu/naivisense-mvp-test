"""Comprehensive tests for NaiviSense Digital Parent Consent & Permission Management System."""
from datetime import datetime, timezone
import pytest
from app import models
from app.db import SessionLocal
from app.errors import AppError
from test_backend import bootstrap


def test_policies_seeding_and_retrieval(client):
    x = bootstrap(client, 'ConsentTest1')
    res = client.get('/api/v1/consent/policies', headers=x['H'])
    assert res.status_code == 200, res.text
    policies = res.json()
    assert len(policies) >= 6
    categories = {p['category'] for p in policies}
    assert 'clinical_service' in categories
    assert 'data_processing' in categories
    assert 'photo_video' in categories
    assert 'ai_processing' in categories
    assert 'communications' in categories
    assert 'data_sharing' in categories


def test_child_consent_overview_and_grant(client):
    x = bootstrap(client, 'ConsentTest2')
    child_id = x['child']['_id']
    parent_headers = x['P']

    # 1. Fetch child consent overview
    res = client.get(f'/api/v1/consent/children/{child_id}', headers=parent_headers)
    assert res.status_code == 200, res.text
    overview = res.json()
    assert overview['child_id'] == child_id
    assert overview['guardian_status'] == 'verified'
    assert len(overview['permissions']) >= 6

    # 2. Grant optional photo_video consent
    grant_res = client.post(
        f'/api/v1/consent/children/{child_id}/grant',
        headers=parent_headers,
        json={
            'category': 'photo_video',
            'policy_version': 'v1.0',
            'method': 'digital_app_auth',
            'evidence': {'device': 'test_agent'},
        },
    )
    assert grant_res.status_code == 200, grant_res.text
    granted_data = grant_res.json()
    assert granted_data['status'] == 'granted'
    assert granted_data['category'] == 'photo_video'
    assert granted_data['granted_at'] is not None

    # 3. Verify in database and immutable ConsentEvent
    with SessionLocal() as db:
        consent_record = (
            db.query(models.ChildConsent).filter_by(child_id=child_id, category='photo_video').first()
        )
        assert consent_record is not None
        assert consent_record.status == 'granted'

        event = (
            db.query(models.ConsentEvent)
            .filter_by(child_id=child_id, purpose='photo_video')
            .order_by(models.ConsentEvent.recorded_at.desc())
            .first()
        )
        assert event is not None
        assert event.decision == 'granted'


def test_decline_and_required_consent_guard(client):
    x = bootstrap(client, 'ConsentTest3')
    child_id = x['child']['_id']
    parent_headers = x['P']

    # 1. Decline optional communications consent
    res_decline = client.post(
        f'/api/v1/consent/children/{child_id}/decline',
        headers=parent_headers,
        json={'category': 'communications', 'policy_version': 'v1.0'},
    )
    assert res_decline.status_code == 200, res_decline.text
    assert res_decline.json()['status'] == 'declined'

    # 2. Attempting to decline required clinical_service consent must fail
    res_fail = client.post(
        f'/api/v1/consent/children/{child_id}/decline',
        headers=parent_headers,
        json={'category': 'clinical_service', 'policy_version': 'v1.0'},
    )
    assert res_fail.status_code == 422, res_fail.text
    assert res_fail.json()['error']['code'] == 'REQUIRED_CONSENT_MANDATORY'


def test_consent_withdrawal_and_media_enforcement(client):
    x = bootstrap(client, 'ConsentTest4')
    child_id = x['child']['_id']
    parent_headers = x['P']

    # 1. Grant photo_video consent
    client.post(
        f'/api/v1/consent/children/{child_id}/grant',
        headers=parent_headers,
        json={'category': 'photo_video', 'policy_version': 'v1.0'},
    )

    # 2. Withdraw photo_video consent with reason
    withdraw_res = client.post(
        f'/api/v1/consent/children/{child_id}/withdraw',
        headers=parent_headers,
        json={
            'category': 'photo_video',
            'reason': 'Family requested suspension of therapy video recordings',
        },
    )
    assert withdraw_res.status_code == 200, withdraw_res.text
    assert withdraw_res.json()['status'] == 'withdrawn'
    assert withdraw_res.json()['revocation_reason'] == 'Family requested suspension of therapy video recordings'

    # 3. Attempting to upload video for this child must now be blocked
    mp4 = b'\x00\x00\x00\x18ftypmp42' + b'0' * 64
    upload_res = client.post(
        '/api/v1/videos',
        headers=parent_headers,
        data={'title': 'Clinical observation', 'child_id': child_id, 'visibility': 'parent_visible'},
        files={'video': ('sample.mp4', mp4, 'video/mp4')},
    )
    assert upload_res.status_code == 403, upload_res.text
    assert upload_res.json()['error']['code'] == 'MEDIA_CONSENT_REQUIRED'


def test_guardian_verification_and_dispute_workflow(client):
    x = bootstrap(client, 'ConsentTest5')
    child_id = x['child']['_id']
    parent_headers = x['P']
    head_headers = x['H']
    parent_id = x['parent']['_id']

    # 1. Check initial guardianship
    status_res = client.get(f'/api/v1/consent/children/{child_id}/guardianship', headers=parent_headers)
    assert status_res.status_code == 200, status_res.text
    assert status_res.json()['verification_status'] == 'verified'

    # 2. File dispute
    dispute_res = client.post(
        f'/api/v1/consent/children/{child_id}/guardianship/dispute',
        headers=head_headers,
        json={'dispute_reason': 'Conflicting legal custody order submitted by co-parent'},
    )
    assert dispute_res.status_code == 200, dispute_res.text
    assert dispute_res.json()['verification_status'] == 'disputed'

    # 3. Disputed guardian cannot grant consent
    blocked_grant = client.post(
        f'/api/v1/consent/children/{child_id}/grant',
        headers=parent_headers,
        json={'category': 'photo_video', 'policy_version': 'v1.0'},
    )
    assert blocked_grant.status_code == 403
    assert blocked_grant.json()['error']['code'] == 'GUARDIANSHIP_DISPUTED'

    # 4. Centre Head resolves dispute
    resolve_res = client.post(
        f'/api/v1/consent/children/{child_id}/guardianship/resolve',
        headers=head_headers,
        json={'guardian_id': parent_id, 'status': 'verified', 'notes': 'Court order verified by center head'},
    )
    assert resolve_res.status_code == 200, resolve_res.text
    assert resolve_res.json()['verification_status'] == 'verified'

    # 5. Parent can now grant consent
    success_grant = client.post(
        f'/api/v1/consent/children/{child_id}/grant',
        headers=parent_headers,
        json={'category': 'photo_video', 'policy_version': 'v1.0'},
    )
    assert success_grant.status_code == 200
    assert success_grant.json()['status'] == 'granted'
