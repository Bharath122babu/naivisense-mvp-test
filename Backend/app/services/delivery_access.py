"""Current resource scope at delayed notification and realtime boundaries."""
from .. import models
from ..errors import AppError
from ..tenancy import get_child,center_id_for
from .centre_access import require_active_centre
import hashlib,json


def session_notice_version(session):
    from ..serializers import iso
    values=[iso(getattr(session,key)) for key in ('child_id','therapist_id','scheduled_at','end_at','type','mode','status','offline_location')]
    return hashlib.sha256(json.dumps(values,separators=(',',':')).encode()).hexdigest()


def permitted(db,user,data):
    if not isinstance(data,dict) or not user or user.deleted_at is not None:return False
    try:
        require_active_centre(db,user)
        center=data.get('centerId') or data.get('center_id')
        if center and center!=center_id_for(user):return False
        child_id=data.get('childId') or data.get('child_id')
        session_id=data.get('sessionId') or data.get('session_id')
        if session_id:
            session=db.get(models.Session,session_id)
            if not session or session.center_id!=center_id_for(user):return False
            if child_id and session.child_id!=child_id:return False
            child_id=session.child_id
        if child_id:get_child(db,user,child_id)
        return True
    except AppError:return False


def realtime_data(user_id,event,data):
    from ..db import SessionLocal
    with SessionLocal() as db:
        user=db.get(models.User,user_id)
        if permitted(db,user,data):return data
        # A revocation event must still clear the former actor's local state,
        # while revealing neither the child's identity nor other current facts.
        if event=='dataChanged' and isinstance(data,dict) and data.get('resource')=='access' and permitted(db,user,{}):
            return {'resource':'access','resync_required':True}
    return None
