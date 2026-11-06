"""Versions/outbox must commit together without losing unrelated invalidations."""
import json
from datetime import datetime, timedelta, timezone
from sqlalchemy import event
from app import models
from app.db import SessionLocal
from app.security import decrypt_secret
from test_backend import bootstrap


def concern(db, family, text='private observation'):
    db.add(models.Concern(center_id=family['center']['id'], child_id=family['child']['_id'],
        created_by=family['parent']['_id'], created_by_role='parent', category='behavior', description=text))


def version(db, family, resource):
    row=db.get(models.ResourceRevision,(family['center']['id'],family['child']['_id'],resource))
    return row.revision if row else 0


def test_revision_and_outbox_rollback_and_coalescing(client):
    family=bootstrap(client,'Scoped versions')
    with SessionLocal() as db:
        before=version(db,family,'concerns')
        original={j.id:j.payload_encrypted for j in db.query(models.Job)}
        concern(db,family)
        db.flush();db.rollback()
        assert version(db,family,'concerns')==before
        assert {j.id:j.payload_encrypted for j in db.query(models.Job)}==original
        concern(db,family);db.commit()
        assert version(db,family,'concerns')==before+1
        concern(db,family);concern(db,family);db.commit()
        assert version(db,family,'concerns')==before+2
        key=f"data-change:{family['parent']['_id']}:{family['child']['_id']}:concerns"
        job=db.query(models.Job).filter_by(dedupe_key=key).one()
        payload=json.loads(decrypt_secret(job.payload_encrypted))
        assert payload['data']==dict(centerId=family['center']['id'],childId=family['child']['_id'],
                                    resource='concerns',revision=before+2)
        assert 'private observation' not in json.dumps(payload)


def test_two_resources_keep_distinct_pending_jobs_and_no_other_tenant(client):
    family=bootstrap(client,'Resource A');other=bootstrap(client,'Resource B')
    with SessionLocal() as db:
        concern(db,family)
        db.add(models.Goal(center_id=family['center']['id'],child_id=family['child']['_id'],
            created_by=family['center']['id'],title='Private goal'))
        db.commit()
        jobs=db.query(models.Job).filter(models.Job.dedupe_key.like(f"data-change:%:{family['child']['_id']}:%")).all()
        payloads=[json.loads(decrypt_secret(j.payload_encrypted)) for j in jobs]
        parent_resources={p['data']['resource'] for p in payloads if p['user_id']==family['parent']['_id']}
        assert {'concerns','goals'}<=parent_resources
        assert other['parent']['_id'] not in {p['user_id'] for p in payloads}
        assert 'Private goal' not in json.dumps(payloads)


def test_reassignment_notifies_former_parent_and_new_parent(client):
    family=bootstrap(client,'Permission change')
    with SessionLocal() as db:
        old=family['parent']['_id']
        parent=models.User(role='parent',phone='888'+models.new_id()[:7],password_hash='!invite',
                           name='New guardian',center_id=family['center']['id'])
        db.add(parent);db.flush()
        child=db.get(models.Child,family['child']['_id']);child.parent_id=parent.id
        db.commit()
        for uid in [old,parent.id]:
            key=f'data-change:{uid}:{child.id}:access'
            assert db.query(models.Job).filter_by(dedupe_key=key,status='pending').count()==1


def test_large_audience_batches_refreshes_and_preserves_active_delivery_lease(client):
    family=bootstrap(client,'Batched refresh audience')
    with SessionLocal() as db:
        child=db.get(models.Child,family['child']['_id'])
        therapists=[]
        for index in range(130):
            user=models.User(role='therapist',name=f'Synthetic clinician {index}',
                phone='+91870'+str(index).zfill(7),password_hash='!invite',center_id=child.center_id)
            db.add(user);therapists.append(user)
        db.flush()
        db.add_all([models.ChildTherapist(child_id=child.id,therapist_id=user.id,therapy_type='speech')
            for user in therapists])
        concern(db,family);db.commit()
        key=f"data-change:{family['parent']['_id']}:{child.id}:concerns"
        leased=db.query(models.Job).filter_by(dedupe_key=key).one()
        previous=json.loads(decrypt_secret(leased.payload_encrypted))['data']['revision']
        lease_until=datetime.now(timezone.utc)+timedelta(minutes=1)
        leased.status='processing';leased.owner='existing-worker';leased.lease_until=lease_until;leased.attempts=3
        db.commit()
        queries=[]
        def count(*_):queries.append(1)
        engine=db.get_bind()
        event.listen(engine,'before_cursor_execute',count)
        try:
            concern(db,family)
            db.add(models.Goal(center_id=child.center_id,child_id=child.id,
                created_by=family['center']['id'],title='Synthetic batch goal'))
            db.commit()
        finally:event.remove(engine,'before_cursor_execute',count)
        # A refresh must not add one database round trip per recipient/resource.
        assert len(queries)<=12,len(queries)
        db.refresh(leased)
        assert leased.status=='processing' and leased.owner=='existing-worker' and leased.attempts==3
        assert leased.lease_until.replace(tzinfo=timezone.utc)==lease_until
        assert json.loads(decrypt_secret(leased.payload_encrypted))['data']['revision']==previous+1
        for resource in ('concerns','goals'):
            recipients={json.loads(decrypt_secret(row.payload_encrypted))['user_id'] for row in
                db.query(models.Job).filter(models.Job.dedupe_key.like(f'data-change:%:{child.id}:{resource}'))}
            assert {user.id for user in therapists}<=recipients
