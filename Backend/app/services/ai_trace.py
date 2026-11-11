"""Persist minimum provenance and outcome without storing raw prompts/answers."""
import hashlib
import json
from sqlalchemy import update
from .. import models
from ..db import SessionLocal
from ..config import get_settings
from .provider_boundary import release_read,_versions
from ..serializers import iso


def digest(value):
    return hashlib.sha256(json.dumps(value,sort_keys=True,default=str,separators=(',',':'),ensure_ascii=False).encode()).hexdigest()


def generate(db,actor,child,client,system,prompt,purpose,*,knowledge=None,text=False,**kwargs):
    ident=models.new_id()
    manifest={'context_schema':'care-context-v1','actor_role':actor.role,'child_version':iso(child.updated_at),
        'context_scope':'parent' if purpose=='parent_chat' else 'clinical',
        'omissions':list(db.info.get('ai_context_omissions',[])),
        'resource_revisions':_versions(db,child.center_id,child.id),
        'sources':list(db.info.get('ai_context_sources',[])),
        'knowledge':[{'document_id':row.get('document_id'),'chunk_id':row.get('chunk_id'),
                      'generation':(row.get('metadata') or {}).get('generation'),
                      'content_hash':digest(row.get('content'))} for row in knowledge or []]}
    row=models.AiGenerationRun(id=ident,center_id=child.center_id,child_id=child.id,actor_id=actor.id,
        purpose=purpose,provider=getattr(client,'provider',get_settings().ai_generation_provider),model=client.model,
        status='started',manifest=manifest,prompt_hash=digest([system,prompt]))
    release_read(db)
    with SessionLocal() as trace_db:trace_db.add(row);trace_db.commit()
    db.info['ai_generation_run_id']=ident
    try:
        result=client.generate_text(system,prompt,**kwargs) if text else client.generate_json(system,prompt,**kwargs)
    except Exception as error:
        with SessionLocal() as trace_db:
            trace_db.execute(update(models.AiGenerationRun).where(models.AiGenerationRun.id==ident).values(
                status='failed',error_code=getattr(error,'code','AI_PROVIDER_FAILURE')));trace_db.commit()
        raise
    with SessionLocal() as trace_db:
        trace_db.execute(update(models.AiGenerationRun).where(models.AiGenerationRun.id==ident).values(
            status='provider_returned_unaccepted',output_hash=digest(result)));trace_db.commit()
    return result


def accept(db,result,draft=None):
    ident=db.info.get('ai_generation_run_id')
    if ident:
        row=db.get(models.AiGenerationRun,ident)
        if row and row.actor_id==db.info.get('actor_id'):
            row.status='accepted';row.output_hash=digest(result);row.draft_id=draft.id if draft else None
    return ident
