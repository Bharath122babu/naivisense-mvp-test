from calendar_fixtures import calendar_payload
"""Real booking/intents on disposable data; providers are never contacted."""
from dataclasses import replace
from datetime import date, datetime, timedelta, timezone
from types import SimpleNamespace
from zoneinfo import ZoneInfo

import pytest

from app import models
from app.config import Settings, get_settings
from app.db import SessionLocal
from app.services import recurrence
from app.services.center_time import aware
from test_backend import bootstrap, _counter


@pytest.fixture
def family(client):
    return bootstrap(client, 'Routine repair')


@pytest.fixture
def enabled(monkeypatch, family):
    monkeypatch.setattr(recurrence, 'get_settings',
        lambda: replace(get_settings(), auto_schedule_recurring_sessions=True))
    return family


def routine(family, *, now=None, mode='offline', duration=30):
    now = now or datetime.now(timezone.utc)
    local = aware(now).astimezone(ZoneInfo('Asia/Kolkata'))
    day = local.date() + timedelta(days=1)
    start = datetime.combine(day, datetime.min.time(), local.tzinfo).replace(hour=10)
    schedule = [{'enrollment_mode': mode, 'days': [(day.weekday()+1)%7],
                 'from_time': '10:00', 'to_time': '11:00'}]
    with SessionLocal() as db:
        assignment = db.query(models.ChildTherapist).filter_by(child_id=family['child']['_id']).one()
        assignment.schedule = schedule
        db.get(models.TherapistProfile, family['therapist']['_id']).session_duration = duration
        db.commit()
    return start.astimezone(timezone.utc), schedule


def reserve(family, *, now=None):
    with SessionLocal() as db:
        result = recurrence.ensure_next_sessions(db, db.get(models.Child, family['child']['_id']),
            db.get(models.User, family['center']['id']), now=now)
        db.commit()
        return result


def new_child(family, schedule):
    return {'name': 'Routine newborn record', 'dob': '2020-01-01', 'gender': 'girl',
        'diagnosis': ['asd'], 'therapy_targets': ['speech'], 'severity': 'mild',
        'parent_id': family['parent']['_id'], 'therapists': [{
            'therapist_id': family['therapist']['_id'], 'therapy_type': 'speech', 'schedule': schedule}]}


def test_recurring_scheduling_is_enabled_by_default_and_can_be_disabled(monkeypatch):
    monkeypatch.delenv('AUTO_SCHEDULE_RECURRING_SESSIONS',raising=False)
    assert Settings().auto_schedule_recurring_sessions is True
    monkeypatch.setenv('AUTO_SCHEDULE_RECURRING_SESSIONS','false')
    assert Settings().auto_schedule_recurring_sessions is False


def test_enrollment_reserves_real_local_slot_and_retry_keeps_one(client, enabled):
    expected, schedule = routine(enabled, duration=30)
    headers = enabled['H'] | {'Idempotency-Key': 'new-child-recurring'}
    body = new_child(enabled, schedule)
    first = client.post('/api/v1/children', headers=headers, json=body)
    second = client.post('/api/v1/children', headers=headers, json=body)
    assert first.status_code == second.status_code == 201, first.text
    assert first.json() == second.json()
    result = first.json()['recurrence']['assignments'][0]
    assert result['status'] == 'scheduled'
    assert datetime.fromisoformat(result['scheduled_at']) == expected
    with SessionLocal() as db:
        rows = db.query(models.Session).filter_by(child_id=first.json()['_id']).all()
        assert len(rows) == 1
        s = rows[0]
        assert s.duration_min == 30 and s.mode == 'offline' and s.meeting_link is None
        assert aware(s.end_at)-aware(s.scheduled_at) == timedelta(minutes=30)
        assert db.query(models.Notification).filter_by(user_id=enabled['parent']['_id'], type='session').count() == 1
        assert db.query(models.Job).filter(models.Job.dedupe_key.like('session:'+s.id+':%')).count() == 2


