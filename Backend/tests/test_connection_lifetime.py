"""Audit writes must not wait for connections still owned by completed reads."""
from app.db import engine
from test_backend import bootstrap
from datetime import datetime,timedelta,timezone
from contextlib import contextmanager
import asyncio
from io import BytesIO
import threading
from sqlalchemy import event


def test_clinical_read_releases_connection_before_audit(client,monkeypatch):
    from app import main
    family=bootstrap(client,'Pool lifetime')
    counts=[]
    original=main._audit_request
    def audit(*args):
        counts.append(engine.pool.checkedout())
        return original(*args)
    monkeypatch.setattr(main,'_audit_request',audit)
    result=client.get('/api/v1/children/'+family['child']['_id'],headers=family['P'])
    assert result.status_code==200
    assert counts and max(counts)==0


def test_session_page_resolves_names_in_bounded_queries_without_private_notes(client):
    from app import models
    from app.db import SessionLocal
    from app.serializers import sessions_dict
    family=bootstrap(client,'Page names')
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        for day in range(20):
            db.add(models.Session(center_id=family['center']['id'],child_id=family['child']['_id'],therapist_id=family['therapist']['_id'],
                type='speech',status='completed',scheduled_at=now-timedelta(days=day+1),end_at=now-timedelta(days=day+1)+timedelta(minutes=45),
                notes={'notes':'Private clinician detail','homework':'Published caregiver activity'}))
        db.commit()
    with SessionLocal() as db:
        parent=db.get(models.User,family['parent']['_id'])
        rows=db.query(models.Session).filter_by(child_id=family['child']['_id']).all()
        queries=[]
        def observe(*args):queries.append(args[2])
        event.listen(engine,'before_cursor_execute',observe)
        try:result=sessions_dict(db,rows,parent)
        finally:event.remove(engine,'before_cursor_execute',observe)
        # Bounded page lookups: child names, clinician names and centre timezone.
        assert len(result)==20 and len(queries)<=3
        assert all(r['child_name']==family['child']['name'] and r['therapist_name']==family['therapist']['name'] for r in result)
        assert all('notes' not in r['notes'] and r['notes']['homework']=='Published caregiver activity' for r in result)


def test_async_upload_keeps_event_loop_available_during_database_reservation(client,monkeypatch):
    from app import db as database
    from app.services.storage import save_upload,SAFE_VIDEO
    from starlette.datastructures import UploadFile,Headers
    entered=threading.Event();release=threading.Event()
    original=database.SessionLocal
    @contextmanager
    def slow_database():
        entered.set()
        assert release.wait(2),'Database reservation blocked the async event loop'
        with original() as db:yield db
    monkeypatch.setattr(database,'SessionLocal',slow_database)
    file=UploadFile(BytesIO(b'\x00\x00\x00\x18ftypisom'+bytes(32)),filename='capacity.mp4',headers=Headers({'content-type':'video/mp4'}))
    async def exercise():
        task=asyncio.create_task(save_upload(file,category='videos',allowed=SAFE_VIDEO))
        try:
            assert await asyncio.to_thread(entered.wait,1)
        finally:release.set()
        return await task
    path,url=asyncio.run(exercise())
    assert url.startswith('/api/v1/media/videos/')
