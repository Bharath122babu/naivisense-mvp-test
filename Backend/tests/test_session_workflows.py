from datetime import datetime,timedelta,timezone
import pytest
from app import models
from app.db import SessionLocal
from test_backend import bootstrap

@pytest.fixture
def family(client):return bootstrap(client,'Session workflow')

def test_private_draft_conflicts_preserve_newer_editor(client,family):
    sid=session(family,'scheduled');path=f'/api/v1/sessions/{sid}/note-draft'
    base=client.get('/api/v1/sessions/'+sid,headers=family['T']).json()['updated_at']
    first=client.put(path,headers=family['T'],json={'notes':'First editor','expected_draft_version':'none','expected_edit_version':base})
    assert first.status_code==200,first.text
    version=first.json()['draft_version']
    newer=client.put(path,headers=family['T'],json={'notes':'Newer editor','expected_draft_version':version,'expected_edit_version':base})
    assert newer.status_code==200,newer.text
    for result in (
        client.put(path,headers=family['T'],json={'notes':'Stale overwrite','expected_draft_version':version}),
        client.delete(path,headers={**family['T'],'If-Match':version}),
        client.post(f'/api/v1/session-notes/{sid}/notes',headers=family['T'],json={'notes':'Stale final notes','expected_draft_version':version,'expected_edit_version':base}),
    ):
        assert result.status_code==409,result.text
    assert client.get(path,headers=family['T']).json()['data']['notes']=='Newer editor'
    saved=client.post(f'/api/v1/session-notes/{sid}/notes',headers=family['T'],json={'notes':'Final private notes','publish_to_parent':False,'expected_draft_version':newer.json()['draft_version'],'expected_edit_version':base})
    assert saved.status_code==200,saved.text
    assert client.get(path,headers=family['T']).json()['data'] is None
    assert client.get('/api/v1/sessions/'+sid,headers=family['P']).json()['notes'] is None


def test_follow_up_stale_edits_cannot_reopen_resolution(client,family):
    sid=session(family,'completed');path=f'/api/v1/sessions/{sid}/follow-up'
    base=client.get('/api/v1/sessions/'+sid,headers=family['H']).json()['updated_at']
    data={'owner_id':family['therapist']['_id'],'due_at':(datetime.now(timezone.utc)+timedelta(days=1)).isoformat(),'expected_edit_version':base}
    assigned=client.patch(path,headers=family['H'],json=data)
    assert assigned.status_code==200,assigned.text
    resolved=client.patch(path,headers=family['T'],json={**data,'status':'resolved','resolution':'Spoke with parent','expected_edit_version':assigned.json()['updated_at']})
    assert resolved.status_code==200,resolved.text
    assert client.patch(path,headers=family['H'],json=data).status_code==409
    with SessionLocal() as db:
        assert db.get(models.Session,sid).follow_up_status=='resolved'
        notices=db.query(models.Notification).filter_by(user_id=family['therapist']['_id'],type='session_follow_up').all()
        assert any(n.title=='Session follow-up resolved' for n in notices)