def test_notes_completion_schedules_once_and_repeated_edits_do_not_duplicate(client, enabled):
    expected, _ = routine(enabled)
    with SessionLocal() as db:
        start = datetime.now(timezone.utc)-timedelta(hours=2)
        s = models.Session(center_id=enabled['center']['id'], child_id=enabled['child']['_id'],
            therapist_id=enabled['therapist']['_id'], scheduled_at=start,
            end_at=start+timedelta(minutes=30), type='speech', mode='offline', status='scheduled')
        db.add(s); db.commit(); sid = s.id
    path = f'/api/v1/session-notes/{sid}/notes'
    saved = client.post(path, headers=enabled['T'], json={'notes': 'Private clinician observation'})
    assert saved.status_code == 200, saved.text
    assert saved.json()['recurrence']['assignments'][0]['status'] == 'scheduled'
    assert client.patch(path, headers=enabled['T'], json={'homework': 'Published exercise'}).status_code == 200
    repeated = client.post(path, headers=enabled['T'], json={'notes': 'Private corrected observation'})
    assert repeated.status_code == 200 and repeated.json()['recurrence']['assignments'][0]['status'] == 'existing'
    with SessionLocal() as db:
        upcoming = db.query(models.Session).filter_by(child_id=enabled['child']['_id'], status='scheduled').all()
        assert len(upcoming) == 1 and aware(upcoming[0].scheduled_at) == expected


def test_missing_weekly_hours_preserves_completed_notes_and_reports_blocked_next_booking(client, enabled, monkeypatch):
    import app.config as config
    routine(enabled)
    current=get_settings()
    monkeypatch.setattr(config,'get_settings',lambda:replace(current,require_explicit_availability=True))
    with SessionLocal() as db:
        start=datetime.now(timezone.utc)-timedelta(hours=2)
        row=models.Session(center_id=enabled['center']['id'],child_id=enabled['child']['_id'],
            therapist_id=enabled['therapist']['_id'],scheduled_at=start,
            end_at=start+timedelta(minutes=30),type='speech',mode='offline',status='scheduled')
        db.add(row);db.commit();ident=row.id;version=row.updated_at.isoformat()
    saved=client.post(f'/api/v1/session-notes/{ident}/notes',headers=enabled['T'],
        json={'notes':'Completed care observation','expected_edit_version':version})
    assert saved.status_code==200,saved.text
    result=saved.json()['recurrence']
    assert result['status']=='attention_required'
    assert result['assignments'][0]['code']=='AVAILABILITY_NOT_CONFIGURED'
    with SessionLocal() as db:
        row=db.get(models.Session,ident)
        assert row.status=='completed' and row.notes['notes']=='Completed care observation'
        assert db.query(models.Session).filter_by(child_id=row.child_id,status='scheduled').count()==0


def test_missing_weekly_hours_preserves_enrollment_and_reports_blocked_booking(client, enabled, monkeypatch):
    import app.config as config
    _,schedule=routine(enabled)
    current=get_settings()
    monkeypatch.setattr(config,'get_settings',lambda:replace(current,require_explicit_availability=True))
    response=client.post('/api/v1/children',headers=enabled['H'],json=new_child(enabled,schedule))
    assert response.status_code==201,response.text
    result=response.json()['recurrence']
    assert result['status']=='attention_required'
    assert result['assignments'][0]['code']=='AVAILABILITY_NOT_CONFIGURED'
    with SessionLocal() as db:
        child=db.get(models.Child,response.json()['_id'])
        assert child is not None
        assert db.query(models.Session).filter_by(child_id=child.id).count()==0


def test_manual_future_booking_satisfies_routine_without_being_replaced(client, enabled):
    expected, _ = routine(enabled)
    manual = expected+timedelta(days=2)
    with SessionLocal() as db:
        s = models.Session(center_id=enabled['center']['id'], child_id=enabled['child']['_id'],
            therapist_id=enabled['therapist']['_id'], scheduled_at=manual,
            end_at=manual+timedelta(minutes=30), type='speech', status='scheduled')
        db.add(s); db.commit(); sid=s.id
    result=reserve(enabled)['assignments'][0]
    assert result['status']=='existing' and result['session_id']==sid
    with SessionLocal() as db:
        assert db.query(models.Session).filter_by(child_id=enabled['child']['_id']).count()==1


