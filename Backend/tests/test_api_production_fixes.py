"""Production-boundary regressions from the original/current comparison."""
from datetime import datetime, timedelta, timezone

import pytest

from app import models
from app.db import SessionLocal
from test_backend import bootstrap


@pytest.fixture
def family(client):
    return bootstrap(client, 'API hardening')


def dated_session(family, *, mode='offline', when=None, notes=None):
    start=when or datetime.now(timezone.utc)-timedelta(minutes=20)
    with SessionLocal() as db:
        row=models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],
            therapist_id=family['therapist']['_id'],scheduled_at=start,end_at=start+timedelta(minutes=45),
            type='speech',mode=mode,status='completed',notes_published=True,
            notes=notes or {'homework':'Public practice','observations':'PRIVATE-SENTINEL'})
        db.add(row);db.commit();return row.id


def test_google_alias_refuses_offline_and_manual_provenance_is_truthful(client,family):
    offline=dated_session(family)
    rejected=client.post('/api/v1/attendance/google-meet',headers=family['T'],json={'session_id':offline})
    assert rejected.status_code==422
    assert rejected.json()['error']['code']=='ONLINE_SESSION_REQUIRED'
    manual=client.post('/api/v1/attendance/manual',headers=family['T'],json={'session_id':offline})
    assert manual.status_code==200,manual.text
    assert manual.json()['source']=='staff' and manual.json()['provider_verified'] is False
    online=dated_session(family,mode='online')
    legacy=client.post('/api/v1/attendance/google-meet',headers=family['T'],json={'session_id':online})
    assert legacy.status_code==200,legacy.text
    assert legacy.json()['source']=='staff' and legacy.json()['provider_verified'] is False
    assert client.post('/api/v1/attendance/manual',headers=family['P'],json={'session_id':online}).status_code==403
    with SessionLocal() as db:
        assert db.query(models.AuditEvent).filter_by(action='attendance.recorded',target_id=manual.json()['_id']).one().details['provider_verified'] is False


def test_manual_attendance_rechecks_time_family_and_existing_record(client,family):
    old=dated_session(family,when=datetime.now(timezone.utc)-timedelta(days=3))
    assert client.post('/api/v1/attendance/manual',headers=family['T'],json={'session_id':old}).status_code==409
    sid=dated_session(family)
    first=client.post('/api/v1/attendance/manual',headers=family['T'],json={'session_id':sid}).json()
    again=client.post('/api/v1/attendance/manual',headers=family['T'],json={'session_id':sid,'status':'absent'})
    assert again.status_code==409 and again.json()['error']['code']=='ATTENDANCE_EXISTS'
    with SessionLocal() as db:assert db.get(models.Attendance,first['_id']).status=='present'
    other=bootstrap(client,'Foreign attendance')
    assert client.post('/api/v1/attendance/manual',headers=other['T'],json={'session_id':sid}).status_code in {403,404}


def test_bulk_attendance_is_scoped_atomic_and_audited(client,family):
    sid=dated_session(family)
    owned=client.post('/api/v1/attendance/manual',headers=family['T'],json={'session_id':sid}).json()['_id']
    other=bootstrap(client,'Other bulk family');foreign_session=dated_session(other)
    foreign=client.post('/api/v1/attendance/manual',headers=other['T'],json={'session_id':foreign_session}).json()['_id']
    denied=client.patch('/api/v1/attendance/update-status',headers=family['H'],json={'attendance_ids':[owned,foreign],'status':'absent'})
    assert denied.status_code in {403,404}
    with SessionLocal() as db:assert db.get(models.Attendance,owned).status=='present'
    changed=client.patch('/api/v1/attendance/update-status',headers=family['H'],json={'attendance_ids':[owned],'session_id':sid,'status':'late'})
    assert changed.status_code==200,changed.text
    assert changed.json()['matchedCount']==1 and changed.json()['modifiedCount']==1
    with SessionLocal() as db:
        assert db.get(models.Attendance,owned).status=='late'
        assert db.query(models.AuditEvent).filter_by(target_id=owned,action='attendance.corrected').count()==1


def test_payment_aliases_filter_and_conflicts_do_not_widen_results(client,family):
    parent=family['parent']['_id'];child=family['child']['_id']
    for cid in (child,None):
        result=client.post('/api/v1/payments',headers=family['H'],json={'parent_id':parent,'child_id':cid,'amount_paise':100})
        assert result.status_code==200,result.text
    for params in ({'child_id':child},{'childId':child},{'child_id':child,'childId':child}):
        r=client.get('/api/v1/payments',headers=family['H'],params=params)
        assert r.status_code==200 and len(r.json())==1
    assert client.get('/api/v1/payments',headers=family['H'],params={'child_id':'a'*24,'childId':child}).status_code==422
    assert client.get('/api/v1/payments',headers=family['P'],params={'parent_id':'a'*24}).status_code==403


