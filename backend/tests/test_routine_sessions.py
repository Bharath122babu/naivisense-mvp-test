"""Routine scheduling and child-card regressions, using synthetic records."""
from datetime import datetime, timedelta, timezone
import json

import pytest

from app import models, serializers
from app.db import SessionLocal
from app.security import decrypt_secret
from test_backend import bootstrap


@pytest.mark.parametrize('weekday',range(7))
def test_booking_uses_app_sunday_zero_weekdays_in_centre_timezone(client,family,weekday):
    # Sunday midnight UTC is Sunday morning in India; dates remain in the future.
    sunday=datetime(2036,4,6,4,tzinfo=timezone.utc)
    assert sunday.weekday()==6
    start=sunday+timedelta(days=weekday)
    with SessionLocal() as db:
        db.add(models.SessionTiming(center_id=family['center']['id'],therapist_id=family['therapist']['_id'],
            day=weekday,from_time='09:00',to_time='11:00',mode='offline',capacity=1))
        db.commit()
    response=client.post('/api/v1/sessions',headers=family['T'],json=session_body(family,start.isoformat()))
    assert response.status_code==201,response.text
    wrong_day=client.post('/api/v1/sessions',headers=family['T'],json=session_body(family,(start+timedelta(days=1)).isoformat()))
    assert wrong_day.status_code==409 and wrong_day.json()['error']['code']=='OUTSIDE_AVAILABILITY'


@pytest.fixture
def family(client):
    return bootstrap(client, 'Routine')


def session_body(family, scheduled_at):
    return {
        'child_id': family['child']['_id'],
        'scheduled_at': scheduled_at,
        'duration_min': 45,
        'type': 'speech',
        'mode': 'offline',
    }


@pytest.mark.parametrize('scheduled_at', [
    '2036-04-01T10:00:00Z',
    '2036-04-01T15:30:00+05:30',
    '2036-04-01T06:00:00-04:00',
])
def test_session_reload_preserves_the_scheduled_instant(client, family, scheduled_at):
    created = client.post('/api/v1/sessions', headers=family['T'],
                          json=session_body(family, scheduled_at))
    assert created.status_code == 201, created.text
    session_id = created.json()['_id']
    reloaded = client.get('/api/v1/sessions', headers=family['T'],
                          params={'childId': family['child']['_id']})
    assert reloaded.status_code == 200
    saved = next(row for row in reloaded.json() if row['_id'] == session_id)
    expected = datetime(2036, 4, 1, 10, tzinfo=timezone.utc)
    for row in (created.json(), saved):
        assert datetime.fromisoformat(row['scheduled_at']) == expected
        assert datetime.fromisoformat(row['end_at']) == expected + timedelta(minutes=45)


@pytest.mark.parametrize('first,second', [
    ('2036-04-01T10:00:00Z', '2036-04-01T15:45:00+05:30'),
    ('2036-04-01T15:30:00+05:30', '2036-04-01T10:15:00Z'),
])
def test_equivalent_timezones_cannot_bypass_booking_conflicts(client, family, first, second):
    created = client.post('/api/v1/sessions', headers=family['T'],
                          json=session_body(family, first))
    assert created.status_code == 201, created.text
    conflict = client.post('/api/v1/sessions', headers=family['T'],
                           json=session_body(family, second))
    assert conflict.status_code == 409, conflict.text
    assert conflict.json()['error']['code'] == 'SESSION_CONFLICT'


@pytest.mark.parametrize('changes,hour', [
    ({'duration_min': 60}, 10),
    ({'scheduled_at': '2036-04-01T16:30:00+05:30'}, 11),
])
def test_session_edit_and_notification_preserve_the_instant(client, family, changes, hour):
    created = client.post('/api/v1/sessions', headers=family['T'],
                          json=session_body(family, '2036-04-01T10:00:00Z'))
    assert created.status_code == 201
    session_id = created.json()['_id']
    edited = client.patch('/api/v1/sessions/' + session_id, headers=family['T'], json=changes)
    assert edited.status_code == 200, edited.text
    expected = datetime(2036, 4, 1, hour, tzinfo=timezone.utc)
    assert datetime.fromisoformat(edited.json()['scheduled_at']) == expected
    with SessionLocal() as db:
        messages = db.query(models.Job).filter(
            models.Job.kind == 'realtime',
            models.Job.dedupe_key.like('session:' + session_id + ':%'),
        ).order_by(models.Job.created_at.desc()).limit(2).all()
        assert len(messages) == 2
        for message in messages:
            payload = json.loads(decrypt_secret(message.payload_encrypted))
            assert datetime.fromisoformat(payload['data']['scheduled_at']) == expected


@pytest.mark.parametrize('scheduled_at', [
    '0001-01-01T00:00:00+01:00',
    '9999-12-31T23:59:59-01:00',
])
def test_out_of_range_utc_instant_is_validation_error(client, family, scheduled_at):
    response = client.post('/api/v1/sessions', headers=family['T'],
                           json=session_body(family, scheduled_at))
    assert response.status_code == 422, response.text
    assert response.json()['error']['code'] == 'VALIDATION_ERROR'


def test_child_upcoming_sessions_exclude_past_before_applying_limit(client, family):
    now = datetime.now(timezone.utc)
    with SessionLocal() as db:
        future_ids = []
        for delta, status in [(timedelta(days=-day), 'scheduled') for day in range(1, 12)] + [
            (timedelta(minutes=-5), 'scheduled'),
            (timedelta(days=1), 'scheduled'),
            (timedelta(days=2), 'cancelled'),
        ]:
            start = now + delta
            row = models.Session(
                center_id=family['center']['id'], child_id=family['child']['_id'],
                therapist_id=family['therapist']['_id'], scheduled_at=start,
                end_at=start + timedelta(minutes=45), type='speech', mode='offline',
                duration_min=45, status=status,
            )
            db.add(row)
            db.flush()
            if status == 'scheduled' and row.end_at >= now:
                future_ids.append(row.id)
        db.commit()

    for path in ('/api/v1/children', '/api/v1/children/' + family['child']['_id']):
        response = client.get(path, headers=family['H'])
        assert response.status_code == 200
        child = response.json()[0] if isinstance(response.json(), list) else response.json()
        sessions = child['therapists'][0]['upcoming_sessions']
        assert [row['session_id'] for row in sessions] == future_ids
        assert all(datetime.fromisoformat(row['scheduled_at']).tzinfo is not None for row in sessions)


@pytest.mark.parametrize('birthday,today,expected', [
    (datetime(2020, 10, 3), datetime(2026, 10, 2), 5),
    (datetime(2020, 10, 3), datetime(2026, 10, 3), 6),
    (datetime(2020, 10, 3), datetime(2026, 10, 4), 6),
    (datetime(2020, 2, 29), datetime(2026, 2, 28), 5),
    (datetime(2020, 2, 29), datetime(2026, 3, 1), 6),
])
def test_child_age_changes_on_calendar_birthday(client, family, monkeypatch, birthday, today, expected):
    class FixedDateTime(datetime):
        @classmethod
        def now(cls, tz=None):
            return today.replace(tzinfo=tz)

    monkeypatch.setattr(serializers, 'datetime', FixedDateTime)
    with SessionLocal() as db:
        child = db.get(models.Child, family['child']['_id'])
        child.dob = birthday
        result = serializers.child_dict(db, child, assignments=[], upcoming={})
        assert result['age_years'] == expected