@pytest.mark.parametrize('conflict', ['clinician', 'child'])
def test_next_candidate_skips_child_and_clinician_overlap(client, enabled, conflict):
    expected, _=routine(enabled)
    with SessionLocal() as db:
        child=db.get(models.Child,enabled['child']['_id'])
        other=models.Child(center_id=child.center_id,parent_id=child.parent_id,name='Other routine child',
            dob=child.dob,gender='boy')
        db.add(other);db.flush()
        db.add(models.Session(center_id=child.center_id,
            child_id=other.id if conflict=='clinician' else child.id,
            therapist_id=enabled['therapist']['_id'] if conflict=='clinician' else enabled['center']['id'],
            scheduled_at=expected,end_at=expected+timedelta(minutes=45),type='ot',status='scheduled'))
        db.commit()
    result=reserve(enabled)['assignments'][0]
    assert result['status']=='scheduled'
    assert datetime.fromisoformat(result['scheduled_at'])==expected+timedelta(days=7)


def test_missing_calendar_warns_without_losing_enrollment_or_completed_notes(client, enabled):
    _, schedule=routine(enabled,mode='online')
    created=client.post('/api/v1/children',headers=enabled['H'],json=new_child(enabled,schedule))
    assert created.status_code==201,created.text
    assert created.json()['recurrence']['status']=='ready'
    assert created.json()['recurrence']['assignments'][0]['status']=='scheduled'
    with SessionLocal() as db:
        assert db.get(models.Child,created.json()['_id']) is not None
        assert db.query(models.Session).filter_by(child_id=created.json()['_id'],calendar_sync_status='not_connected',meeting_link=None).count()==1
        now=datetime.now(timezone.utc)
        old=models.Session(center_id=enabled['center']['id'],child_id=enabled['child']['_id'],
            therapist_id=enabled['therapist']['_id'],scheduled_at=now-timedelta(hours=2),
            end_at=now-timedelta(hours=1),type='speech',mode='online',status='scheduled')
        db.add(old);db.commit();sid=old.id
    saved=client.post(f'/api/v1/session-notes/{sid}/notes',headers=enabled['T'],json={'homework':'Published guidance'})
    assert saved.status_code==200 and saved.json()['data']['status']=='completed'
    assert saved.json()['recurrence']['assignments'][0]['status'] in {'scheduled','existing'}
    with SessionLocal() as db:
        assert db.get(models.Session,sid).notes['homework']=='Published guidance'


def test_online_recurrence_queues_real_calendar_intent_without_invented_meet(client, enabled):
    routine(enabled,mode='online')
    with SessionLocal() as db:
        db.get(models.CenterProfile,enabled['center']['id']).google_refresh_token_encrypted='synthetic-only-not-used'
        db.commit()
    result=reserve(enabled)['assignments'][0]
    assert result['status']=='scheduled' and result['mode']=='online'
    with SessionLocal() as db:
        s=db.get(models.Session,result['session_id'])
        assert s.meeting_link is None and s.calendar_sync_status=='pending' and s.calendar_provider=='google'
        assert db.query(models.Job).filter_by(dedupe_key='calendar:'+s.id).count()==1


def test_assignment_update_schedules_new_therapy_with_deduplicated_notifications(client, enabled):
    _, schedule=routine(enabled)
    payload={'therapists':[{'therapist_id':enabled['therapist']['_id'],'therapy_type':'speech','schedule':schedule}]}
    path='/api/v1/children/'+enabled['child']['_id']
    first=client.patch(path,headers=enabled['H'],json=payload)
    second=client.patch(path,headers=enabled['H'],json=payload)
    assert first.status_code==second.status_code==200,first.text
    assert first.json()['recurrence']['assignments'][0]['status']=='scheduled'
    assert second.json()['recurrence']['assignments'][0]['status']=='existing'
    with SessionLocal() as db:
        assert db.query(models.Session).filter_by(child_id=enabled['child']['_id']).count()==1
        assert db.query(models.Notification).filter_by(user_id=enabled['parent']['_id'],type='session').count()==1


