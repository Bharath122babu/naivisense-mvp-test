"""Version the actual aggregate and its dependencies, including clock boundaries."""
from datetime import datetime, time, timedelta, timezone
import hashlib
import json
from .. import models
from ..errors import AppError
from ..serializers import iso
from .center_time import center_zone, aware
from .progress_metrics import metrics

METRIC_VERSION='care-progress-v2'


def _dependencies(db,child):
    return sorted(tuple(row) for row in db.query(models.ResourceRevision.child_id,
        models.ResourceRevision.resource,models.ResourceRevision.revision).filter(
        models.ResourceRevision.center_id==child.center_id,
        models.ResourceRevision.child_id.in_(['',child.id])))


def snapshot(db,child):
    for _ in range(2):
        before=_dependencies(db,child)
        now=datetime.now(timezone.utc);zone=center_zone(db,child.center_id)
        values=metrics(db,child)
        next_end=db.query(models.Session.end_at).filter(models.Session.child_id==child.id,
            models.Session.status!='cancelled',models.Session.end_at>now).order_by(models.Session.end_at).first()
        tomorrow=now.astimezone(zone).date()+timedelta(days=1)
        expires=datetime.combine(tomorrow,time.min,zone).astimezone(timezone.utc)
        if next_end:expires=min(expires,aware(next_end[0]))
        after=_dependencies(db,child)
        if before!=after or expires<=datetime.now(timezone.utc):
            db.expire_all();continue
        identity={'child_id':child.id,'metric_version':METRIC_VERSION,'revisions':after,
                  'local_date':now.astimezone(zone).date().isoformat(),'zone':str(zone),
                  'valid_until':iso(expires),'metrics':values}
        token=hashlib.sha256(json.dumps(identity,sort_keys=True,separators=(',',':')).encode()).hexdigest()
        return {'child_id':child.id,'is_current':True,
                'version':int(aware(child.updated_at).timestamp()*1000000),
                'version_scope':'legacy_child_row_only','updated_at':iso(child.updated_at),
                'snapshot_token':token,'metric_version':METRIC_VERSION,
                'as_of':iso(now),'valid_until':iso(expires),'metrics':values}
    raise AppError(409,'SNAPSHOT_CHANGED','Care records changed while progress was calculated. Refresh to try again.',retryable=True)