def test_currency_summary_never_adds_unlike_amounts(client,family):
    for code,amount in [('INR',120),('USD',900)]:
        row=client.post('/api/v1/payments',headers=family['H'],json={'parent_id':family['parent']['_id'],'amount_paise':amount,'currency':code}).json()
        assert client.patch('/api/v1/payments/'+row['_id']+'/status',headers=family['H'],json={'status':'paid'}).status_code==200
    summary=client.get('/api/v1/payments/summary',headers=family['H']).json()
    assert summary['currency']=='INR' and summary['total_paid_paise']==120 and summary['count']==1
    assert summary['totals_by_currency']['USD']['total_paid_paise']==900
    assert summary['total_collected_paise']==120 and summary['total_payments']==1
    usd=client.get('/api/v1/payments/summary',headers=family['H'],params={'currency':'usd'}).json()
    assert usd['total_paid_paise']==900 and usd['currency']=='USD'


@pytest.mark.parametrize('data',[
    {},{'unknown':{}},{'attention':[]},{'attention':{'item':{}}},
    {'behavioral':{'item':{'present':'false'}}},{'sensory':{'item':{'severity':2}}},
])
def test_assessment_does_not_complete_unmeasured_or_malformed_items(client,family,data):
    r=client.post('/api/v1/assessments',headers=family['T'],json={'child_id':family['child']['_id'],'domain_data':data})
    assert r.status_code==422,r.text
    with SessionLocal() as db:assert db.query(models.Assessment).filter_by(child_id=family['child']['_id']).count()==0


def test_assessment_proxy_and_legacy_parent_views_are_explicit(client,family):
    for score in (1,3):
        r=client.post('/api/v1/assessments',headers=family['T'],json={'child_id':family['child']['_id'],'domain_data':{'attention':{'item':{'score':score}}}})
        assert r.status_code==201,r.text
        assert r.json()['developmental_quotient_is_proxy'] is True and r.json()['has_measurements'] is True
    cid=family['child']['_id']
    progress=client.get(f'/api/v1/parent/child/{cid}/progress',headers=family['P']).json()
    assert progress['latest']['overall_score_pct']==100 and progress['previous']['overall_score_pct']==33
    assert 'sessions_by_week' in progress
    dashboard=client.get('/api/v1/parent/dashboard',headers=family['P']).json()
    assert dashboard['child']['id']==cid and dashboard['assessment']['latest']['overall_score_pct']==100
    assert dashboard['children'][0]['_id']==cid and 'sessions' in dashboard


def test_schedule_and_note_envelope_keep_parent_privacy(client,family):
    cid=family['child']['_id'];sid=dated_session(family)
    schedule=client.get(f'/api/v1/parent/child/{cid}/schedule',headers=family['P'])
    old_view=client.get(f'/api/v1/parent/child/{cid}/sessions/history',headers=family['P'],params={'view':'recurring'})
    assert schedule.status_code==200 and schedule.json()==old_view.json() and schedule.json()[0]['fromTime']=='10:00'
    envelope=client.get(f'/api/v1/parent/session/{sid}/notes',headers=family['P'],params={'view':'envelope'})
    assert envelope.status_code==200 and envelope.json()['session_id']==sid
    assert envelope.json()['notes']['homework']=='Public practice' and 'PRIVATE-SENTINEL' not in envelope.text


def test_report_includes_iso_year_and_accepts_legacy_dates(client,family):
    for year in (2024,2025):
        dated_session(family,when=datetime(year,1,3,10,tzinfo=timezone.utc))
    result=client.get('/api/v1/reports/progress',headers=family['H'],params={'child_id':family['child']['_id'],'from':'2024-01-01T00:00:00Z','to':'2025-01-04T00:00:00Z'})
    assert result.status_code==200,result.text
    weeks=result.json()['sessions_by_week']
    assert {row['year'] for row in weeks}=={2024,2025}
    assert len({row['week_label'] for row in weeks})==2


def test_legacy_goal_pause_preserves_optimistic_edit_guard(client,family):
    goal=client.post('/api/v1/goals',headers=family['T'],json={'child_id':family['child']['_id'],'title':'Synthetic goal'}).json()
    path='/api/v1/goals/'+goal['_id']
    assert client.patch(path,headers=family['T'],json={'status':'paused'}).status_code==428
    changed=client.patch(path,headers=family['T'],json={'status':'paused','expected_version':goal['version']})
    assert changed.status_code==200 and changed.json()['status']=='paused'
