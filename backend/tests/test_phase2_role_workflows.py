"""Phase 2 verification tests: Complete Role-Based Application Workflows."""
from datetime import datetime, timezone, timedelta
import pytest
from app import models
from app.db import SessionLocal
from test_backend import bootstrap, auth, admin_headers, _counter, home_payload, diet_payload

def test_01_authentication_dual_login_and_token_refresh(client):
    """Test dual-identifier login (phone and email), session validation, refresh token, and logout."""
    fam = bootstrap(client, 'AuthFlow')
    parent = fam['parent']
    phone = parent['phone']
    email = parent['email']

    # 1. Login with phone
    r_phone = client.post('/api/v1/auth/login', json={'phone': phone, 'password': 'strongpass123'})
    assert r_phone.status_code == 200, r_phone.text
    assert r_phone.json()['user']['role'] == 'parent'
    access_token = r_phone.json()['accessToken']
    refresh_token = r_phone.json()['refreshToken']

    # 2. Login with email
    r_email = client.post('/api/v1/auth/login', json={'identifier': email, 'password': 'strongpass123'})
    assert r_email.status_code == 200, r_email.text
    assert r_email.json()['user']['_id'] == parent['_id']

    # 3. GET /auth/me with access token
    r_me = client.get('/api/v1/auth/me', headers=auth(access_token))
    assert r_me.status_code == 200
    assert r_me.json()['_id'] == parent['_id']

    # 4. Token refresh (rotates access and refresh tokens)
    r_ref = client.post('/api/v1/auth/refresh', json={'refreshToken': refresh_token})
    assert r_ref.status_code == 200
    assert 'accessToken' in r_ref.json()
    new_access_token = r_ref.json()['accessToken']

    # 5. Forgot password (200/202 if mailer configured, 503 RECOVERY_UNAVAILABLE in test env)
    r_fp = client.post('/api/v1/auth/forgot-password', json={'email': email})
    assert r_fp.status_code in {200, 202, 503}

    # 6. Logout with active rotated token
    r_out = client.post('/api/v1/auth/logout', headers=auth(new_access_token))
    assert r_out.status_code == 204


def test_02_platform_admin_role_workflow(client):
    """Test platform administrator center listing and job monitoring."""
    A = admin_headers(client)

    # 1. List centres
    res = client.get('/api/v1/admin/centres', headers=A)
    assert res.status_code == 200
    assert isinstance(res.json(), list)

    # 2. List jobs
    res_jobs = client.get('/api/v1/admin/jobs', headers=A)
    assert res_jobs.status_code == 200
    assert isinstance(res_jobs.json(), list)


def test_03_center_head_role_workflow(client):
    """Test center head center settings, staff, attendance, payments, and verification queue."""
    fam = bootstrap(client, 'CenterHeadFlow')
    H = fam['H']

    # 1. Get centre profile / settings
    res_profile = client.get('/api/v1/centre', headers=H)
    assert res_profile.status_code == 200
    assert 'center_name' in res_profile.json()

    # 2. Update centre settings
    res_up = client.patch('/api/v1/centre', headers=H, json={'center_name': 'Updated Center Name Clinic'})
    assert res_up.status_code == 200
    assert res_up.json()['center_name'] == 'Updated Center Name Clinic'

    # 3. View children
    res_kids = client.get('/api/v1/children', headers=H)
    assert res_kids.status_code == 200
    assert len(res_kids.json()) > 0

    # 4. View staff list
    res_staff = client.get('/api/v1/users/staff', headers=H)
    assert res_staff.status_code == 200

    # 5. View attendance overview
    res_att = client.get('/api/v1/attendance', headers=H)
    assert res_att.status_code == 200

    # 6. View payments summary
    res_pay = client.get('/api/v1/payments/summary', headers=H)
    assert res_pay.status_code == 200

    # 7. View verification queue
    res_ver = client.get('/api/v1/verification/pending', headers=H)
    assert res_ver.status_code == 200


