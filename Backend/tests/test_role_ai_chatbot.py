"""Tests for role-aware NaiviSense AI Assistant platform:
Parent, Therapist, Lead Therapist, Dietician, and Clinical Psychologist.
"""
import itertools
import json
from datetime import datetime, timedelta, timezone
import pytest
from app import models
from app.db import SessionLocal
from app.security import hash_password
from app.services.gemini import GeminiClient
from app.services.ai_assistant_configs import detect_parent_emergency, get_role_assistant_config
from test_backend import bootstrap, home_payload, diet_payload

_counter = itertools.count(400)

@pytest.fixture
def family(client):
    return bootstrap(client, 'Role AI Testing Family')

@pytest.fixture
def provider(monkeypatch):
    calls = []
    def generate_text(self, system, prompt, **kwargs):
        parsed = json.loads(prompt) if isinstance(prompt, str) and prompt.startswith('{') else prompt
        calls.append((system, parsed))
        self.usage = {'promptTokenCount': 25, 'candidatesTokenCount': 15}
        return 'Grounded role response with recommendations.'
    monkeypatch.setattr(GeminiClient, 'generate_text', generate_text)
    return calls


def test_emergency_keyword_detection():
    assert detect_parent_emergency("Help, my child is having a seizure!") is True
    assert detect_parent_emergency("He has difficulty breathing and turned blue") is True
    assert detect_parent_emergency("The baby is unconscious and not breathing") is True
    assert detect_parent_emergency("He choked on a toy and passed out") is True
    assert detect_parent_emergency("What activities are scheduled for tomorrow?") is False
    assert detect_parent_emergency("Can we increase sensory playtime?") is False


def test_all_five_role_configs_via_endpoint(client, family):
    # 1. Parent
    p_res = client.get('/api/v1/chatbot/config', headers=family['P'])
    assert p_res.status_code == 200, p_res.text
    p_cfg = p_res.json()
    assert p_cfg['role'] == 'parent'
    assert p_cfg['identity']['name'] == 'NaiviSense Care Assistant'
    assert p_cfg['emergency_support'] is True
    assert any('Explain my child\'s current home plan' in q['prompt'] for q in p_cfg['starter_questions'])
    assert len(p_cfg['accessible_children']) >= 1

    # 2. Therapist
    t_res = client.get('/api/v1/chatbot/config', headers=family['T'])
    assert t_res.status_code == 200, t_res.text
    t_cfg = t_res.json()
    assert t_cfg['role'] == 'therapist'
    assert t_cfg['identity']['name'] == 'NaiviSense Therapy Copilot'
    assert t_cfg['requires_review'] is True
    assert any('session notes' in q['prompt'].lower() for q in t_cfg['starter_questions'])

    # Create additional users for Lead Therapist, Dietician, Psychologist in same centre
    cid = family['center']['id']
    tokens = {}
    with SessionLocal() as db:
        for role in ('lead_therapist', 'dietician', 'clinical_psychologist'):
            n = next(_counter)
            phone = f'+91987500{n:04d}'
            u = models.User(
                name=role.replace('_', ' ').title(),
                phone=phone,
                role=role,
                center_id=cid,
                password_hash=hash_password('AuditPass123!'),
                must_change_password=False,
                is_verified=True,
            )
            db.add(u)
            db.commit()
            login = client.post('/api/v1/auth/login', json={'phone': phone, 'password': 'AuditPass123!'}).json()
            tokens[role] = {'Authorization': f'Bearer {login["accessToken"]}'}

    # 3. Lead Therapist
    lt_res = client.get('/api/v1/chatbot/config', headers=tokens['lead_therapist'])
    assert lt_res.status_code == 200, lt_res.text
    lt_cfg = lt_res.json()
    assert lt_cfg['role'] == 'lead_therapist'
    assert lt_cfg['identity']['name'] == 'NaiviSense Clinical Supervisor Copilot'
    assert any('clinical reviews' in q['prompt'].lower() for q in lt_cfg['starter_questions'])

    # 4. Dietician
    d_res = client.get('/api/v1/chatbot/config', headers=tokens['dietician'])
    assert d_res.status_code == 200, d_res.text
    d_cfg = d_res.json()
    assert d_cfg['role'] == 'dietician'
    assert d_cfg['identity']['name'] == 'NaiviSense Nutrition Copilot'
    assert any('allergies' in q['prompt'].lower() for q in d_cfg['starter_questions'])

    # 5. Clinical Psychologist
    cp_res = client.get('/api/v1/chatbot/config', headers=tokens['clinical_psychologist'])
    assert cp_res.status_code == 200, cp_res.text
    cp_cfg = cp_res.json()
    assert cp_cfg['role'] == 'clinical_psychologist'
    assert cp_cfg['identity']['name'] == 'NaiviSense Clinical Insight Copilot'
    assert any('assessment history' in q['prompt'].lower() for q in cp_cfg['starter_questions'])


