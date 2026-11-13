"""Comprehensive backend tests for Step 03 Offline Drafts, Local Persistence & Synchronization."""
import pytest
from test_backend import bootstrap, auth


def test_offline_draft_save_and_retrieve_across_roles(client):
    x = bootstrap(client, 'OfflineSync1')
    child_id = x['child']['_id']
    therapist_headers = x['T']
    parent_headers = x['P']

    # 1. Therapist saves assessment draft
    assess_key = f'assessment:{child_id}:initial'
    r1 = client.put(
        f'/api/v1/form-drafts/{assess_key}',
        headers=therapist_headers,
        json={
            'content': {
                'step': 2,
                'answers': {'attention': {'item1': {'score': 3}}},
                'notes': 'Offline evaluation in progress',
            }
        },
    )
    assert r1.status_code == 200, r1.text
    assert r1.json()['saved'] is True

    # Retrieve assessment draft
    get_res = client.get(f'/api/v1/form-drafts/{assess_key}', headers=therapist_headers)
    assert get_res.status_code == 200
    data = get_res.json()
    assert data['content']['step'] == 2
    assert data['content']['answers']['attention']['item1']['score'] == 3
    assert data['updated_at'] is not None

    # 2. Parent saves parent alert draft
    alert_key = f'parent-alert:{child_id}'
    r2 = client.put(
        f'/api/v1/form-drafts/{alert_key}',
        headers=parent_headers,
        json={
            'content': {
                'title': 'Sleep regression notes',
                'severity': 'medium',
                'description': 'Child waking up frequently',
            }
        },
    )
    assert r2.status_code == 200, r2.text

    get_alert = client.get(f'/api/v1/form-drafts/{alert_key}', headers=parent_headers)
    assert get_alert.status_code == 200
    assert get_alert.json()['content']['title'] == 'Sleep regression notes'

    # 3. List manifest
    manifest_res = client.get('/api/v1/form-drafts', headers=therapist_headers)
    assert manifest_res.status_code == 200
    manifest = manifest_res.json()
    assert manifest['total'] >= 1
    keys = [item['draft_key'] for item in manifest['items']]
    assert assess_key in keys


def test_offline_draft_concurrency_conflict_detection(client):
    x = bootstrap(client, 'OfflineSync2')
    child_id = x['child']['_id']
    therapist_headers = x['T']
    key = f'home-plan:{child_id}'

    # 1. Initial draft save
    r1 = client.put(
        f'/api/v1/form-drafts/{key}',
        headers=therapist_headers,
        json={'content': {'title': 'Version 1 Draft'}},
    )
    assert r1.status_code == 200
    v1 = client.get(f'/api/v1/form-drafts/{key}', headers=therapist_headers).json()['updated_at']

    # 2. Server updates draft
    r2 = client.put(
        f'/api/v1/form-drafts/{key}',
        headers=therapist_headers,
        json={'content': {'title': 'Version 2 Draft - Server Updated'}},
    )
    assert r2.status_code == 200

    # 3. Offline client attempts to overwrite using stale v1 expected_edit_version
    r3 = client.put(
        f'/api/v1/form-drafts/{key}',
        headers=therapist_headers,
        json={
            'content': {'title': 'Version 1.1 Offline Edit'},
            'expected_edit_version': v1,
        },
    )
    # Must reject with 409 EDIT_CONFLICT
    assert r3.status_code == 409, r3.text
    assert r3.json()['error']['code'] == 'EDIT_CONFLICT'


def test_batch_sync_reconciles_and_flags_conflicts(client):
    x = bootstrap(client, 'OfflineSync3')
    child_id = x['child']['_id']
    therapist_headers = x['T']

    key1 = f'assessment:{child_id}:monthly'
    key2 = f'clinical-observation:{child_id}'

    # Pre-populate key2 on server
    client.put(
        f'/api/v1/form-drafts/{key2}',
        headers=therapist_headers,
        json={'content': {'obs': 'Server original'}},
    )
    old_version = '2020-01-01T00:00:00+00:00'

    # Batch sync with 2 items: 1 new, 1 conflicting
    batch_res = client.post(
        '/api/v1/form-drafts/batch-sync',
        headers=therapist_headers,
        json={
            'drafts': [
                {
                    'local_draft_id': 'loc_1',
                    'draft_key': key1,
                    'content': {'answers': {'social': {'score': 2}}},
                },
                {
                    'local_draft_id': 'loc_2',
                    'draft_key': key2,
                    'content': {'obs': 'Offline modified'},
                    'expected_edit_version': old_version,
                },
            ]
        },
    )
    assert batch_res.status_code == 200, batch_res.text
    data = batch_res.json()
    assert data['total'] == 2
    res_map = {r['local_draft_id']: r for r in data['results']}

    # loc_1 was synced cleanly
    assert res_map['loc_1']['status'] == 'synced'
    assert res_map['loc_1']['updated_at'] is not None

    # loc_2 encountered concurrency conflict
    assert res_map['loc_2']['status'] == 'conflict'
    assert res_map['loc_2']['server_content']['obs'] == 'Server original'


def test_unauthorized_draft_scope_rejected(client):
    x = bootstrap(client, 'OfflineSync4')
    parent_headers = x['P']

    # Parent cannot create a staff enrollment draft
    r = client.put(
        '/api/v1/form-drafts/staff-enrollment:new',
        headers=parent_headers,
        json={'content': {'name': 'Unauthorized'}},
    )
    assert r.status_code in {403, 422}
