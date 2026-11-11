"""Care regressions proven through disposable HTTP/database and local storage."""
from datetime import date,datetime,timedelta,timezone
from pathlib import Path

import pytest
import sqlalchemy as sa

from app import models
from app.db import Base,SessionLocal,engine
from app.services import storage,progress_metrics
from app.schema_version import CURRENT_REVISION
from test_backend import bootstrap,home_payload,diet_payload


JPEG=b'\xff\xd8\xff'+b'synthetic private image bytes'


@pytest.fixture
def family(client):
    return bootstrap(client,'Care production')


def home(client,family):
    response=client.post('/api/v1/home-plans',headers=family['T'],json=home_payload(family['child']['_id']))
    assert response.status_code==200,response.text
    return response.json()['_id']


def endpoint(plan):return f'/api/v1/home-plans/{plan}/tasks/t1/log'


@pytest.mark.parametrize('kind',['home','diet'])
def test_weekly_logs_track_each_scheduled_day(client,family,monkeypatch,kind):
    from app.routers import plans
    monday=date(2026,11,2)
    day=[monday+timedelta(days=1)]
    monkeypatch.setattr(plans,'today',lambda *_:day[0])
    child_id=family['child']['_id']
    payload=(home_payload if kind=='home' else diet_payload)(child_id)
    payload.update(start_date='2026-11-02T00:00:00Z',end_date='2026-11-30T00:00:00Z')
    item=payload['tasks' if kind=='home' else 'meals'][0]
    item.update(frequency='weekly',days_of_week=[0,'Tue'])
    created=client.post(f'/api/v1/{kind}-plans',headers=family['T'],json=payload)
    assert created.status_code==200,created.text
    plan=created.json()['_id']
    path=endpoint(plan) if kind=='home' else f"/api/v1/diet-plans/{plan}/meals/{item['meal_id']}/log"

    def complete(value):
        body={'log_date':value.isoformat()}
        return client.post(path,headers=family['P'],**({'data':body} if kind=='home' else {'json':body}))

    first,second,retry=complete(monday),complete(day[0]),complete(day[0])
    assert all(result.status_code==200 for result in (first,second,retry)),[r.text for r in (first,second,retry)]
    assert first.json()['log']['_id']!=second.json()['log']['_id']==retry.json()['log']['_id']
    day[0]+=timedelta(days=1)
    blocked=complete(day[0])
    assert blocked.status_code==422 and blocked.json()['error']['code']=='CARE_ITEM_NOT_SCHEDULED'
    assert progress_metrics.occurrence_count(item,monday,day[0])==2


@pytest.mark.parametrize('raw,decision',[('completed','approved'),('completed','rejected'),('approved','pending'),('rejected',None)])
def test_parent_cannot_undo_reviewed_occurrence(client,family,raw,decision):
    plan=home(client,family)
    created=client.post(endpoint(plan),headers=family['P'],data={'note':'Done'})
    assert created.status_code==200,created.text
    ident=created.json()['log']['_id']
    with SessionLocal() as db:
        log=db.get(models.HomeTaskLog,ident);log.status=raw
        verification=db.query(models.Verification).filter_by(log_id=ident,log_type='home').one()
        if decision is None:db.delete(verification)
        else:verification.status=decision
        db.commit()
    denied=client.delete(endpoint(plan),headers=family['P'])
    assert denied.status_code==409 and denied.json()['error']['code']=='LOG_ALREADY_REVIEWED'
    with SessionLocal() as db:
        assert db.get(models.HomeTaskLog,ident).status==raw
        assert db.query(models.Verification).filter_by(log_id=ident).count()==int(decision is not None)


def test_private_evidence_has_identifiers_and_upload_releases_connection(client,family,monkeypatch):
    plan=home(client,family);counts=[]
    original=storage.save_upload_sync
    def save(*args,**kwargs):
        counts.append(engine.pool.checkedout())
        return original(*args,**kwargs)
    monkeypatch.setattr(storage,'save_upload_sync',save)
    created=client.post(endpoint(plan),headers=family['P'],data={'note':'Practice completed'},
        files={'image':('proof.jpg',JPEG,'image/jpeg')})
    assert created.status_code==200,created.text
    result=created.json();log=result['log'];verification=result['verification']
    assert counts==[0] and result['success'] is True
    assert log['status']=='pending' and log['verification_id']==verification['_id']
    assert verification['log_id']==log['_id'] and log['image_url']==log['evidence_url']
    assert log['image_url'].startswith('/api/v1/media/evidence/')
    assert client.get(log['image_url']).status_code==401
    assert client.get(log['image_url'],headers=family['P']).content==JPEG
    duplicate=client.post(endpoint(plan),headers=family['P'],data={'note':'Retry'})
    assert duplicate.json()['log']['_id']==log['_id']
    assert duplicate.json()['verification']['_id']==verification['_id']
    assert duplicate.json()['log']['image_url']==log['image_url']