def test_pending_checkin_matches_allowed_window(client,family):
    now=datetime.now(timezone.utc);ids={}
    with SessionLocal() as db:
        for label,status,start,end in (
            ('early','scheduled',now+timedelta(minutes=20),now+timedelta(minutes=65)),
            ('completed','completed',now-timedelta(minutes=60),now-timedelta(minutes=15)),
            ('expired','scheduled',now-timedelta(hours=4),now-timedelta(hours=3)),
            ('future','scheduled',now+timedelta(hours=1),now+timedelta(hours=2)),
            ('missed','no_show',now-timedelta(minutes=60),now-timedelta(minutes=15)),
        ):
            row=models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],therapist_id=family['therapist']['_id'],scheduled_at=start,end_at=end,type='speech',status=status)
            db.add(row);db.flush();ids[label]=row.id
        db.commit()
    response=client.get('/api/v1/sessions/pending-attendance',headers=family['P'])
    assert response.status_code==200,response.text
    found={s['_id'] for s in response.json()}
    assert ids['early'] in found and ids['completed'] in found
    assert not ({ids['expired'],ids['future'],ids['missed']} & found)
    response=client.get(f"/api/v1/parent/child/{family['child']['_id']}/sessions/pending-attendance",headers=family['P'])
    assert response.status_code==200,response.text
    assert {row['_id'] for row in response.json()}==found
    assert all(row['hasPendingAttendance'] for row in response.json())

    # Step 10 regression: upcoming, session detail, and calendar-detail endpoints must agree
    # with the exact [scheduled_at - 30m, end_at + 2h] check-in window rather than flagging
    # future sessions days ahead as pending attendance.
    upcoming=client.get('/api/v1/sessions/upcoming',headers=family['P'])
    assert upcoming.status_code==200,upcoming.text
    upcoming_by_id={row['_id']:row for row in upcoming.json()}
    assert upcoming_by_id[ids['early']]['hasPendingAttendance'] is True
    assert upcoming_by_id[ids['future']]['hasPendingAttendance'] is False

    child_upcoming=client.get(f"/api/v1/parent/child/{family['child']['_id']}/sessions/upcoming",headers=family['P'])
    assert child_upcoming.status_code==200,child_upcoming.text
    child_upcoming_by_id={row['_id']:row for row in child_upcoming.json()}
    assert child_upcoming_by_id[ids['early']]['hasPendingAttendance'] is True
    assert child_upcoming_by_id[ids['future']]['hasPendingAttendance'] is False

    assert client.get(f"/api/v1/sessions/{ids['early']}",headers=family['P']).json()['hasPendingAttendance'] is True
    assert client.get(f"/api/v1/sessions/{ids['future']}",headers=family['P']).json()['hasPendingAttendance'] is False
    assert client.get(f"/api/v1/sessions/{ids['expired']}",headers=family['P']).json()['hasPendingAttendance'] is False
    assert client.get(f"/api/v1/sessions/{ids['completed']}",headers=family['P']).json()['hasPendingAttendance'] is True
    assert client.get(f"/api/v1/sessions/{ids['missed']}",headers=family['P']).json()['hasPendingAttendance'] is False
    assert client.get(f"/api/v1/sessions/{ids['early']}/calendar-detail",headers=family['P']).json()['hasPendingAttendance'] is True
    assert client.get(f"/api/v1/sessions/{ids['future']}/calendar-detail",headers=family['P']).json()['hasPendingAttendance'] is False

def session(family,status='completed',future=False):
    now=datetime.now(timezone.utc);start=now+timedelta(days=2) if future else now-timedelta(days=1)
    with SessionLocal() as db:
        s=models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],therapist_id=family['therapist']['_id'],scheduled_at=start,end_at=start+timedelta(minutes=45),type='speech',status=status,notes={'notes':'PRIVATE-SENTINEL','observations':'PRIVATE-OBSERVATION','homework':'Published practice','attention_score':None,'communication_score':6})
        db.add(s);db.commit();return s.id

def test_parent_projection_covers_all_session_reads(client,family):
    sid=session(family)
    paths=['/sessions',f'/sessions/{sid}',f'/session-notes/{sid}/notes',f'/parent/session/{sid}/notes',f"/parent/child/{family['child']['_id']}/sessions/history"]
    for path in paths:
        r=client.get('/api/v1'+path,headers=family['P']);assert r.status_code==200,r.text
        assert 'PRIVATE-SENTINEL' not in r.text and 'PRIVATE-OBSERVATION' not in r.text
    assert 'PRIVATE-SENTINEL' in client.get('/api/v1/sessions/'+sid,headers=family['T']).text