def test_booking_and_delivery_intents_roll_back_with_original_write(client,enabled):
    routine(enabled)
    with SessionLocal() as db:
        child=db.get(models.Child,enabled['child']['_id'])
        actor=db.get(models.User,enabled['center']['id'])
        result=recurrence.ensure_next_sessions(db,child,actor)
        sid=result['assignments'][0]['session_id']
        assert db.get(models.Session,sid) is not None
        db.rollback()
    with SessionLocal() as db:
        assert db.get(models.Session,sid) is None
        assert db.query(models.Job).filter(models.Job.dedupe_key.like('session:'+sid+':%')).count()==0
        assert db.query(models.Notification).filter(models.Notification.data['session_id'].as_string()==sid).count()==0


def test_each_active_therapy_assignment_receives_one_next_slot(client,enabled):
    expected,_=routine(enabled)
    other=expected.astimezone(ZoneInfo('Asia/Kolkata'))+timedelta(days=1)
    with SessionLocal() as db:
        db.add(models.ChildTherapist(child_id=enabled['child']['_id'],therapist_id=enabled['therapist']['_id'],
            therapy_type='ot',schedule=[{'days':[(other.weekday()+1)%7],'from_time':'10:00','to_time':'11:00',
                                       'enrollment_mode':'offline'}]))
        db.commit()
    assert [r['status'] for r in reserve(enabled)['assignments']]==['scheduled','scheduled']
    assert [r['status'] for r in reserve(enabled)['assignments']]==['existing','existing']
    with SessionLocal() as db:
        assert db.query(models.Session).filter_by(child_id=enabled['child']['_id']).count()==2


def test_mode_specific_availability_and_unsupported_group_capacity(client,family):
    expected,_=routine(family)
    local=expected.astimezone(ZoneInfo('Asia/Kolkata'))
    data={'day':(local.weekday()+1)%7,'from_time':'09:00','to_time':'12:00','mode':'offline','capacity':1}
    created=client.post('/api/v1/session-timings',headers=family['T'],json=data)
    assert created.status_code==200,created.text
    body={'child_id':family['child']['_id'],'scheduled_at':expected.isoformat(),'type':'speech','mode':'online'}
    denied=client.post('/api/v1/sessions',headers=family['T'],json=body)
    assert denied.status_code==409 and denied.json()['error']['code']=='OUTSIDE_AVAILABILITY'
    good=client.post('/api/v1/sessions',headers=family['T'],json={**body,'mode':'offline'})
    assert good.status_code==201,good.text
    assert client.patch('/api/v1/sessions/'+good.json()['_id'],headers=family['T'],json={'mode':'online'}).status_code==409
    late=expected+timedelta(hours=1,minutes=15,seconds=30)
    assert client.post('/api/v1/sessions',headers=family['T'],json={**body,'mode':'offline',
        'scheduled_at':late.isoformat(),'duration_min':45}).json()['error']['code']=='OUTSIDE_AVAILABILITY'
    for response in [client.post('/api/v1/session-timings',headers=family['T'],json={**data,'capacity':2}),
                     client.patch('/api/v1/session-timings/'+created.json()['_id'],headers=family['T'],json={'capacity':2})]:
        assert response.status_code==422 and response.json()['error']['code']=='UNSUPPORTED_CAPACITY'


def test_bounded_search_reports_conflicts_instead_of_creating_overlaps(client,enabled):
    expected,_=routine(enabled)
    with SessionLocal() as db:
        for week in range(7):
            start=expected+timedelta(weeks=week)
            db.add(models.Session(center_id=enabled['center']['id'],child_id=enabled['child']['_id'],
                therapist_id=enabled['therapist']['_id'],scheduled_at=start,end_at=start+timedelta(minutes=30),
                type='ot',status='scheduled'))
        db.commit()
    result=reserve(enabled)
    assert result['lookahead_days']==42 and result['status']=='attention_required'
    assert result['assignments'][0]['code']=='SESSION_CONFLICT'
    with SessionLocal() as db:
        assert db.query(models.Session).filter_by(child_id=enabled['child']['_id'],type='speech').count()==0


