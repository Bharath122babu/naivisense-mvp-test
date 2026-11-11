from datetime import date, datetime, timedelta, timezone

from app import models
from app.db import SessionLocal
from test_v1_connections import _center, _headers


def test_progress_filters_centre_calendar_days_and_only_counts_logged_work(client):
    center = _center(client, '6')
    head = _headers(center['accessToken'])
    center_id = center['user']['_id']
    response = client.post('/api/v1/users/parents', headers=head, json={
        'name': 'Report Parent', 'phone': '+919800006602', 'password': 'AuditPass123!',
    })
    assert response.status_code == 201, response.text
    parent_id = response.json()['_id']
    therapist = client.post('/api/v1/users/therapists', headers=head, json={
        'name': 'Report Therapist', 'phone': '+919800006603', 'password': 'AuditPass123!',
    })
    assert therapist.status_code == 201, therapist.text
    therapist_id = therapist.json()['_id']
    response = client.post('/api/v1/children', headers=head, json={
        'name': 'Report Child', 'dob': '2018-01-05', 'gender': 'girl',
        'parent_id': parent_id, 'diagnosis': ['ASD'], 'severity': 'mild',
        'therapy_targets': ['speech'], 'therapists': [{
            'therapist_id': therapist_id, 'therapy_type': 'speech',
            'schedule': [{'enrollment_mode': 'offline', 'days': [1], 'from_time': '10:00', 'to_time': '11:00'}],
        }],
    })
    assert response.status_code == 201, response.text
    child_id = response.json()['_id']
    with SessionLocal() as db:
        # Jan 5 in India begins at Jan 4 18:30 UTC and ends at Jan 5 18:30 UTC.
        for i, instant in enumerate([
            '2030-01-04T18:29:00+00:00', '2030-01-04T18:30:00+00:00',
            '2030-01-05T18:29:00+00:00', '2030-01-05T18:30:00+00:00',
        ]):
            start = datetime.fromisoformat(instant)
            db.add(models.Session(center_id=center_id, child_id=child_id,
                therapist_id=center_id, scheduled_at=start, end_at=start + timedelta(minutes=1),
                type='speech', status='completed', notes={'attention_score': i + 1}))
        plan = models.HomePlan(center_id=center_id, child_id=child_id, therapist_id=center_id,
            title='Test work', start_date=datetime(2030, 1, 1, tzinfo=timezone.utc),
            end_date=datetime(2030, 2, 1, tzinfo=timezone.utc))
        db.add(plan); db.flush()
        for i, (day, status) in enumerate([(4, 'approved'), (5, 'approved'), (5, 'completed'), (6, 'approved')]):
            db.add(models.HomeTaskLog(center_id=center_id, child_id=child_id,
                home_plan_id=plan.id, task_id=f'task-{i}', logged_by=parent_id,
                log_date=date(2030, 1, day), status=status))
        # An attendance approval is not a homework/meal approval.
        db.add(models.Verification(center_id=center_id, child_id=child_id,
            log_id='a' * 24, log_type='attendance', status='approved'))
        db.commit()
    report = client.get('/api/v1/reports/progress', headers=head,
        params={'childId': child_id, 'from': '2030-01-05', 'to': '2030-01-05'})
    assert report.status_code == 200, report.text
    data = report.json()
    assert sum(w['total'] for w in data['sessions_by_week']) == 2
    assert data['sessions_by_week'][0]['avg_attention'] == 2.5
    assert data['compliance'] == {'total_logged': 2, 'approved': 1, 'percentage': 50.0}
    for params in [ {'from': 'wrong'}, {'from': '2030-01-06', 'to': '2030-01-05'} ]:
        assert client.get('/api/v1/reports/progress', headers=head,
            params={'childId': child_id, **params}).status_code == 422
    all_time = client.get('/api/v1/reports/progress', headers=head, params={'childId': child_id}).json()
    assert sum(w['total'] for w in all_time['sessions_by_week']) == 4
    assert all_time['compliance'] == {'total_logged': 4, 'approved': 3, 'percentage': 75.0}

    with SessionLocal() as db:
        approved_log=db.query(models.HomeTaskLog).filter_by(child_id=child_id,task_id='task-1').one()
        completed_log=db.query(models.HomeTaskLog).filter_by(child_id=child_id,task_id='task-2').one()
        db.add(models.Verification(center_id=center_id,child_id=child_id,log_id=completed_log.id,log_type='home',status='approved'))
        db.commit()
        reviewed=client.get('/api/v1/reports/progress',headers=head,
            params={'childId':child_id,'from':'2030-01-05','to':'2030-01-05'}).json()
        assert reviewed['compliance']=={'total_logged':2,'approved':2,'percentage':100.0}
        db.add(models.Verification(center_id=center_id,child_id=child_id,log_id=approved_log.id,log_type='home',status='rejected'))
        db.commit()
    # Canonical verification wins over stale raw status in either direction,
    # and the report still filters by the log date rather than review date.
    reviewed=client.get('/api/v1/reports/progress',headers=head,
        params={'childId':child_id,'from':'2030-01-05','to':'2030-01-05'}).json()
    assert reviewed['compliance']=={'total_logged':2,'approved':1,'percentage':50.0}
