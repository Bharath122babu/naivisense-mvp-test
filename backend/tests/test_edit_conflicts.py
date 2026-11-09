from dataclasses import replace
import pytest
from app.config import get_settings
from app.services import edit_versions
from test_backend import bootstrap,home_payload


@pytest.fixture
def family(client):return bootstrap(client,'Edit conflicts')


@pytest.fixture
def enforced(monkeypatch):
    current=get_settings()
    monkeypatch.setattr(edit_versions,'get_settings',lambda:replace(current,require_edit_versions=True))


def test_browser_cancellation_can_send_its_edit_version(client):
    origin=get_settings().origins[0]
    response=client.options('/api/v1/sessions/example',headers={'Origin':origin,
        'Access-Control-Request-Method':'DELETE','Access-Control-Request-Headers':'authorization,if-match'})
    assert response.status_code==200
    assert 'if-match' in response.headers['access-control-allow-headers'].lower()


def test_child_stale_edit_never_overwrites_newer_values(client,family,enforced):
    path='/api/v1/children/'+family['child']['_id'];version=family['child']['updated_at']
    assert client.patch(path,headers=family['H'],json={'severity':'moderate'}).status_code==428
    first=client.patch(path,headers=family['H'],json={'severity':'moderate','expected_edit_version':version})
    assert first.status_code==200,first.text
    stale=client.patch(path,headers=family['H'],json={'severity':'severe','expected_edit_version':version})
    assert stale.status_code==409 and stale.json()['error']['code']=='EDIT_CONFLICT'
    assert client.get(path,headers=family['H']).json()['severity']=='moderate'


def test_session_edit_checks_version_after_lock(client,family,enforced):
    created=client.post('/api/v1/sessions',headers=family['T'],json={'child_id':family['child']['_id'],
        'scheduled_at':'2036-04-01T10:00:00Z','duration_min':45,'type':'speech','mode':'offline'})
    assert created.status_code==201
    path='/api/v1/sessions/'+created.json()['_id'];version=created.json()['updated_at']
    assert client.patch(path,headers=family['T'],json={'duration_min':60}).status_code==428
    assert client.patch(path,headers=family['T'],json={'duration_min':60,'expected_edit_version':version}).status_code==200
    assert client.patch(path,headers=family['T'],json={'duration_min':30,'expected_edit_version':version}).status_code==409


def test_published_plan_edit_requires_current_record_version(client,family,enforced):
    created=client.post('/api/v1/home-plans',headers=family['T'],json=home_payload(family['child']['_id']))
    path='/api/v1/home-plans/'+created.json()['_id'];version=created.json()['updated_at']
    assert client.patch(path,headers=family['T'],json={'title':'New'}).status_code==428
    first=client.patch(path,headers=family['T'],json={'title':'New','expected_edit_version':version})
    assert first.status_code==200,first.text
    assert client.patch(path,headers=family['T'],json={'title':'Stale','expected_edit_version':version}).status_code==409


def test_review_correction_keeps_original_decision_and_requires_reason(client,family):
    plan=client.post('/api/v1/home-plans',headers=family['T'],json=home_payload(family['child']['_id'])).json()['_id']
    log=client.post(f'/api/v1/home-plans/{plan}/tasks/t1/log',headers=family['P'],data={'note':'Done'}).json()['log']['_id']
    path='/api/v1/verification/'+log
    approved=client.post(path,headers=family['T'],json={'status':'approved'})
    assert approved.status_code==200
    repeat=client.post(path,headers=family['T'],json={'status':'approved'})
    assert repeat.status_code==200 and repeat.json()==approved.json()
    assert client.post(path,headers=family['T'],json={'status':'rejected'}).status_code==409
    corrected=client.post(path,headers=family['T'],json={'status':'rejected','correction_reason':'Reviewed the evidence again'})
    assert corrected.status_code==200
    history=client.get(path+'/history',headers=family['T'])
    assert history.status_code==200
    records=[row['content'] for row in history.json()]
    assert any(row['record']['status']=='approved' for row in records)
    assert any(row['record']['status']=='rejected' and row['correction_reason']=='Reviewed the evidence again' for row in records)
    assert client.get(path+'/history',headers=family['P']).status_code==403