def test_nonexistent_dst_routine_does_not_shift_its_wall_clock_time():
    assignment=SimpleNamespace(schedule=[{'days':[0],'from_time':'02:30','to_time':'04:00','enrollment_mode':'offline'}])
    slots=recurrence._starts(assignment,ZoneInfo('America/New_York'),datetime(2026,3,7,tzinfo=timezone.utc),30)
    assert slots
    assert all(start.astimezone(ZoneInfo('America/New_York')).hour==2 for start,_,_ in slots)
    assert not any(start.astimezone(ZoneInfo('America/New_York')).date()==date(2026,3,8) for start,_,_ in slots)


def test_legacy_malformed_routine_is_skipped_without_failing_original_write():
    assignment=SimpleNamespace(schedule=[None,{}, {'days':None}, {'days':[0],'from_time':'invalid'}])
    assert recurrence._starts(assignment,ZoneInfo('Asia/Kolkata'),datetime.now(timezone.utc),30)==[]


@pytest.mark.parametrize('field,value',[
    ('home_context',{'screen_time_hours':25}),('home_context',{'screen_time_hours':'2'}),
    ('home_context',{'play_type':'unsupported'}),('medical',{'birth_history':'unsupported'}),
    ('medical',{'milestones_delay':'false'}),('medical',{'current_medications':[123]}),
    ('functional_baseline',{'attention_span_mins':121}),('functional_baseline',{'communication_level':'unsupported'}),
    ('previous_therapy',{'duration_months':-1}),('previous_therapy',{'had_therapy':'yes'}),
    ('consent_record',{'allow_external_ai':'false'}),
])
def test_known_nested_care_fields_reject_invalid_semantics_on_create_and_patch(client,family,field,value):
    _,schedule=routine(family)
    created=client.post('/api/v1/children',headers=family['H'],json={**new_child(family,schedule),field:value})
    patched=client.patch('/api/v1/children/'+family['child']['_id'],headers=family['H'],json={field:value})
    assert created.status_code==patched.status_code==422,(created.text,patched.text)


def test_valid_care_fields_and_extensible_record_context_are_preserved(client,family):
    body={'medical':{'birth_history':'normal','milestones_delay':False,'current_medications':['Reviewed medicine'],
                     'allergies':['nut'],'conditions':['Synthetic context']},
          'home_context':{'screen_time_hours':1.5,'play_type':'guided','language_at_home':'Kannada'},
          'functional_baseline':{'communication_level':'phrases','attention_span_mins':15},
          'previous_therapy':{'had_therapy':True,'duration_months':12,'types':['speech']}}
    result=client.patch('/api/v1/children/'+family['child']['_id'],headers=family['H'],json=body)
    assert result.status_code==200,result.text
    for field,value in body.items():assert result.json()[field]==value


def _synced_online_session(family):
    with SessionLocal() as db:
        db.get(models.CenterProfile,family['center']['id']).google_refresh_token_encrypted='synthetic-provider-state'
        start=datetime.now(timezone.utc)+timedelta(days=3)
        s=models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],
            therapist_id=family['therapist']['_id'],scheduled_at=start,end_at=start+timedelta(minutes=45),
            type='speech',mode='online',status='scheduled',calendar_provider='google',calendar_event_id='existing-event',
            calendar_version=2,calendar_sync_status='synced',meeting_link='https://meet.google.com/synthetic')
        db.add(s);db.commit();return s.id