def test_evidence_replacement_only_before_review_and_undo_queues_cleanup(client,family):
    plan=home(client,family)
    first=client.post(endpoint(plan),headers=family['P'],files={'image':('first.jpg',JPEG,'image/jpeg')}).json()
    second=client.post(endpoint(plan),headers=family['P'],files={'image':('second.jpg',JPEG+b'2','image/jpeg')})
    assert second.status_code==200,second.text
    second=second.json();ident=first['log']['_id']
    assert second['log']['_id']==ident and second['log']['image_url']!=first['log']['image_url']
    first_key=first['log']['image_url'].rsplit('/',1)[1]
    with SessionLocal() as db:
        assert db.query(models.Job).filter_by(dedupe_key='replaced:'+first_key).count()==1
        review=db.query(models.Verification).filter_by(log_id=ident,log_type='home').one()
        review.status='approved';db.commit()
    denied=client.post(endpoint(plan),headers=family['P'],files={'image':('changed.jpg',JPEG+b'3','image/jpeg')})
    assert denied.status_code==409
    with SessionLocal() as db:
        assert db.get(models.HomeTaskLog,ident).evidence_url==second['log']['image_url']


@pytest.mark.parametrize('change',['logout','plan_edit'])
def test_upload_revalidates_access_and_plan_and_reclaims_failed_bytes(client,family,monkeypatch,change):
    plan=home(client,family);original=storage.save_upload_sync;saved=[]
    def save(*args,**kwargs):
        result=original(*args,**kwargs);saved.append(Path(result[0]))
        with SessionLocal() as db:
            if change=='logout':
                for session in db.query(models.RefreshSession).filter_by(user_id=family['parent']['_id']):
                    session.revoked_at=datetime.now(timezone.utc)
            else:db.get(models.HomePlan,plan).title='Changed during upload'
            db.commit()
        return result
    monkeypatch.setattr(storage,'save_upload_sync',save)
    response=client.post(endpoint(plan),headers=family['P'],files={'image':('proof.jpg',JPEG,'image/jpeg')})
    assert response.status_code==(401 if change=='logout' else 409),response.text
    assert saved and not saved[0].exists()
    with SessionLocal() as db:
        assert not db.query(models.HomeTaskLog).filter_by(home_plan_id=plan).first()


def test_spoofed_evidence_is_rejected_without_progress_record(client,family):
    plan=home(client,family)
    response=client.post(endpoint(plan),headers=family['P'],files={'image':('proof.jpg',b'not an image','image/jpeg')})
    assert response.status_code==415,response.text
    with SessionLocal() as db:assert db.query(models.HomeTaskLog).filter_by(home_plan_id=plan).count()==0


def test_proof_upload_rechecks_review_decision_after_storage_wait(client,family,monkeypatch):
    plan=home(client,family)
    ident=client.post(endpoint(plan),headers=family['P'],data={'note':'Completed'}).json()['log']['_id']
    original=storage.save_upload_sync;saved=[]
    def save(*args,**kwargs):
        result=original(*args,**kwargs);saved.append(Path(result[0]))
        with SessionLocal() as db:
            db.query(models.Verification).filter_by(log_id=ident,log_type='home').one().status='approved'
            db.commit()
        return result
    monkeypatch.setattr(storage,'save_upload_sync',save)
    result=client.post(endpoint(plan),headers=family['P'],files={'image':('late.jpg',JPEG,'image/jpeg')})
    assert result.status_code==409 and result.json()['error']['code']=='LOG_ALREADY_REVIEWED'
    assert saved and not saved[0].exists()
    with SessionLocal() as db:
        assert db.get(models.HomeTaskLog,ident).evidence_url is None
        assert db.query(models.Verification).filter_by(log_id=ident).one().status=='approved'


