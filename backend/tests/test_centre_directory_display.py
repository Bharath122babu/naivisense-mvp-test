from app import models
from app.db import SessionLocal
from test_backend import bootstrap
from datetime import datetime,timedelta,timezone


def test_directory_names_projection_paging_and_scope(client):
    family=bootstrap(client,'directory display')
    other=bootstrap(client,'other directory')
    child=family['child']
    with SessionLocal() as db:
        original=db.get(models.Child,child['_id'])
        original.medical={'private_marker':'must not be in directory'}
        for n in range(7):
            db.add(models.Child(name=f'Directory child {n}',dob=original.dob,gender='boy',
                center_id=original.center_id,parent_id=original.parent_id))
        db.commit()
    full=client.get('/api/v1/children/'+child['_id'],headers=family['H'])
    assert full.status_code==200
    row=full.json()
    assert row['parent_name']==family['parent']['name']
    assert row['parent_id']==family['parent']['_id']
    assert row['therapists'][0]['therapist_id']==family['therapist']['_id']
    assert row['therapists'][0]['therapist_name']==family['therapist']['name']
    page=client.get('/api/v1/children?directory=true&limit=6',headers=family['H'])
    assert page.status_code==200 and len(page.json())==6
    assert page.headers['x-next-offset']=='6'
    assert all('medical' not in r and 'goals' not in r for r in page.json())
    assert all('upcoming_sessions' not in a for r in page.json() for a in r['therapists'])
    next_page=client.get('/api/v1/children?directory=true&limit=6&offset=6',headers=family['H'])
    assert len(next_page.json())==2
    assert not ({r['_id'] for r in page.json()} & {r['_id'] for r in next_page.json()})
    assert other['child']['_id'] not in {r['_id'] for r in page.json()+next_page.json()}
    parent=client.get('/api/v1/children?directory=true',headers=family['P'])
    assert parent.status_code==200
    assert all('home_context' not in r and 'medical' not in r for r in parent.json())


def test_recent_sessions_sort_updates_instead_of_distant_future_appointments(client):
    family=bootstrap(client,'recent updates')
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        rows=[]
        for offset,updated in [(60,now-timedelta(days=2)),(-60,now)]:
            start=now+timedelta(days=offset)
            row=models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],
                therapist_id=family['therapist']['_id'],type='speech',mode='offline',
                scheduled_at=start,end_at=start+timedelta(minutes=45),duration_min=45,
                updated_at=updated,status='scheduled')
            db.add(row);db.flush();rows.append(row.id)
        db.commit()
    recent=client.get('/api/v1/sessions?recent=true&limit=1',headers=family['H'])
    assert recent.status_code==200 and recent.json()[0]['_id']==rows[1]
    normal=client.get('/api/v1/sessions?limit=1',headers=family['H'])
    assert normal.status_code==200 and normal.json()[0]['_id']==rows[0]