def test_04_therapist_and_lead_therapist_workflow(client):
    """Test therapist caseload, upcoming sessions, goal creation, and lead therapist review."""
    fam = bootstrap(client, 'TherapistFlow')
    H = fam['H']
    T = fam['T']
    cid = fam['child']['_id']

    # 1. Therapist views assigned children
    res_kids = client.get('/api/v1/children', headers=T)
    assert res_kids.status_code == 200
    assert any(k['_id'] == cid for k in res_kids.json())

    # 2. Therapist views upcoming sessions
    res_up = client.get('/api/v1/sessions/upcoming', headers=T)
    assert res_up.status_code == 200

    # 3. Therapist sets a clinical goal
    res_goal = client.post('/api/v1/goals', headers=T, json={
        'child_id': cid,
        'title': 'Improve verbal imitation',
        'domain': 'communication',
        'target_date': (datetime.now(timezone.utc) + timedelta(days=60)).isoformat(),
        'success_criteria': 'Echoes 3-syllable phrases in 4 out of 5 trials'
    })
    assert res_goal.status_code == 200, res_goal.text
    goal_id = res_goal.json().get('_id') or res_goal.json().get('id')

    # 4. Therapist queries goals
    res_goals = client.get(f'/api/v1/goals?childId={cid}', headers=T)
    assert res_goals.status_code == 200
    assert any((g.get('_id') == goal_id or g.get('id') == goal_id) for g in res_goals.json())

    # 5. Provision Lead Therapist and verify concern review
    n = next(_counter)
    lt_phone = f'+91987500{n:04d}'
    r_lt = client.post('/api/v1/users/staff', headers=H, json={
        'name': f'Lead Therapist {n}',
        'phone': lt_phone,
        'password': 'strongpass123',
        'role': 'lead_therapist'
    })
    assert r_lt.status_code == 201
    with SessionLocal() as db:
        db.get(models.User, r_lt.json()['_id']).must_change_password = False
        db.commit()

    r_lt_login = client.post('/api/v1/auth/login', json={'phone': lt_phone, 'password': 'strongpass123'})
    LT = auth(r_lt_login.json()['accessToken'])

    res_concerns = client.get('/api/v1/concerns', headers=LT)
    assert res_concerns.status_code == 200


def test_05_dietician_role_workflow(client):
    """Test dietician provisioning, caseload access, nutrition review, and diet plan creation."""
    fam = bootstrap(client, 'DieticianFlow')
    H = fam['H']
    cid = fam['child']['_id']

    # 1. Provision Dietician
    n = next(_counter)
    diet_phone = f'+91987300{n:04d}'
    r_diet = client.post('/api/v1/users/staff', headers=H, json={
        'name': f'Dietician {n}',
        'phone': diet_phone,
        'password': 'strongpass123',
        'role': 'dietician'
    })
    assert r_diet.status_code == 201
    diet_id = r_diet.json()['_id']
    with SessionLocal() as db:
        db.get(models.User, diet_id).must_change_password = False
        # Assign dietician to child
        child = db.get(models.Child, cid)
        child.nutrition_profile = {'allergies': ['gluten'], 'preferences': 'soft textures'}
        db.commit()

    r_login = client.post('/api/v1/auth/login', json={'phone': diet_phone, 'password': 'strongpass123'})
    D = auth(r_login.json()['accessToken'])

    # 2. Dietician views child profile and nutrition profile
    r_child = client.get(f'/api/v1/children/{cid}', headers=D)
    assert r_child.status_code == 200
    assert r_child.json()['nutrition_profile']['allergies'] == ['gluten']

    # 3. Dietician creates a diet plan
    dp = diet_payload(cid, 'Sensory Nutrition Plan')
    r_plan = client.post('/api/v1/diet-plans', headers=D, json=dp)
    assert r_plan.status_code in {200, 201}, r_plan.text

    # 4. Dietician views active diet plan
    r_act = client.get(f'/api/v1/diet-plans/active?childId={cid}', headers=D)
    assert r_act.status_code == 200
    assert r_act.json()['title'] == 'Sensory Nutrition Plan'