def test_reassigned_parent_cannot_replace_another_parents_evidence(client,family,monkeypatch):
    from test_backend import _counter
    plan=home(client,family)
    existing=client.post(endpoint(plan),headers=family['P'],data={'note':'Completed'}).json()['log']['_id']
    phone=f'+91988800{next(_counter):04d}'
    parent=client.post('/api/v1/users/parents',headers=family['H'],json={'name':'New guardian','phone':phone,'password':'strongpass123'})
    assert parent.status_code==201,parent.text
    with SessionLocal() as db:
        db.get(models.User,parent.json()['_id']).must_change_password=False
        db.get(models.Child,family['child']['_id']).parent_id=parent.json()['_id'];db.commit()
    token=client.post('/api/v1/auth/login',json={'phone':phone,'password':'strongpass123'}).json()['accessToken']
    def forbidden(*args,**kwargs):raise AssertionError('Unauthorized proof reached storage')
    monkeypatch.setattr(storage,'save_upload_sync',forbidden)
    denied=client.post(endpoint(plan),headers={'Authorization':'Bearer '+token},files={'image':('other.jpg',JPEG,'image/jpeg')})
    assert denied.status_code==403,denied.text
    with SessionLocal() as db:assert db.get(models.HomeTaskLog,existing).logged_by==family['parent']['_id']


def test_unreviewed_undo_removes_log_and_review_but_preserves_cleanup_intent(client,family):
    plan=home(client,family)
    created=client.post(endpoint(plan),headers=family['P'],files={'image':('proof.jpg',JPEG,'image/jpeg')}).json()
    ident=created['log']['_id'];key=created['log']['image_url'].rsplit('/',1)[1]
    assert client.delete(endpoint(plan),headers=family['P']).status_code==204
    with SessionLocal() as db:
        assert db.get(models.HomeTaskLog,ident) is None
        assert db.query(models.Verification).filter_by(log_id=ident).count()==0
        assert db.query(models.Job).filter_by(dedupe_key='replaced:'+key).count()==1


@pytest.mark.parametrize('kind',['home','diet'])
def test_pending_drafts_are_clinician_only(client,family,kind):
    make=home_payload if kind=='home' else diet_payload
    with SessionLocal() as db:
        draft=models.AiDraft(center_id=family['center']['id'],child_id=family['child']['_id'],generated_by=family['therapist']['_id'],type=kind+'_plan',structured_content=make(family['child']['_id']))
        db.add(draft);db.commit();ident=draft.id
    path=f'/api/v1/{kind}-plans/pending';params={'childId':family['child']['_id']}
    assert client.get(path,headers=family['P'],params=params).status_code==403
    allowed=client.get(path,headers=family['T'],params=params)
    assert allowed.status_code==200 and allowed.json()['_id']==ident


@pytest.mark.parametrize('kind,change',[('home','empty'),('diet','empty'),('home','weekday'),('diet','weekday'),('home','frequency'),('diet','frequency')])
def test_invalid_actions_do_not_create_plans(client,family,kind,change):
    make,items=(home_payload,'tasks') if kind=='home' else (diet_payload,'meals')
    payload=make(family['child']['_id'])
    if change=='empty':payload[items]=[]
    elif change=='weekday':payload[items][0]['days_of_week']=['holiday']
    else:payload[items][0]['frequency']='sometimes'
    result=client.post(f'/api/v1/{kind}-plans',headers=family['T'],json=payload)
    assert result.status_code==422,result.text


@pytest.mark.parametrize('kind',['home','diet'])
def test_partial_draft_edits_preserve_actions_and_update_only_linked_plan(client,family,kind):
    make=home_payload if kind=='home' else diet_payload
    payload=make(family['child']['_id'],'Original')
    with SessionLocal() as db:
        draft=models.AiDraft(center_id=family['center']['id'],child_id=family['child']['_id'],generated_by=family['therapist']['_id'],type=kind+'_plan',structured_content=payload)
        db.add(draft);db.commit();ident=draft.id
    path=f'/api/v1/{kind}-plans/drafts/{ident}'
    partial=client.patch(path,headers=family['T'],json={'title':'Reviewed title'})
    assert partial.status_code==200,partial.text
    content=partial.json()['structured_content'];items='tasks' if kind=='home' else 'meals'
    assert content[items]==payload[items]
    approved=client.post(path+'/approve',headers=family['T'])
    assert approved.status_code==200,approved.text
    old_id=approved.json()['_id']
    newer=client.post(f'/api/v1/{kind}-plans',headers=family['T'],json=make(family['child']['_id'],'Replacement'))
    assert newer.status_code==200,newer.text
    active_id=newer.json()['_id']
    changed=client.patch(path,headers=family['T'],json={'title':'Archived plan correction'})
    assert changed.status_code==200 and changed.json()['_id']==old_id,changed.text
    active=client.get(f'/api/v1/{kind}-plans/active',headers=family['T'],params={'childId':family['child']['_id']}).json()
    assert active['_id']==active_id and active['title']=='Replacement'
    assert changed.json()['retired_at'] is not None