def test_outcome_correction_reconciles_attendance_without_exposing_reason(client,family):
    sid=session(family,'scheduled')
    assert client.post(f'/api/v1/sessions/{sid}/outcome',headers=family['T'],json={'status':'no_show','reason':'Initial attendance report'}).status_code==200
    result=client.post(f'/api/v1/sessions/{sid}/outcome',headers=family['H'],json={'status':'completed','reason':'PRIVATE-CORRECTION: attendance confirmed'})
    assert result.status_code==200,result.text
    with SessionLocal() as db:assert db.query(models.Attendance).filter_by(session_id=sid).one().status=='present'
    assert 'PRIVATE-CORRECTION' not in client.get(f'/api/v1/sessions/{sid}',headers=family['P']).text

def test_feedback_create_edit_reply_and_family_boundary(client,family):
    sid=session(family);path=f'/api/v1/sessions/{sid}/feedback'
    created=client.post(path,headers=family['P'],json={'rating':4,'comment':'Helpful session'});assert created.status_code==200,created.text
    assert client.post(path,headers=family['P'],json={'rating':4,'comment':'Helpful session'}).json()['_id']==created.json()['_id']
    assert client.post(path,headers=family['P'],json={'rating':5}).status_code==409
    assert client.patch(path,headers=family['P'],json={'rating':5,'comment':'Updated'}).status_code==200
    assert client.post(path,headers=family['T'],json={'rating':5}).status_code==403
    other=bootstrap(client,'Other family')
    assert client.get(path,headers=other['P']).status_code in {403,404}
    reply=client.patch('/api/v1/session-feedback/'+created.json()['_id']+'/reply',headers=family['H'],json={'reply':'Thank you'});assert reply.status_code==200,reply.text
    result=client.get(path,headers=family['P']).json();assert result['reply']=='Thank you' and 'history' not in result

@pytest.mark.parametrize('rating',[0,6,2.5,True])
def test_invalid_ratings_rejected(client,family,rating):
    sid=session(family)
    assert client.post(f'/api/v1/sessions/{sid}/feedback',headers=family['P'],json={'rating':rating}).status_code==422

def test_feedback_requires_completion(client,family):
    sid=session(family,'cancelled')
    assert client.post(f'/api/v1/sessions/{sid}/feedback',headers=family['P'],json={'rating':3}).status_code==409


def test_notes_owed_count_includes_past_owned_sessions_only(client, family):
    session(family, 'scheduled')
    session(family, 'scheduled')
    session(family, 'scheduled', True)
    session(family, 'completed')
    session(family, 'cancelled')
    other = bootstrap(client, 'Notes count isolation')
    session(other, 'scheduled')
    path = '/api/v1/sessions/notes-owed-count'
    result = client.get(path, headers=family['T'])
    assert result.status_code == 200, result.text
    assert result.json() == {'count': 2}
    assert client.get(path, headers=other['T']).json() == {'count': 1}
    assert client.get(path, headers=family['P']).status_code == 403
    assert client.get(path, headers=family['H']).status_code == 403
    with SessionLocal() as db:
        db.query(models.ChildTherapist).filter_by(child_id=family['child']['_id'],
                                                 therapist_id=family['therapist']['_id']).delete()
        db.commit()
    assert client.get(path, headers=family['T']).json() == {'count': 0}


def test_parent_submitted_feedback_is_scoped_paginated_and_private(client, family):
    ids = [session(family), session(family)]
    for sid in ids:
        result = client.post(f'/api/v1/sessions/{sid}/feedback', headers=family['P'],
                             json={'rating': 4, 'comment': 'Helpful practice'})
        assert result.status_code == 200
        reply = client.patch(f"/api/v1/session-feedback/{result.json()['_id']}/reply",
                             headers=family['T'], json={'reply': 'Thank you for the review'})
        assert reply.status_code == 200
    other = bootstrap(client, 'Own feedback isolation')
    sid = session(other)
    assert client.post(f'/api/v1/sessions/{sid}/feedback', headers=other['P'],
                       json={'rating': 1, 'comment': 'OTHER FAMILY'}).status_code == 200
    path = '/api/v1/session-feedback/mine'
    first = client.get(path, headers=family['P'], params={'limit': 1})
    assert first.status_code == 200, first.text
    assert len(first.json()) == 1 and first.headers.get('x-next-offset') == '1'
    second = client.get(path, headers=family['P'], params={'limit': 1, 'offset': 1})
    rows = first.json() + second.json()
    assert {row['session_id'] for row in rows} == set(ids)
    assert all(row['reply'] == 'Thank you for the review' and 'history' not in row for row in rows)
    assert 'OTHER FAMILY' not in first.text + second.text
    assert client.get(path, headers=family['T']).status_code == 403
    assert client.get(path, headers=family['P'], params={'childId': other['child']['_id']}).status_code in {403, 404}
    with SessionLocal() as db:
        db.get(models.Child, family['child']['_id']).parent_id = other['parent']['_id']
        db.commit()
    assert client.get(path, headers=family['P']).json() == []