def test_06_clinical_psychologist_role_workflow(client):
    """Test psychologist provisioning, alert triage, and clinical concern logging."""
    fam = bootstrap(client, 'PsychologistFlow')
    H = fam['H']
    cid = fam['child']['_id']

    # 1. Provision Clinical Psychologist
    n = next(_counter)
    cp_phone = f'+91987400{n:04d}'
    r_cp = client.post('/api/v1/users/staff', headers=H, json={
        'name': f'Psychologist {n}',
        'phone': cp_phone,
        'password': 'strongpass123',
        'role': 'clinical_psychologist'
    })
    assert r_cp.status_code == 201
    cp_id = r_cp.json()['_id']
    with SessionLocal() as db:
        db.get(models.User, cp_id).must_change_password = False
        db.commit()

    r_login = client.post('/api/v1/auth/login', json={'phone': cp_phone, 'password': 'strongpass123'})
    CP = auth(r_login.json()['accessToken'])

    # 2. Raise a behavioral alert
    r_alert = client.post('/api/v1/alerts', headers=CP, json={
        'child_id': cid,
        'type': 'behavioral',
        'category': 'emotional_regulation',
        'description': 'Elevated emotional reactivity noticed during task transition.',
        'severity': 'medium',
        'priority': 'normal'
    })
    assert r_alert.status_code == 200, r_alert.text
    alert_id = r_alert.json().get('_id') or r_alert.json().get('id')

    # 3. View alerts
    r_alerts = client.get('/api/v1/alerts', headers=CP)
    assert r_alerts.status_code == 200
    assert any((a.get('_id') == alert_id or a.get('id') == alert_id) for a in r_alerts.json())

    # 4. Log clinical concern
    r_con = client.post('/api/v1/concerns', headers=CP, json={
        'child_id': cid,
        'category': 'emotional_regulation',
        'description': 'Sensory-seeking behavior increasing during unstructured play periods.'
    })
    assert r_con.status_code == 200, r_con.text
    con_id = r_con.json().get('_id') or r_con.json().get('id')

    # 5. Query concerns for child
    r_cons = client.get(f'/api/v1/concerns?childId={cid}', headers=CP)
    assert r_cons.status_code == 200
    assert any((c.get('_id') == con_id or c.get('id') == con_id) for c in r_cons.json())


def test_07_parent_caregiver_role_workflow(client):
    """Test parent dashboard, upcoming sessions, task logging, and child progress reports."""
    fam = bootstrap(client, 'ParentFlow')
    P = fam['P']
    T = fam['T']
    cid = fam['child']['_id']

    # 1. Parent views dashboard
    r_dash = client.get('/api/v1/parent/dashboard', headers=P)
    assert r_dash.status_code == 200

    # 2. Parent views upcoming sessions
    r_sess = client.get(f'/api/v1/parent/child/{cid}/sessions/upcoming', headers=P)
    assert r_sess.status_code == 200

    # 3. Parent views progress report
    r_prog = client.get(f'/api/v1/parent/child/{cid}/progress', headers=P)
    assert r_prog.status_code == 200

    # 4. Therapist creates active home plan and parent logs task
    hp = home_payload(cid, 'Home Speech & Play')
    r_hp = client.post('/api/v1/home-plans', headers=T, json=hp)
    assert r_hp.status_code in {200, 201}, r_hp.text
    plan_id = r_hp.json().get('_id') or r_hp.json().get('id')
    task_id = r_hp.json()['tasks'][0]['task_id']

    # Log home task execution
    r_task = client.post(f'/api/v1/home-plans/{plan_id}/tasks/{task_id}/log', headers=P, json={
        'completed': True,
        'date': datetime.now(timezone.utc).strftime('%Y-%m-%d'),
        'duration_min': 15,
        'notes': 'Completed with good engagement.'
    })
    assert r_task.status_code == 200, r_task.text

    # 5. Tenancy isolation: parent cannot access other centre's child
    fam_other = bootstrap(client, 'OtherFamily')
    other_cid = fam_other['child']['_id']
    r_unauth = client.get(f'/api/v1/children/{other_cid}', headers=P)
    assert r_unauth.status_code in (403, 404), "Cross-family child access must be blocked"