def test_meal_log_retains_current_fields_and_restores_legacy_identifiers(client,family):
    plan=client.post('/api/v1/diet-plans',headers=family['T'],json=diet_payload(family['child']['_id'])).json()['_id']
    path=f'/api/v1/diet-plans/{plan}/meals/m1/log'
    first=client.post(path,headers=family['P'],json={})
    assert first.status_code==200,first.text
    body=first.json()
    assert body['_id']==body['log']['_id']==body['verification']['log_id']
    assert body['status']=='completed' and body['log']['status']=='pending' and body['success']
    retry=client.post(path,headers=family['P'],json={}).json()
    assert retry['_id']==body['_id'] and retry['verification']['_id']==body['verification']['_id']


@pytest.mark.parametrize('legacy',[False,True])
def test_replacement_metrics_stop_old_expected_work_and_preserve_transition_logs(client,family,monkeypatch,legacy):
    monkeypatch.setattr(progress_metrics,'today',lambda *_:date(2026,10,4))
    start=datetime(2026,10,1,tzinfo=timezone.utc);transition=datetime(2026,10,3,tzinfo=timezone.utc)
    with SessionLocal() as db:
        child=db.get(models.Child,family['child']['_id'])
        def plan(created,active,retired):
            p=models.HomePlan(center_id=child.center_id,child_id=child.id,therapist_id=family['therapist']['_id'],title='History',start_date=start,end_date=start+timedelta(days=30),created_at=created,updated_at=created,is_active=active,retired_at=retired,tasks=[{'task_id':'t1','frequency':'daily','days_of_week':[]}])
            db.add(p);db.flush();return p
        old=plan(start,False,None if legacy else transition)
        new=plan(transition,True,None)
        for p,days in ((old,[1,2,3]),(new,[3,4])):
            for day in days:
                db.add(models.HomeTaskLog(center_id=child.center_id,child_id=child.id,home_plan_id=p.id,task_id='t1',logged_by=family['parent']['_id'],log_date=date(2026,10,day),status='completed'))
        db.commit()
        assert progress_metrics.metrics(db,child)['home_plan_pct']==100.0
        # Reading metrics never deletes actual work on the transition day.
        assert db.query(models.HomeTaskLog).filter_by(home_plan_id=old.id).count()==3


def test_multiple_same_day_replacements_do_not_accrue_empty_predecessor_work(client,family,monkeypatch):
    monkeypatch.setattr(progress_metrics,'today',lambda *_:date(2026,10,4))
    boundary=datetime(2026,10,3,tzinfo=timezone.utc)
    with SessionLocal() as db:
        child=db.get(models.Child,family['child']['_id'])
        for index in range(3):
            p=models.HomePlan(center_id=child.center_id,child_id=child.id,therapist_id=family['therapist']['_id'],title='Same day',start_date=boundary if index==0 else boundary-timedelta(days=30),end_date=boundary+timedelta(days=30),created_at=boundary+timedelta(hours=index),updated_at=boundary+timedelta(hours=index),is_active=index==2,retired_at=boundary+timedelta(hours=index+1) if index<2 else None,tasks=[{'task_id':'t1','frequency':'daily'}])
            db.add(p);db.flush()
            if index==2:
                for day in [3,4]:db.add(models.HomeTaskLog(center_id=child.center_id,child_id=child.id,home_plan_id=p.id,task_id='t1',logged_by=family['parent']['_id'],log_date=date(2026,10,day),status='approved'))
        db.commit()
        assert progress_metrics.metrics(db,child)['home_plan_pct']==100.0


def test_weekly_transition_day_log_uses_existing_week_occurrence(client,family,monkeypatch):
    monkeypatch.setattr(progress_metrics,'today',lambda *_:date(2026,10,8))
    monday=datetime(2026,10,5,tzinfo=timezone.utc);wednesday=monday+timedelta(days=2)
    with SessionLocal() as db:
        child=db.get(models.Child,family['child']['_id'])
        for active,created,logged_day in [(False,monday,7),(True,wednesday,8)]:
            plan=models.HomePlan(center_id=child.center_id,child_id=child.id,therapist_id=family['therapist']['_id'],title='Weekly history',start_date=monday,end_date=monday+timedelta(days=30),created_at=created,is_active=active,retired_at=None if active else wednesday,tasks=[{'task_id':'t1','frequency':'weekly'}])
            db.add(plan);db.flush()
            db.add(models.HomeTaskLog(center_id=child.center_id,child_id=child.id,home_plan_id=plan.id,task_id='t1',logged_by=family['parent']['_id'],log_date=date(2026,10,logged_day),status='approved'))
        db.commit()
        assert progress_metrics.metrics(db,child)['home_plan_pct']==100.0


