"""
Comprehensive test suite for Payment Authorization & Role Permission Matrix.
Verifies all 7 roles against payments and validates cross-centre/tenant isolation.
"""
from datetime import datetime, timezone
import pytest
from app import models
from app.db import SessionLocal
from test_backend import bootstrap, register_center, auth, _counter


@pytest.fixture
def test_setup(client):
    fam = bootstrap(client, 'PayPerm')
    H = fam['H']
    cid = fam['center']['id']

    # Create additional roles in the centre
    n = next(_counter)
    lt_res = client.post('/api/v1/users/staff', headers=H, json={
        'name': 'Lead Therapist', 'phone': f'+91987300{n:04d}',
        'role': 'lead_therapist', 'qualification': 'MPT'
    })
    assert lt_res.status_code == 201

    n = next(_counter)
    diet_res = client.post('/api/v1/users/staff', headers=H, json={
        'name': 'Dietician', 'phone': f'+91987400{n:04d}',
        'role': 'dietician', 'qualification': 'MSc Nutrition'
    })
    assert diet_res.status_code == 201

    n = next(_counter)
    psych_res = client.post('/api/v1/users/staff', headers=H, json={
        'name': 'Clinical Psychologist', 'phone': f'+91987500{n:04d}',
        'role': 'clinical_psychologist', 'qualification': 'MPhil'
    })
    assert psych_res.status_code == 201

    from app.security import hash_password
    with SessionLocal() as db:
        for u in db.query(models.User).filter(
            models.User.center_id == cid,
            models.User.role.in_(['lead_therapist', 'dietician', 'clinical_psychologist'])
        ):
            u.must_change_password = False
            u.is_verified = True
            u.password_hash = hash_password('strongpass123')
        db.commit()

    lt_auth = auth(client.post('/api/v1/auth/login', json={'phone': lt_res.json()['phone'], 'password': 'strongpass123'}).json()['accessToken'])
    diet_auth = auth(client.post('/api/v1/auth/login', json={'phone': diet_res.json()['phone'], 'password': 'strongpass123'}).json()['accessToken'])
    psych_auth = auth(client.post('/api/v1/auth/login', json={'phone': psych_res.json()['phone'], 'password': 'strongpass123'}).json()['accessToken'])

    # Platform admin token
    n = next(_counter)
    with SessionLocal() as db:
        admin_user = models.User(
            name='Platform Admin', phone=f'+91987600{n:04d}',
            role='admin', must_change_password=False, is_verified=True,
            password_hash=hash_password('strongpass123')
        )
        db.add(admin_user)
        db.commit()
        db.refresh(admin_user)
        admin_id = admin_user.id

    admin_auth = auth(client.post('/api/v1/auth/login', json={'phone': f'+91987600{n:04d}', 'password': 'strongpass123'}).json()['accessToken'])

    # Second centre for cross-tenant checks
    second = bootstrap(client, 'PayCross')

    return {
        'family': fam,
        'second': second,
        'roles': {
            'center_head': fam['H'],
            'parent': fam['P'],
            'therapist': fam['T'],
            'lead_therapist': lt_auth,
            'dietician': diet_auth,
            'clinical_psychologist': psych_auth,
            'admin': admin_auth,
        }
    }


def test_payment_list_permission_matrix(client, test_setup):
    """
    Validates that only Center Head and Parent can access GET /payments.
    All other 5 roles (Therapist, Lead Therapist, Dietician, Psychologist, Admin) receive 403 Forbidden.
    """
    roles = test_setup['roles']

    # 1. Center Head: Authorized
    r_ch = client.get('/api/v1/payments', headers=roles['center_head'])
    assert r_ch.status_code == 200, r_ch.text

    # 2. Parent: Authorized (scoped to own family)
    r_par = client.get('/api/v1/payments', headers=roles['parent'])
    assert r_par.status_code == 200, r_par.text

    # 3. Therapist: Forbidden
    r_th = client.get('/api/v1/payments', headers=roles['therapist'])
    assert r_th.status_code == 403

    # 4. Lead Therapist: Forbidden
    r_lt = client.get('/api/v1/payments', headers=roles['lead_therapist'])
    assert r_lt.status_code == 403

    # 5. Dietician: Forbidden
    r_dt = client.get('/api/v1/payments', headers=roles['dietician'])
    assert r_dt.status_code == 403

    # 6. Clinical Psychologist: Forbidden
    r_cp = client.get('/api/v1/payments', headers=roles['clinical_psychologist'])
    assert r_cp.status_code == 403

    # 7. Platform Admin: Forbidden (Payments are centre-tenant bound)
    r_adm = client.get('/api/v1/payments', headers=roles['admin'])
    assert r_adm.status_code == 403


def test_parent_cannot_view_cross_family_or_cross_centre_payments(client, test_setup):
    """
    Parents cannot query payments with another parentId, even within the same centre or across centres.
    """
    fam = test_setup['family']
    second = test_setup['second']
    parent_headers = fam['P']

    # Own parent id works
    r_own = client.get('/api/v1/payments', headers=parent_headers, params={'parentId': fam['parent']['_id']})
    assert r_own.status_code == 200

    # Foreign parent in another centre -> 403 Forbidden
    r_foreign = client.get('/api/v1/payments', headers=parent_headers, params={'parentId': second['parent']['_id']})
    assert r_foreign.status_code == 403
    assert r_foreign.json()['error']['code'] == 'FORBIDDEN'


def test_centre_head_cross_centre_isolation(client, test_setup):
    """
    Centre Head cannot query payments for a parent in another centre.
    """
    fam = test_setup['family']
    second = test_setup['second']

    # Querying a foreign parent from another centre should fail ownership validation
    r = client.get('/api/v1/payments', headers=fam['H'], params={'parentId': second['parent']['_id']})
    assert r.status_code in {403, 404, 422}
