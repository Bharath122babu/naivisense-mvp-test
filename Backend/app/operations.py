"""Actor-scoped operation results committed atomically with important writes."""
from contextvars import ContextVar
from datetime import datetime, timedelta, timezone
import hashlib
import json
import secrets
import re
from fastapi.routing import APIRoute
from fastapi.responses import JSONResponse
from fastapi.encoders import jsonable_encoder
from starlette.concurrency import run_in_threadpool
from .db import SessionLocal
from .models import Operation, User
from .errors import AppError
from .security import get_current_user, encrypt_secret, decrypt_secret
from sqlalchemy import update
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert

current_operation=ContextVar('current_operation',default=None)
current_operation_path=ContextVar('current_operation_path',default=None)

def eligible(path, method):
    return method == 'POST' and (
        path in {
            '/api/v1/children', '/api/v1/payments', '/api/v1/videos', '/api/v1/sessions',
            '/api/v1/users/center-heads', '/api/v1/users/parents', '/api/v1/users/therapists',
            '/api/v1/users/staff', '/api/v1/users/me/photo', '/api/v1/centre/registration-doc',
            '/api/v1/alerts', '/api/v1/concerns', '/api/v1/goals', '/api/v1/reviews',
            '/api/v1/diet-requests', '/api/v1/notifications', '/api/v1/home-plans',
            '/api/v1/diet-plans', '/api/v1/assessments', '/api/v1/chatbot/thread',
            '/api/v1/ai/plan', '/api/v1/ai/therapy-plan', '/api/v1/ai/home-plan',
            '/api/v1/ai/diet-summary', '/api/v1/ai/reinforcement-activities',
            '/api/v1/ai/insights', '/api/v1/ai/insights-v2', '/api/v1/ai/chat',
        }
        or bool(re.fullmatch(r'/api/v1/users/therapists/[a-f0-9]{24}/(photo|degree|identity)', path))
        or bool(re.fullmatch(r'/api/v1/children/[a-f0-9]{24}/photo', path))
        or bool(re.fullmatch(r'/api/v1/(home|diet)-plans/[a-f0-9]{24}/ai-draft', path))
        or bool(re.fullmatch(r'/api/v1/sessions/[a-f0-9]{24}/(feedback|change-requests)', path))
        or bool(re.fullmatch(r'/api/v1/chatbot/thread/[a-f0-9]{24}/messages', path))
    )

def reserve(request,key,fingerprint):
    now=datetime.now(timezone.utc)
    with SessionLocal() as db:
        actor=get_current_user(request,request.headers.get('authorization'),db)
        ident=hashlib.sha256((actor.id+':'+key).encode()).hexdigest()
        owner=secrets.token_hex(16)
        insert=pg_insert if db.bind.dialect.name=='postgresql' else sqlite_insert
        row=db.execute(insert(Operation).values(id=ident,actor_id=actor.id,fingerprint=fingerprint,owner=owner,status='processing',lease_until=now+timedelta(minutes=2),expires_at=now+timedelta(days=1)).on_conflict_do_nothing(index_elements=['id']).returning(Operation.id)).scalar_one_or_none()
        db.commit()
        if row:return (ident,owner),None
        existing=db.get(Operation,ident)
        if existing.fingerprint!=fingerprint:raise AppError(409,'IDEMPOTENCY_CONFLICT','This operation identifier was used for different data')
        if existing.status=='done':
            from .services.operation_replay import authorize
            stored=json.loads(decrypt_secret(existing.response_encrypted))
            wrapped=isinstance(stored,dict) and stored.get('_operation_format')==1
            payload=stored['result'] if wrapped else stored
            authorize(db,actor,request.url.path,payload,stored.get('authorization') if wrapped else None)
            return None,JSONResponse(payload,status_code=existing.status_code,headers={'Idempotency-Replayed':'true'})
        claimed=db.execute(update(Operation).where(Operation.id==ident,Operation.status=='processing',Operation.lease_until<now).values(owner=owner,lease_until=now+timedelta(minutes=2))).rowcount
        db.commit()
        if claimed:return (ident,owner),None
        raise AppError(409,'OPERATION_IN_PROGRESS','This submission is still being processed. Please wait before trying again',retryable=True)