def test_parent_emergency_handling_in_chat(client, family, provider):
    thread = client.post('/api/v1/chatbot/thread', headers=family['P'], json={}).json()['_id']
    res = client.post(
        f'/api/v1/chatbot/thread/{thread}/messages',
        headers=family['P'],
        json={'message': 'Help! My baby is having a seizure and difficulty breathing!'}
    )
    assert res.status_code == 200, res.text
    assert res.json()['emergency_detected'] is True
    # Verify emergency directive was placed in system instruction
    system_prompt = provider[-1][0]
    assert 'CRITICAL EMERGENCY DIRECTIVE' in system_prompt
    assert '112, 911' in system_prompt


def test_thread_rename_and_delete_lifecycle(client, family, provider):
    # Create thread
    thread_res = client.post('/api/v1/chatbot/thread', headers=family['P'], json={'title': 'Initial Thread Title'})
    assert thread_res.status_code == 200
    thread_id = thread_res.json()['_id']
    assert thread_res.json()['title'] == 'Initial Thread Title'

    # Rename thread
    patch_res = client.patch(f'/api/v1/chatbot/thread/{thread_id}', headers=family['P'], json={'title': 'Updated Care Thread'})
    assert patch_res.status_code == 200, patch_res.text
    assert patch_res.json()['title'] == 'Updated Care Thread'

    # Send message
    msg_res = client.post(f'/api/v1/chatbot/thread/{thread_id}/messages', headers=family['P'], json={'message': 'Testing message'})
    assert msg_res.status_code == 200

    # Delete thread
    del_res = client.delete(f'/api/v1/chatbot/thread/{thread_id}', headers=family['P'])
    assert del_res.status_code == 200
    assert del_res.json()['success'] is True

    # Check that thread and messages no longer exist
    assert client.get(f'/api/v1/chatbot/thread/{thread_id}/messages', headers=family['P']).status_code == 404


def test_general_consultation_thread_without_child(client, family, provider):
    cid = family['center']['id']
    n = next(_counter)
    phone = f'+91987500{n:04d}'
    with SessionLocal() as db:
        lt = models.User(
            name='Lead Supervisor',
            phone=phone,
            role='lead_therapist',
            center_id=cid,
            password_hash=hash_password('AuditPass123!'),
            must_change_password=False,
            is_verified=True,
        )
        db.add(lt)
        db.commit()
    login = client.post('/api/v1/auth/login', json={'phone': phone, 'password': 'AuditPass123!'}).json()
    lt_headers = {'Authorization': f'Bearer {login["accessToken"]}'}

    # Open general thread
    thread = client.post('/api/v1/chatbot/thread', headers=lt_headers, json={'title': 'Centre Quality Oversight'}).json()
    assert thread['child_id'] is None

    # Send message on general thread
    res = client.post(
        f'/api/v1/chatbot/thread/{thread["_id"]}/messages',
        headers=lt_headers,
        json={'message': 'How many open concerns and pending reviews do we have across the centre?'}
    )
    assert res.status_code == 200, res.text
    payload = provider[-1][1]
    assert payload['selected_child_name'] is None
    assert 'centre_metrics' in payload['general_context']
    assert res.json()['child_id'] is None