def test_therapist_overview_ratings_are_live_and_centre_scoped(client,family):
    first=session(family);second=session(family)
    for sid,rating in [(first,5),(second,2)]:
        assert client.post(f'/api/v1/sessions/{sid}/feedback',headers=family['P'],json={'rating':rating}).status_code==200
    other=bootstrap(client,'Rating isolation')
    sid=session(other)
    assert client.post(f'/api/v1/sessions/{sid}/feedback',headers=other['P'],json={'rating':1}).status_code==200
    fresh=client.post('/api/v1/users/therapists',headers=family['H'],json={'name':'Unrated therapist','phone':'+919999100701','password':'strongpass123','qualification':'MOT','available_slots':[]})
    assert fresh.status_code==201,fresh.text
    def overview(auth):
        result=client.get('/api/v1/users/therapists-overview',headers=auth)
        assert result.status_code==200
        return {row['_id']:row for row in result.json()}
    rows=overview(family['H']);rated=rows[family['therapist']['_id']]
    assert rated['session_rating_average']==3.5 and rated['session_rating_count']==2
    assert rows[fresh.json()['_id']]['session_rating_average'] is None
    assert rows[fresh.json()['_id']]['session_rating_count']==0
    assert other['therapist']['_id'] not in rows
    assert overview(other['H'])[other['therapist']['_id']]['session_rating_average']==1
    assert client.patch(f'/api/v1/sessions/{second}/feedback',headers=family['P'],json={'rating':4}).status_code==200
    updated=overview(family['H'])[family['therapist']['_id']]
    assert updated['session_rating_average']==4.5 and updated['session_rating_count']==2
    with SessionLocal() as db:
        revision=db.query(models.ResourceRevision).filter_by(center_id=family['center']['id'],
            child_id=family['child']['_id'],resource='accounts').one()
        assert revision.revision==3
    for auth in [family['P'],family['T']]:
        assert client.get('/api/v1/users/therapists-overview',headers=auth).status_code==403

def test_linked_workflow_times_keep_the_session_timezone(client,family):
    completed=session(family)
    future=session(family,'scheduled',True)
    assert client.post(f'/api/v1/sessions/{completed}/feedback',headers=family['P'],json={'rating':4}).status_code==200
    assert client.post(f'/api/v1/sessions/{future}/change-requests',headers=family['P'],json={'kind':'cancel','reason':'Schedule conflict'}).status_code==200
    for path,sid in [('/session-feedback',completed),('/session-change-requests',future)]:
        response=client.get('/api/v1'+path,headers=family['H'])
        assert response.status_code==200
        row=next(r for r in response.json() if r['session_id']==sid)
        canonical=client.get('/api/v1/sessions/'+sid,headers=family['H']).json()['scheduled_at']
        assert row['scheduled_at']==canonical and row['scheduled_at'].endswith('+00:00')

def test_encrypted_drafts_are_actor_scoped_and_do_not_complete_session(client,family):
    sid=session(family,'scheduled');path=f'/api/v1/sessions/{sid}/note-draft'
    r=client.put(path,headers=family['T'],json={'notes':'PRIVATE-DRAFT','attention_score':None});assert r.status_code==200,r.text
    assert client.get(path,headers=family['P']).status_code==403
    assert client.get(path,headers=family['T']).json()['data']['notes']=='PRIVATE-DRAFT'
    with SessionLocal() as db:
        row=db.query(models.SessionNoteDraft).filter_by(session_id=sid).one();assert 'PRIVATE-DRAFT' not in row.content_encrypted
        assert db.get(models.Session,sid).status=='scheduled'