def release(operation):
    with SessionLocal() as db:
        db.query(Operation).filter(Operation.id==operation[0],Operation.owner==operation[1],Operation.status=='processing').delete()
        db.commit()

def commit_result(db,payload,status=200):
    db.flush()
    from .media_catalog import references
    from . import models
    # Remove the corresponding private form draft in the same transaction as
    # its submitted record, so a lost cleanup response cannot resurrect it.
    path=current_operation_path.get() or ''
    actor_id=db.info.get('actor_id')
    draft_key=None
    if path.endswith('/children'):draft_key='child-enrollment:new'
    elif path.endswith('/users/therapists') or path.endswith('/users/staff'):draft_key='staff-enrollment:new'
    elif path.endswith('/assessments') and isinstance(payload,dict) and payload.get('child_id') and payload.get('type'):
        draft_key=f"assessment:{payload['child_id']}:{payload['type']}"
    if actor_id and draft_key:
        db.query(models.FormDraft).filter_by(actor_id=actor_id,draft_key=draft_key).delete()
    for relative in references(jsonable_encoder(payload)):
        asset=db.query(models.MediaAsset).filter_by(url='/api/v1/media/'+relative).first()
        if asset and asset.state=='unlinked':
            actor=db.get(User,db.info.get('actor_id')) if db.info.get('actor_id') else None
            asset.owner_id=actor.id if actor else None
            asset.center_id=(actor.id if actor.role=='center_head' else actor.center_id) if actor else None
            asset.child_id=payload.get('child_id') if isinstance(payload,dict) else None
            asset.state='linked'
    operation=current_operation.get()
    if operation:
        from .services.operation_replay import descriptor
        row=db.get(Operation,operation[0])
        actor=db.get(User,row.actor_id)
        authorization=descriptor(db,actor,current_operation_path.get(),payload)
        encoded=encrypt_secret(json.dumps(jsonable_encoder({'_operation_format':1,'authorization':authorization,'result':payload}),separators=(',',':')))
        changed=db.execute(update(Operation).where(Operation.id==operation[0],Operation.owner==operation[1],Operation.status=='processing').values(status='done',response_encrypted=encoded,status_code=status)).rowcount
        if changed!=1:raise AppError(409,'OPERATION_EXPIRED','This operation was superseded. Please refresh before retrying')
    db.commit()
    return payload

class OperationRoute(APIRoute):
    def get_route_handler(self):
        original = super().get_route_handler()
        async def handler(request):
            path_token = current_operation_path.set(request.url.path)
            try:
                key = request.headers.get('idempotency-key')
                if not key or not eligible(request.url.path, request.method):
                    return await original(request)
                if not re.fullmatch(r'[A-Za-z0-9_-]{8,128}', key):
                    raise AppError(400, 'INVALID_OPERATION_ID', 'Invalid operation identifier')
                digest = hashlib.sha256((request.method + ' ' + request.url.path + '?' + request.url.query).encode())
                if request.headers.get('content-type', '').startswith('multipart/form-data'):
                    form = await request.form()
                    for name, value in sorted(form.multi_items(), key=lambda item: item[0]):
                        digest.update(name.encode() + b'\0')
                        if hasattr(value, 'read'):
                            digest.update((value.filename or '').encode() + b'\0' + (value.content_type or '').encode())
                            while chunk := await value.read(1024 * 1024):
                                digest.update(chunk)
                            await value.seek(0)
                        else:
                            digest.update(str(value).encode())
                        digest.update(b'\0')
                else:
                    body = await request.body()
                    try:
                        body = json.dumps(json.loads(body), sort_keys=True, separators=(',', ':')).encode()
                    except (ValueError, UnicodeError):
                        pass
                    digest.update(body)
                operation, cached = await run_in_threadpool(reserve, request, key, digest.hexdigest())
                if cached:
                    return cached
                token = current_operation.set(operation)
                try:
                    result = await original(request)
                    if result.status_code >= 400:
                        await run_in_threadpool(release, operation)
                    return result
                except Exception:
                    await run_in_threadpool(release, operation)
                    raise
                finally:
                    current_operation.reset(token)
            finally:
                current_operation_path.reset(path_token)
        return handler
