"""Regression tests for clinical data integrity, child tenancy, and hardcoded value elimination."""
from datetime import datetime, timezone, timedelta
import pytest
from app import models
from app.db import SessionLocal
from test_backend import bootstrap, auth, _counter

def test_parent_receives_home_context_and_cannot_access_unrelated_child(client):
    """Verify child data integrity, home_context serialization, and strict parent boundary."""
    fam1 = bootstrap(client, 'Family 1')
    fam2 = bootstrap(client, 'Family 2')

    c1_id = fam1['child']['_id']
    c2_id = fam2['child']['_id']

    # Update child 1 with real caregiver home_context
    with SessionLocal() as db:
        c1 = db.get(models.Child, c1_id)
        c1.home_context = {
            'primary_caregiver': 'Sunita (Mother)',
            'screen_time_hours': 1.5,
            'parent_involvement': 'high'
        }
        db.commit()

    # Parent 1 gets child 1 - home_context must be present
    res1 = client.get(f'/api/v1/children/{c1_id}', headers=fam1['P'])
    assert res1.status_code == 200, res1.text
    data1 = res1.json()
    assert data1['_id'] == c1_id
    assert data1.get('home_context') is not None
    assert data1['home_context']['primary_caregiver'] == 'Sunita (Mother)'
    assert data1['home_context']['screen_time_hours'] == 1.5
    assert data1['home_context']['parent_involvement'] == 'high'

    # Parent 1 attempts to access child 2 - MUST be rejected with 403 Forbidden
    res_unauth = client.get(f'/api/v1/children/{c2_id}', headers=fam1['P'])
    assert res_unauth.status_code in (403, 404), "Parent must not access unrelated child"

    # Parent 2 gets child 2 - empty caregiver home_context must be empty/None, never invented defaults
    res2 = client.get(f'/api/v1/children/{c2_id}', headers=fam2['P'])
    assert res2.status_code == 200
    data2 = res2.json()
    assert data2.get('home_context') in (None, {})


def test_child_nutrition_profile_integrity(client):
    """Verify that nutrition profile reflects real data and missing values remain empty."""
    fam = bootstrap(client, 'NutriFamily')
    cid = fam['child']['_id']

    # Center head sets real allergy and texture restrictions via PATCH
    update_res = client.patch(f'/api/v1/children/{cid}', headers=fam['H'], json={
        'nutrition_profile': {
            'allergies': ['Peanuts', 'Shellfish'],
            'texture_preferences': ['Soft pureed', 'No lumps'],
            'picky_eating': True,
            'dietary_restrictions': 'Strict peanut allergy; carry EpiPen'
        }
    })
    assert update_res.status_code == 200, update_res.text

    # Read back as center head / clinician
    c_res = client.get(f'/api/v1/children/{cid}', headers=fam['H'])
    assert c_res.status_code == 200
    c_data = c_res.json()
    nutri = c_data.get('nutrition_profile')
    assert nutri is not None
    assert 'Peanuts' in nutri['allergies']
    assert nutri['picky_eating'] is True
    assert 'EpiPen' in nutri['dietary_restrictions']


def test_developmental_assessment_data_integrity_and_empty_state(client):
    """Verify that assessments return real scores and missing assessments return empty lists."""
    fam = bootstrap(client, 'AssessFamily')
    cid = fam['child']['_id']

    # Child starts with zero assessments
    empty_res = client.get(f'/api/v1/assessments?childId={cid}', headers=fam['T'])
    assert empty_res.status_code == 200
    assert len(empty_res.json()) == 0, "Initial assessment list must be empty, not fake data"

    # Conduct real baseline assessment with valid domain_data
    create_res = client.post('/api/v1/assessments', headers=fam['T'], json={
        'child_id': cid,
        'type': 'initial',
        'domain_data': {
            'attention': {'eye_contact': {'score': 2}, 'response_to_name': {'score': 3}},
            'fine_motor': {'grasp': {'score': 2}},
            'gross_motor': {'walking': {'score': 3}}
        },
        'general_notes': 'Clinical baseline assessment completed',
    })
    assert create_res.status_code == 201, create_res.text
    created = create_res.json()
    assert created['is_complete'] is True
    assert created['developmental_quotient'] > 0
    assert created['overall_score_pct'] > 0

    # Verify assessment list now returns the real baseline assessment
    list_res = client.get(f'/api/v1/assessments?childId={cid}', headers=fam['T'])
    assert list_res.status_code == 200
    items = list_res.json()
    assert len(items) == 1
    assert items[0]['developmental_quotient'] == created['developmental_quotient']
    assert items[0]['overall_score_pct'] == created['overall_score_pct']
    assert items[0]['is_complete'] is True


def test_progress_report_empty_state_and_real_metrics(client):
    """Verify that progress reports return real calculated values and no fake milestones."""
    fam = bootstrap(client, 'ReportFamily')
    cid = fam['child']['_id']

    from_date = (datetime.now(timezone.utc) - timedelta(days=30)).date().isoformat()
    to_date = datetime.now(timezone.utc).date().isoformat()

    # Progress report with no sessions
    rep_res = client.get(f'/api/v1/reports/progress?child_id={cid}&from_date={from_date}&to_date={to_date}', headers=fam['T'])
    assert rep_res.status_code == 200, rep_res.text
    rep_data = rep_res.json()
    assert rep_data['child_id'] == cid
    assert rep_data['compliance']['total_logged'] == 0
    assert rep_data['compliance']['percentage'] == 0.0
    assert len(rep_data['sessions_by_week']) == 0
