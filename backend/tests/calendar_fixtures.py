"""Saved ownership payloads used by Calendar delivery regression tests."""
from app import models
from app.db import SessionLocal
from app.services.calendar_state import adopt_legacy,binding_for


def calendar_payload(sid, version):
    with SessionLocal() as db:
        session=db.get(models.Session,sid)
        connection=adopt_legacy(db,db.get(models.CenterProfile,session.center_id))
        assert connection is not None
        binding=binding_for(db,session,connection)
        session.calendar_event_id=binding.event_id
        payload={'session_id':sid,'version':version,'connection_id':connection.id}
        db.commit()
        return payload
