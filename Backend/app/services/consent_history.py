"""Append measured consent changes; do not synthesize events for legacy rows."""
import hashlib
import json
from datetime import datetime,timezone
from sqlalchemy import event,inspect
from .. import models
from ..db import SessionLocal
from ..errors import AppError
from ..validation import parse_dt


@event.listens_for(SessionLocal,'before_flush',insert=True)
def consent_changes(db,*_):
    for row in set(db.dirty)|set(db.deleted):
        if isinstance(row,models.ConsentEvent) and (row in db.deleted or db.is_modified(row)):
            raise AppError(409,'IMMUTABLE_CONSENT_HISTORY','Record a new consent event instead of changing history')
    for child in list(db.new)+list(db.dirty):
        if not isinstance(child,models.Child):continue
        state=inspect(child)
        changed=state.attrs.consent_record.history.has_changes()
        guardian_changed=state.attrs.parent_id.history.has_changes() and child not in db.new
        if not changed and not guardian_changed:continue
        consent=child.consent_record or {}
        # Replacing a guardian never transfers the previous guardian's AI grant.
        if guardian_changed:
            consent={**consent,'allow_external_ai':False,'external_ai_providers':[],
                'confirmed':False,'given_by':None,'given_at':None,'policy_version':'backend-v1',
                'recorded_by':db.info.get('actor_id'),'recorded_at':datetime.now(timezone.utc).isoformat(),
                'revoked_due_to':'guardian_changed'}
            child.consent_record=consent
        if not consent and child in db.new:continue
        if not child.id:child.id=models.new_id()
        allowed=consent.get('allow_external_ai')
        decision='granted' if allowed is True else 'revoked' if allowed is False else 'unknown'
        providers=consent.get('external_ai_providers')
        providers=providers if isinstance(providers,list) else ['gemini'] if allowed is True else []
        db.add(models.ConsentEvent(center_id=child.center_id,child_id=child.id,
            recorded_by=db.info.get('actor_id'),guardian_id=child.parent_id,purpose='external_ai',
            authority='guardian_change_revocation' if guardian_changed else 'guardian_recorded' if db.info.get('actor_id')==child.parent_id else 'centre_recorded' if db.info.get('actor_id') else 'unknown_writer',
            decision=decision,providers=providers,effective_at=parse_dt(consent['given_at']) if consent.get('given_at') else parse_dt(consent['recorded_at']) if guardian_changed else None,
            record_hash=hashlib.sha256(json.dumps(consent,sort_keys=True,default=str).encode()).hexdigest()))


@event.listens_for(SessionLocal,'do_orm_execute')
def no_bulk_consent_rewrite(state):
    if (state.is_update or state.is_delete) and state.bind_mapper and state.bind_mapper.class_ is models.ConsentEvent:
        raise AppError(409,'IMMUTABLE_CONSENT_HISTORY','Consent history is append only')
