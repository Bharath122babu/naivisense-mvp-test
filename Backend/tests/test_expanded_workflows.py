"""Exercise valid payloads and assignment boundaries, not just route existence."""
import pytest
from app import models
from app.db import SessionLocal
from test_backend import bootstrap, home_payload, diet_payload
from app.security import hash_password


@pytest.mark.parametrize('kind', ['home', 'diet'])
def test_plan_draft_edit_and_approval_replay_obey_child_assignment(client, kind):
    owner = bootstrap(client, 'DraftOwner')
    with SessionLocal() as db:
        other = models.User(name='Unassigned therapist', phone='+919999000' + ('101' if kind == 'home' else '102'),
                            role='therapist', center_id=owner['center']['id'], password_hash=hash_password('AuditPass123!'), must_change_password=False)
        db.add(other); db.flush()
        phone = other.phone
        content = (home_payload if kind == 'home' else diet_payload)(owner['child']['_id'])
        draft = models.AiDraft(center_id=owner['center']['id'], child_id=owner['child']['_id'],
                               generated_by=owner['therapist']['_id'], type=f'{kind}_plan', status='pending',
                               structured_content=content)
        db.add(draft); db.commit(); ident = draft.id
    login = client.post('/api/v1/auth/login', json={'phone': phone, 'password': 'AuditPass123!'})
    assert login.status_code == 200, login.text
    unauthorized = {'Authorization': f"Bearer {login.json()['accessToken']}"}
    path = f'/api/v1/{kind}-plans/drafts/{ident}'
    denied = client.patch(path, headers=unauthorized, json=content)
    assert denied.status_code == 403, denied.text
    approved = client.post(path + '/approve', headers=owner['T'])
    assert approved.status_code == 200, approved.text
    replay = client.post(path + '/approve', headers=unauthorized)
    assert replay.status_code == 403, replay.text
    with SessionLocal() as db:
        assert db.get(models.AiDraft, ident).structured_content['title'] == content['title']


def test_valid_specialist_parent_lead_and_payment_journey(client):
    f = bootstrap(client, 'WholeWorkflow')
    cid = f['child']['_id']
    staff = {}
    phones = {}
    with SessionLocal() as db:
        for index, role in enumerate(('dietician', 'clinical_psychologist', 'lead_therapist')):
            u = models.User(name=role, phone=f'+9199990002{index:02}', role=role,
                            center_id=f['center']['id'], password_hash=hash_password('AuditPass123!'), must_change_password=False)
            db.add(u); db.flush(); phones[role] = u.phone
        db.commit()
    for role, phone in phones.items():
        login = client.post('/api/v1/auth/login', json={'phone': phone, 'password': 'AuditPass123!'})
        assert login.status_code == 200, login.text
        staff[role] = {'Authorization': f"Bearer {login.json()['accessToken']}"}
    for headers in (f['H'], f['T'], f['P'], *staff.values()):
        children = client.get('/api/v1/children', headers=headers)
        assert children.status_code == 200 and cid in [c['_id'] for c in children.json()]
    concern = client.post('/api/v1/concerns', headers=staff['clinical_psychologist'],
                          json={'child_id': cid, 'category': 'behavior', 'description': 'Synthetic observation'})
    assert concern.status_code == 200, concern.text
    resolved = client.patch('/api/v1/concerns/' + concern.json()['_id'], headers=staff['lead_therapist'],
                             json={'status': 'resolved', 'resolution': 'Reviewed with family'})
    assert resolved.status_code == 200 and resolved.json()['resolution'] == 'Reviewed with family'
    request = client.post('/api/v1/diet-requests', headers=f['T'], json={'child_id': cid, 'reason': 'Feeding support'})
    assert request.status_code == 200, request.text
    diet = client.post('/api/v1/diet-plans', headers=staff['dietician'], json=diet_payload(cid))
    assert diet.status_code == 200, diet.text
    assert client.patch('/api/v1/diet-requests/' + request.json()['_id'], headers=staff['dietician'],
                        json={'status': 'completed'}).status_code == 200
    plan = client.get('/api/v1/diet-plans/active', headers=f['P'], params={'childId': cid}).json()
    assert plan['meals'][0]['foods'][0]['name'] == 'Oats'
    log = client.post(f"/api/v1/diet-plans/{plan['_id']}/meals/m1/log", headers=f['P'], json={'notes': 'Completed'})
    assert log.status_code == 200, log.text
    review = client.post('/api/v1/verification/' + log.json()['_id'], headers=f['T'], json={'status': 'approved'})
    assert review.status_code == 200, review.text
    payment = client.post('/api/v1/payments', headers=f['H'],
                          json={'parent_id': f['parent']['_id'], 'child_id': cid, 'amount_paise': 12345, 'type': 'session_fee'})
    assert payment.status_code == 200, payment.text
    path = '/api/v1/payments/' + payment.json()['_id'] + '/status'
    for status in ('failed', 'pending', 'paid', 'refunded'):
        r = client.patch(path, headers=f['H'], json={'status': status})
        assert r.status_code == 200 and r.json()['status'] == status, r.text
    assert client.patch(path, headers=f['P'], json={'status': 'paid'}).status_code == 403


def test_accepting_unassigned_diet_request_claims_it_for_one_dietician(client):
    f = bootstrap(client, 'DietClaim')
    phones = []
    with SessionLocal() as db:
        for index in range(2):
            phone = f'+9199990003{index:02}'
            db.add(models.User(name='Dietician', phone=phone, role='dietician', center_id=f['center']['id'],
                               password_hash=hash_password('AuditPass123!'), must_change_password=False))
            phones.append(phone)
        db.commit()
    tokens = [client.post('/api/v1/auth/login', json={'phone': p, 'password': 'AuditPass123!'}).json() for p in phones]
    request = client.post('/api/v1/diet-requests', headers=f['T'], json={'child_id': f['child']['_id'], 'reason': 'Support'}).json()
    path = '/api/v1/diet-requests/' + request['_id']
    accepted = client.patch(path, headers={'Authorization': f"Bearer {tokens[0]['accessToken']}"}, json={'status': 'accepted'})
    assert accepted.status_code == 200
    assert accepted.json()['assigned_dietician_id'] == tokens[0]['user']['_id']
    denied = client.patch(path, headers={'Authorization': f"Bearer {tokens[1]['accessToken']}"}, json={'status': 'completed'})
    assert denied.status_code == 403