def test_legacy_equal_timestamps_do_not_sort_active_replacement_first(client,family,monkeypatch):
    monkeypatch.setattr(progress_metrics,'today',lambda *_:date(2026,10,4))
    boundary=datetime(2026,10,3,tzinfo=timezone.utc)
    with SessionLocal() as db:
        child=db.get(models.Child,family['child']['_id'])
        for active,days in [(False,[1,2]),(True,[3,4])]:
            plan=models.HomePlan(id=('0' if active else 'f')+models.new_id()[1:],center_id=child.center_id,child_id=child.id,therapist_id=family['therapist']['_id'],title='Imported history',start_date=boundary-timedelta(days=2),end_date=boundary+timedelta(days=30),created_at=boundary,updated_at=boundary,is_active=active,tasks=[{'task_id':'t1','frequency':'daily'}])
            db.add(plan);db.flush()
            for day in days:db.add(models.HomeTaskLog(center_id=child.center_id,child_id=child.id,home_plan_id=plan.id,task_id='t1',logged_by=family['parent']['_id'],log_date=date(2026,10,day),status='approved'))
        db.commit()
        assert progress_metrics.metrics(db,child)['home_plan_pct']==100.0


def test_cleanup_failure_preserves_auth_rejection_and_durable_orphan(client,family,monkeypatch):
    plan=home(client,family);save=storage.save_upload_sync;delete=storage.delete_media_file;saved=[]
    def revoke(*args,**kwargs):
        result=save(*args,**kwargs);saved.append(Path(result[0]))
        with SessionLocal() as db:
            for session in db.query(models.RefreshSession).filter_by(user_id=family['parent']['_id']):session.revoked_at=datetime.now(timezone.utc)
            db.commit()
        return result
    def unavailable(*args):raise RuntimeError('Synthetic storage outage')
    monkeypatch.setattr(storage,'save_upload_sync',revoke)
    monkeypatch.setattr(storage,'delete_media_file',unavailable)
    result=client.post(endpoint(plan),headers=family['P'],files={'image':('proof.jpg',JPEG,'image/jpeg')})
    assert result.status_code==401,result.text
    assert saved[0].is_file()
    with SessionLocal() as db:assert db.query(models.Job).filter_by(dedupe_key='orphan:'+saved[0].name,status='pending').count()==1
    delete(saved[0])


@pytest.mark.parametrize('stamped',[False,True])
def test_local_0010_schema_upgrades_to_current_with_nullable_retirement(tmp_path,stamped):
    from alembic import command
    from app.schema_compat import upgrade_local
    from test_spec_migration import migration_config
    local=sa.create_engine('sqlite:///'+str(tmp_path/'old-care.db'))
    try:
        Base.metadata.create_all(local)
        with local.begin() as connection:
            connection.execute(sa.text('DROP INDEX uq_chat_thread_one_active'))
            for table in ('calendar_bindings','calendar_connections','form_drafts','ai_generation_runs','media_assets','consent_events'):connection.execute(sa.text(f'DROP TABLE {table}'))
            connection.execute(sa.text('ALTER TABLE chat_messages DROP COLUMN metadata_encrypted'))
            for column in ('birth_date','intake_schema_versions'):connection.execute(sa.text(f'ALTER TABLE children DROP COLUMN {column}'))
            for table in ('home_plans','diet_plans'):connection.execute(sa.text(f'ALTER TABLE {table} DROP COLUMN retired_at'))
            if stamped:command.stamp(migration_config(connection),'0010_clinical_revisions')
        upgrade_local(local)
        with local.connect() as connection:
            assert connection.execute(sa.text('SELECT version_num FROM alembic_version')).scalar_one()==CURRENT_REVISION
            for table in ('home_plans','diet_plans'):
                column=next(c for c in sa.inspect(connection).get_columns(table) if c['name']=='retired_at')
                assert column['nullable']
        # Repeated local startup is idempotent, including metadata-only schemas.
        upgrade_local(local)
    finally:local.dispose()