def test_notes_publication_and_completion_notice_are_independent(client,family):
    sid=session(family,'scheduled')
    r=client.post(f'/api/v1/session-notes/{sid}/notes',headers=family['T'],json={'homework':'Not published','publish_to_parent':False,'follow_up_required':True});assert r.status_code==200,r.text
    assert client.get(f'/api/v1/sessions/{sid}',headers=family['P']).json()['notes'] is None
    assert any(s['_id']==sid for s in client.get('/api/v1/session-feedback/pending',headers=family['P']).json())
    r=client.patch(f'/api/v1/session-notes/{sid}/notes',headers=family['T'],json={'publish_to_parent':True});assert r.status_code==200,r.text
    with SessionLocal() as db:
        notices=db.query(models.Notification).filter_by(user_id=family['parent']['_id'],type='session_feedback').all()
        assert sum(n.data.get('key')=='completed:'+sid for n in notices)==1
        s=db.get(models.Session,sid);assert s.follow_up_owner==family['therapist']['_id'] and s.follow_up_status=='open'

def test_change_request_approval_uses_schedule_validation(client,family):
    sid=session(family,'scheduled',True)
    r=client.post(f'/api/v1/sessions/{sid}/change-requests',headers=family['P'],json={'kind':'cancel','reason':'Unavailable'});assert r.status_code==200,r.text
    rid=r.json()['_id']
    assert client.patch(f'/api/v1/session-change-requests/{rid}',headers=family['P'],json={'status':'accepted','resolution':'Yes'}).status_code==403
    r=client.patch(f'/api/v1/session-change-requests/{rid}',headers=family['H'],json={'status':'accepted','resolution':'Confirmed cancellation'});assert r.status_code==200,r.text
    assert client.get(f'/api/v1/sessions/{sid}',headers=family['P']).json()['status']=='cancelled'

def test_no_show_and_follow_up_resolution(client,family):
    sid=session(family,'scheduled')
    r=client.post(f'/api/v1/sessions/{sid}/outcome',headers=family['T'],json={'status':'no_show','reason':'Child did not attend'});assert r.status_code==200,r.text
    due=datetime.now(timezone.utc)+timedelta(days=1)
    data={'owner_id':family['therapist']['_id'],'due_at':due.isoformat()}
    assert client.patch(f'/api/v1/sessions/{sid}/follow-up',headers=family['H'],json=data).status_code==200
    assert client.patch(f'/api/v1/sessions/{sid}/follow-up',headers=family['T'],json={**data,'status':'resolved'}).status_code==422
    assert client.patch(f'/api/v1/sessions/{sid}/follow-up',headers=family['T'],json={**data,'status':'resolved','resolution':'Parent contacted'}).status_code==200
    with SessionLocal() as db:assert db.query(models.Attendance).filter_by(session_id=sid).one().status=='absent'

def test_reminders_deduplicate_and_skip_cancelled(client,family):
    from app.services.session_reminders import sweep,deliver
    sid=session(family,'scheduled',True);now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        s=db.get(models.Session,sid);s.scheduled_at=now+timedelta(minutes=30);s.end_at=s.scheduled_at+timedelta(minutes=45);db.commit()
        payload={'session_id':sid,'phase':'1h','scheduled_at':s.scheduled_at.isoformat()}
        sweep(db,now);sweep(db,now)
        jobs=db.query(models.Job).filter_by(kind='session_notice').all();assert sum(sid in j.dedupe_key for j in jobs)==1
        deliver(db,payload);deliver(db,payload)
        notices=db.query(models.Notification).filter_by(type='session_reminder',user_id=family['parent']['_id']).all();assert sum(n.data['session_id']==sid for n in notices)==1
