"""Shared quotas and crash-recoverable provider slots across API workers."""
from contextlib import contextmanager
from datetime import datetime,timedelta,timezone
import secrets
from fastapi import Request,Depends
from sqlalchemy import update
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from .. import models
from ..db import SessionLocal
from ..config import get_settings
from ..errors import AppError
from ..security import get_current_user
from ..tenancy import center_id_for
from .rate_limits import consume

def ai_budget(request:Request,user=Depends(get_current_user)):
    path=request.url.path
    expensive=(request.method=='GET' and path.endswith('/rag/chunks')) or request.method=='POST' and (path.endswith('/ai-draft') or path.endswith('/ai/chat') or path.endswith('/messages') or path.endswith('/rag') or path.endswith('/rag/jobs') or (path.startswith('/api/v1/rag/jobs/') and path.endswith('/retry')) or path.split('/')[-1] in {'plan','insights','therapy-plan','home-plan','diet-summary','reinforcement-activities','insights-v2'})
    if not expensive:return
    s=get_settings();cid=center_id_for(user)
    if s.production_like and path.startswith('/api/v1/rag') and not s.ai_reference_processing_enabled:
        raise AppError(503,'AI_REFERENCE_ACCEPTANCE_REQUIRED','External reference processing is awaiting data-processing acceptance')
    with SessionLocal() as db:
        try:
            consume(db,'ai:user:'+user.id,s.ai_user_per_minute)
            consume(db,'ai:centre:'+cid,s.ai_centre_per_minute)
            consume(db,'ai:day:'+cid,s.ai_centre_per_day,86400,durable=True)
        except AppError as error:
            if error.status_code!=429:raise
            raise AppError(429,'AI_QUOTA_EXCEEDED','AI usage limit reached. Please wait before trying again.',retryable=True)

@contextmanager
def provider_slot():
    owner=secrets.token_hex(16);now=datetime.now(timezone.utc);slot=None
    with SessionLocal() as db:
        insert=pg_insert if db.bind.dialect.name=='postgresql' else sqlite_insert
        for i in range(get_settings().ai_provider_concurrency):
            statement=insert(models.AiLease).values(slot=i,owner=owner,expires_at=now+timedelta(seconds=120)).on_conflict_do_update(index_elements=['slot'],set_={'owner':owner,'expires_at':now+timedelta(seconds=120)},where=models.AiLease.expires_at<now).returning(models.AiLease.slot)
            slot=db.execute(statement).scalar_one_or_none();db.commit()
            if slot is not None:break
    if slot is None:raise AppError(503,'AI_BUSY','AI is busy. Please try again shortly.',retryable=True)
    try:yield
    finally:
        with SessionLocal() as db:
            db.execute(update(models.AiLease).where(models.AiLease.slot==slot,models.AiLease.owner==owner).values(expires_at=datetime.now(timezone.utc)));db.commit()
