"""Bounded, private reference ingestion with durable status and safe replay."""
import hashlib,json
from datetime import datetime,timezone
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from fastapi import APIRouter,Depends
from sqlalchemy.orm import Session
from .. import models
from ..db import get_db
from ..security import require_roles,decrypt_secret
from ..errors import AppError
from ..write_contracts import KnowledgeWrite
from ..services.jobs import enqueue
from ..services.rag import chunk_text,ingest
from ..services.ai_limits import ai_budget
from ..pagination import Page
from ..serializers import iso
from ..config import get_settings

router=APIRouter(prefix='/rag/jobs',tags=['knowledge-jobs'],dependencies=[Depends(ai_budget)])

def view(row):
    payload=json.loads(decrypt_secret(row.payload_encrypted))
    return {'_id':row.id,'title':payload['title'],'status':row.status,'attempts':row.attempts,
        'error_code':row.error_code,'document_id':payload['document_id'] if row.status=='done' else None,
        'created_at':iso(row.created_at)}

def admit(db,cid):
    insert=pg_insert if db.bind.dialect.name=='postgresql' else sqlite_insert
    db.execute(insert(models.AiLease).values(slot=-1,owner='queue-admission',expires_at=datetime.now(timezone.utc)).on_conflict_do_nothing(index_elements=['slot']))
    db.query(models.AiLease).filter_by(slot=-1).with_for_update().first()
    pending=db.query(models.Job).filter(models.Job.kind=='knowledge',models.Job.status.in_(['pending','processing']))
    if pending.count()>=100 or pending.filter(models.Job.dedupe_key.like('knowledge:'+cid+':%')).count()>=10:
        raise AppError(503,'AI_QUEUE_FULL','Reference processing is busy. Try again after queued documents finish.',retryable=True)

@router.post('',status_code=202)
def create(data:KnowledgeWrite,user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    if not get_settings().jobs_enabled:raise AppError(503,'JOBS_UNAVAILABLE','Background processing is unavailable')
    payload=data.model_dump(mode='json',exclude_unset=True)
    content=payload.get('content') or ''
    if not content.strip() or len(chunk_text(content))>64:raise AppError(422,'DOCUMENT_TOO_LARGE','Use at most 64 reference chunks; split a larger document into sections')
    # Serialize centre admission and retain the same resource identity across retries.
    db.query(models.User).filter_by(id=user.id).with_for_update().first()
    digest=hashlib.sha256(json.dumps(payload,sort_keys=True).encode()).hexdigest()
    key='knowledge:'+user.id+':'+digest
    old=db.query(models.Job).filter_by(dedupe_key=key).first()
    if old:return view(old)
    admit(db,user.id)
    payload.update(center_id=user.id,uploaded_by=user.id,document_id=models.new_id(),metadata={'category':payload.get('category','general'),'audience':payload.get('audience') or 'clinical'})
    enqueue(db,'knowledge',payload,key);db.commit()
    return view(db.query(models.Job).filter_by(dedupe_key=key).one())

@router.get('')
def list_(user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    rows=page.rows(db.query(models.Job).filter(models.Job.kind=='knowledge',models.Job.dedupe_key.like('knowledge:'+user.id+':%')).order_by(models.Job.created_at.desc()))
    return [view(row) for row in rows]

@router.get('/{jid}')
def get(jid:str,user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    row=db.get(models.Job,jid)
    if not row or row.kind!='knowledge' or not row.dedupe_key.startswith('knowledge:'+user.id+':'):raise AppError(404,'NOT_FOUND','Reference job not found')
    return view(row)

@router.post('/{jid}/retry',status_code=202)
def retry(jid:str,user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    if not get_settings().jobs_enabled:raise AppError(503,'JOBS_UNAVAILABLE','Background processing is unavailable')
    db.query(models.User).filter_by(id=user.id).with_for_update().first()
    admit(db,user.id)
    row=db.query(models.Job).filter_by(id=jid).with_for_update().first()
    if not row or row.kind!='knowledge' or not row.dedupe_key.startswith('knowledge:'+user.id+':'):raise AppError(404,'NOT_FOUND','Reference job not found')
    if row.status!='failed':raise AppError(409,'INVALID_JOB_STATE','Only failed jobs can be retried')
    from datetime import datetime,timezone
    row.status='pending';row.attempts=0;row.error_code=None;row.available_at=datetime.now(timezone.utc)
    db.commit();return view(row)

def process(payload):
    from ..db import SessionLocal
    with SessionLocal() as db:
        if db.get(models.KnowledgeDocument,payload['document_id']):return
        actor=db.get(models.User,payload['uploaded_by'])
        if not actor or actor.deleted_at is not None or actor.role!='center_head':raise AppError(403,'FORBIDDEN','Reference uploader is no longer active')
        ingest(db,center_id=payload['center_id'],uploaded_by=actor.id,title=payload['title'],content=payload['content'],source=payload.get('source'),metadata=payload['metadata'],document_id=payload['document_id'])
