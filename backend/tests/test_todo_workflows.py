from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo
import pytest
from app import models
from app.db import SessionLocal
from app.errors import AppError
from app.routers.children import _validate_care_context
from test_backend import bootstrap, _counter

@pytest.fixture
def family(client):
    return bootstrap(client, 'TODO workflows')

@pytest.mark.parametrize('key,value', [('seizures','yes'),('choking_risk',1),('behavioural_risk',None),('allergies','latex'),('allergies',[False]),('allergies',['x'*1001])])
def test_optional_safety_fields_reject_invalid_values(key,value):
    with pytest.raises(AppError) as error:
        _validate_care_context({'medical':{key:value}})
    assert error.value.status_code==422


def test_medical_safety_fields_round_trip_without_migration(client,family):
    path='/api/v1/children/'+family['child']['_id']
    original=client.get(path,headers=family['H']).json()
    medical={**original.get('medical',{}),'seizures':True,'choking_risk':False,
      'behavioural_risk':True,'allergies':['latex'],'legacy_other':{'preserve':True}}
    changed=client.patch(path,headers=family['H'],json={'medical':medical,'expected_edit_version':original['updated_at']})
    assert changed.status_code==200,changed.text
    saved=client.get(path,headers=family['T']).json()
    assert saved['medical']==medical
    medical.pop('seizures')
    medical.pop('allergies')
    changed=client.patch(path,headers=family['H'],json={'medical':medical,'expected_edit_version':saved['updated_at']})
    assert changed.status_code==200,changed.text
    assert 'seizures' not in changed.json()['medical']
    assert 'allergies' not in changed.json()['medical']
    assert changed.json()['medical']['legacy_other']=={'preserve':True}


def preview_params(client,family):
    context=client.get('/api/v1/sessions/calendar-context',headers=family['H']).json()
    local=(datetime.now(ZoneInfo(context['timezone']))+timedelta(days=3)).replace(hour=16,minute=20,second=0,microsecond=0)
    return {'child_id':family['child']['_id'],'therapist_id':family['therapist']['_id'],
      'mode':'offline','therapy_type':'speech','scheduled_local':local.replace(tzinfo=None).isoformat(),'duration_min':45}


def test_booking_preflight_checks_exact_assignment_availability_and_conflicts(client,family):
    params=preview_params(client,family)
    endpoint='/api/v1/sessions/calendar-booking-preview'
    assert client.get(endpoint,headers=family['H'],params=params).status_code==200
    denied=client.get(endpoint,headers=family['H'],params=params|{'therapy_type':'ot'})
    assert denied.status_code==422 and denied.json()['error']['code']=='THERAPY_NOT_ASSIGNED'
    local=datetime.fromisoformat(params['scheduled_local'])
    with SessionLocal() as db:
        for day in range(7):db.add(models.SessionTiming(center_id=family['center']['id'],therapist_id=family['therapist']['_id'],day=day,from_time='14:00',to_time='18:00',mode='offline',capacity=1))
        db.commit()
    denied=client.get(endpoint,headers=family['H'],params=params|{'mode':'online'})
    assert denied.status_code==409 and denied.json()['error']['code']=='OUTSIDE_AVAILABILITY'
    denied=client.get(endpoint,headers=family['H'],params=params|{'scheduled_local':local.replace(hour=10).isoformat()})
    assert denied.status_code==409
    assert client.get(endpoint,headers=family['H'],params=params).status_code==200
    created=client.post('/api/v1/sessions',headers=family['H'],json={
        'child_id':params['child_id'],'therapist_id':params['therapist_id'],'mode':params['mode'],
        'type':params['therapy_type'],'scheduled_local':params['scheduled_local'],'duration_min':45})
    assert created.status_code==201,created.text
    denied=client.get(endpoint,headers=family['H'],params=params)
    assert denied.status_code==409 and denied.json()['error']['code']=='SESSION_CONFLICT'
    # Editing that same appointment must not conflict with itself.
    assert client.get(endpoint,headers=family['H'],params=params|{'session_id':created.json()['_id']}).status_code==200


def test_lead_clinician_is_available_to_centre_booking(client,family):
    created=client.post('/api/v1/users/staff',headers=family['H'],json={'name':'Synthetic lead','role':'lead_therapist','phone':f'+91989600{next(_counter):04d}'})
    assert created.status_code==201,created.text
    ident=created.json()['_id']
    with SessionLocal() as db:
        db.add(models.ChildTherapist(child_id=family['child']['_id'],therapist_id=ident,therapy_type='speech',schedule=[]));db.commit()
    rows=client.get('/api/v1/users/therapists-overview',headers=family['H']).json()
    assert any(row['_id']==ident and row['children'] for row in rows)
    assert client.get('/api/v1/sessions/calendar-booking-preview',headers=family['H'],params=preview_params(client,family)|{'therapist_id':ident}).status_code==200