def test_guardian_reassignment_reconciles_calendar_attendees_once(client,family,monkeypatch,calendar_remote):
    from app.services import jobs,google_calendar
    sid=_synced_online_session(family)
    number=next(_counter)
    invited=client.post('/api/v1/users/parents',headers=family['H'],json={
        'name':'Replacement guardian','phone':f'+91977700{number:04d}',
        'email':f'replacement{number}@example.test','password':'strongpass123'})
    assert invited.status_code==201,invited.text
    parent=invited.json()
    path='/api/v1/children/'+family['child']['_id']
    changed=client.patch(path,headers=family['H'],json={'parent_id':parent['_id']})
    assert changed.status_code==200,changed.text
    with SessionLocal() as db:
        s=db.get(models.Session,sid)
        assert s.calendar_version==3 and s.calendar_sync_status=='pending'
        assert db.query(models.Job).filter_by(dedupe_key='calendar:'+sid).count()==1
    assert client.get(path,headers=family['P']).status_code==403
    assert client.patch(path,headers=family['H'],json={'parent_id':parent['_id']}).status_code==200
    assert client.patch(path,headers=family['H'],json={'nickname':'A new nickname'}).status_code==200
    with SessionLocal() as db:assert db.get(models.Session,sid).calendar_version==3
    captured=[]
    monkeypatch.setattr(google_calendar,'create_event',lambda *a,**kw:{'id':kw['event_id']})
    def update_event(db,center,event,body,**kwargs):
        captured.extend(a['email'] for a in body['attendees'])
        return {'hangoutLink':'https://meet.google.com/current'}
    monkeypatch.setattr(google_calendar,'update_event',update_event)
    jobs._calendar(calendar_payload(sid,3))
    assert parent['email'] in captured and family['parent']['email'] not in captured


@pytest.mark.parametrize('remove_clinician',[False,True])
def test_removed_therapy_or_clinician_cancels_future_event_without_rebooking_old_pair(client,enabled,monkeypatch,remove_clinician,calendar_remote):
    from app.services import jobs,google_calendar
    sid=_synced_online_session(enabled)
    _,schedule=routine(enabled)
    tid=enabled['therapist']['_id']
    if remove_clinician:
        number=next(_counter)
        created=client.post('/api/v1/users/therapists',headers=enabled['H'],json={
            'name':'Replacement clinician','phone':f'+91977800{number:04d}','password':'strongpass123'})
        assert created.status_code==201,created.text
        tid=created.json()['_id']
    new_type='speech' if remove_clinician else 'ot'
    response=client.patch('/api/v1/children/'+enabled['child']['_id'],headers=enabled['H'],json={
        'therapists':[{'therapist_id':tid,'therapy_type':new_type,'schedule':schedule}]})
    assert response.status_code==200,response.text
    with SessionLocal() as db:
        old=db.get(models.Session,sid)
        assert old.status=='cancelled' and old.meeting_link is None
        assert old.calendar_version==3 and old.calendar_sync_status=='cancellation_pending'
        assert db.query(models.Session).filter_by(child_id=enabled['child']['_id'],
            therapist_id=enabled['therapist']['_id'],type='speech',status='scheduled').count()==0
        assert db.query(models.Session).filter_by(child_id=enabled['child']['_id'],
            therapist_id=tid,type=new_type,status='scheduled').count()==1
    removed=[]
    monkeypatch.setattr(google_calendar,'delete_event',lambda db,center,event,**kwargs:removed.append(event))
    jobs._calendar(calendar_payload(sid,3))
    assert removed==['existing-event']


def test_guardian_change_keeps_calendar_cleanup_intent_when_provider_disconnected(client,family):
    sid=_synced_online_session(family)
    with SessionLocal() as db:
        db.get(models.CenterProfile,family['center']['id']).google_refresh_token_encrypted=None
        old=db.get(models.User,family['parent']['_id'])
        replacement=models.User(center_id=old.center_id,role='parent',name='New guardian',
            phone=f'+91977900{next(_counter):04d}',password_hash='!invite')
        db.add(replacement);db.commit();parent_id=replacement.id
    response=client.patch('/api/v1/children/'+family['child']['_id'],headers=family['H'],json={'parent_id':parent_id})
    assert response.status_code==200,response.text
    with SessionLocal() as db:
        assert db.get(models.Child,family['child']['_id']).parent_id==parent_id
        assert db.get(models.Session,sid).calendar_version==3
        assert db.query(models.Job).filter_by(dedupe_key='calendar:'+sid,status='pending').count()==1
    from app.services import jobs
    from app.errors import AppError
    with pytest.raises(AppError) as error:
        jobs._calendar({'session_id':sid,'version':3})
    assert error.value.code=='GOOGLE_NOT_CONNECTED'
    with SessionLocal() as db:assert db.get(models.Session,sid).calendar_version==3
