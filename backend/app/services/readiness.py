"""Operational readiness checks with public, non-sensitive failure codes."""
import shutil
import tempfile
from pathlib import Path
from datetime import datetime,timedelta,timezone
from sqlalchemy import or_,and_
from .. import models
from ..db import SessionLocal
from ..errors import AppError


def check_delivery(application, settings):
    if not settings.jobs_enabled:return 'disabled'
    for name in ('job_worker','realtime_worker','knowledge_worker'):
        task=getattr(application.state,name,None)
        if task is None or task.done():
            raise AppError(503,'JOB_WORKER_UNAVAILABLE','Background delivery is not ready',retryable=True)
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        unhealthy=db.query(models.Job.id).filter(or_(
            and_(models.Job.status=='pending',models.Job.available_at<now-timedelta(minutes=10)),
            and_(models.Job.status=='processing',models.Job.lease_until<now-timedelta(minutes=10)),
        )).first()
    if unhealthy:
        raise AppError(503,'JOB_DELIVERY_UNHEALTHY','Background delivery needs operator attention',retryable=True)
    return 'ok'


def failed_jobs():
    with SessionLocal() as db:
        return db.query(models.Job).filter(models.Job.status=='failed').count()


def check_storage(settings):
    from .media_scan import check_ready
    check_ready(settings)
    root=Path(settings.upload_dir)
    try:
        # Reserve space for the admitted request spools and normal file writes.
        if shutil.disk_usage(root).free<2*settings.max_request_bytes*settings.upload_concurrency*settings.api_workers+64*1024*1024:
            raise OSError('insufficient storage capacity')
        with tempfile.TemporaryFile(dir=root) as probe:
            probe.write(b'check');probe.flush()
    except OSError:
        raise AppError(503,'STORAGE_UNAVAILABLE','Upload storage is not ready',retryable=True)
    from . import blob_storage
    if getattr(settings,'media_storage_backend','local') == 'vercel_blob':
        blob_storage.check_ready()
    return 'ok'
