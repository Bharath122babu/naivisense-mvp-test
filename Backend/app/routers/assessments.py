from __future__ import annotations
from datetime import datetime, timezone,timedelta
from math import isfinite
from fastapi import APIRouter, Body, Depends, Query
from sqlalchemy.orm import Session
from ..pagination import Page
from ..operations import OperationRoute, commit_result
from ..db import get_db
from .. import models
from ..security import get_current_user, require_roles
from ..tenancy import get_child, center_id_for
from ..serializers import assessment_dict
from ..validation import ensure_dict,req_str
from ..errors import AppError

router=APIRouter(prefix="/assessments",tags=["assessments"],route_class=OperationRoute)
DOMAINS=["attention","social_communication","receptive_language","expressive_language","speech_production","imitation","visual_perception","fine_motor","gross_motor","adl","academics","cognitive","emotional_regulation","behavioral","sensory"]

def _std(items):
    if not isinstance(items,dict):raise AppError(422,"VALIDATION_ERROR","Assessment domains must be objects")
    if not items:return None
    vals=[]
    for v in items.values():
        if not isinstance(v,dict): raise AppError(422,"VALIDATION_ERROR","Assessment domain items must be objects")
        s=v.get("score")
        if not isinstance(s,(int,float)) or isinstance(s,bool) or not isfinite(s) or s<0 or s>3: raise AppError(422,"VALIDATION_ERROR","Assessment score must be between 0 and 3")
        vals.append(float(s))
    return round(sum(vals)/(len(vals)*3)*100)

def _behavior(items):
    if not isinstance(items,dict):raise AppError(422,"VALIDATION_ERROR","Behavioral domain must be an object")
    if not items:return None
    vals=[]
    for v in items.values():
        if not isinstance(v,dict): raise AppError(422,"VALIDATION_ERROR","Behavioral item must be an object")
        if not isinstance(v.get("present"),bool):raise AppError(422,"VALIDATION_ERROR","Behavioral presence must be true or false")
        if not v["present"]: vals.append(3); continue
        intensity=v.get("intensity",3)
        if not isinstance(intensity,(int,float)) or isinstance(intensity,bool) or not isfinite(intensity) or intensity<0 or intensity>5: raise AppError(422,"VALIDATION_ERROR","Behavior intensity must be 0-5")
        vals.append(1 if intensity<=2 else 0)
    return round(sum(vals)/(len(vals)*3)*100)

def _sensory(items):
    if not isinstance(items,dict):raise AppError(422,"VALIDATION_ERROR","Sensory domain must be an object")
    if not items:return None
    vals=[]
    for v in items.values():
        if not isinstance(v,dict): raise AppError(422,"VALIDATION_ERROR","Sensory item must be an object")
        if not isinstance(v.get("pattern"),str) or not v["pattern"].strip():raise AppError(422,"VALIDATION_ERROR","Sensory pattern is required")
        if v.get("pattern")=="typical": vals.append(3); continue
        sev=v.get("severity",3)
        if not isinstance(sev,(int,float)) or isinstance(sev,bool) or not isfinite(sev) or sev<0 or sev>5: raise AppError(422,"VALIDATION_ERROR","Sensory severity must be 0-5")
        vals.append(2 if sev<=2 else 1 if sev<=4 else 0)
    return round(sum(vals)/(len(vals)*3)*100)

def compute(domain_data:dict):
    if not isinstance(domain_data,dict) or set(domain_data)-set(DOMAINS):
        raise AppError(422,"VALIDATION_ERROR","Assessment contains an unsupported domain")
    scores={}
    for d in DOMAINS:
        if d=="behavioral": scores[d]=_behavior(domain_data.get(d,{}))
        elif d=="sensory": scores[d]=_sensory(domain_data.get(d,{}))
        else:scores[d]=_std(domain_data.get(d,{}))
    assessed=[x for x in scores.values() if x is not None]; overall=round(sum(assessed)/len(assessed)) if assessed else 0
    return scores,overall,"green" if overall>=70 else "amber" if overall>=40 else "red"

def _payload(data,actor,child_id):
    a=ensure_dict(data.get("assessment",data),"assessment"); domain=ensure_dict(a.get("domain_data"),"domain_data"); scores,overall,risk=compute(domain)
    if not any(value is not None for value in scores.values()):
        raise AppError(422,"ASSESSMENT_EMPTY","Record at least one measured item before completing an assessment")
    typ=a.get("type","initial")
    if typ not in {"initial","monthly","quarterly"}: raise AppError(422,"VALIDATION_ERROR","Invalid assessment type")
    return dict(type=typ,date=datetime.now(timezone.utc),assessed_by=actor.id,is_complete=True,domain_data=domain,domain_scores=scores,overall_score_pct=overall,developmental_quotient=overall,risk_level=risk,general_notes=req_str({'notes':a.get('general_notes') or ''},'notes',0,5000))

def _snapshot(assessment):return {key:value for key,value in assessment_dict(assessment).items() if key not in {'previous','domain_data'}}

ASSESSMENT_AUTHORS = ("therapist", "lead_therapist", "clinical_psychologist", "center_head")

@router.post("", status_code=201)
def create(
    data: dict = Body(...),
    actor=Depends(require_roles(*ASSESSMENT_AUTHORS)),
    db: Session = Depends(get_db, scope="function"),
):
    child_id = data.get("child_id")
    if not isinstance(child_id, str):
        raise AppError(422, "VALIDATION_ERROR", "child_id is required")
    get_child(db, actor, child_id, True)
    vals = _payload(data, actor, child_id)
    prev = (
        db.query(models.Assessment)
        .filter_by(child_id=child_id)
        .order_by(models.Assessment.date.desc(), models.Assessment.id.desc())
        .first()
    )
    a = models.Assessment(
        center_id=center_id_for(actor),
        child_id=child_id,
        previous=_snapshot(prev) if prev else None,
        **vals,
    )
    db.add(a)
    db.flush()
    from ..services.audit import record_audit
    record_audit(db, actor=actor, action="assessment.created", resource="assessments", target_id=a.id, details={"type": a.type, "overall_score_pct": a.overall_score_pct, "child_id": a.child_id})
    return commit_result(db, assessment_dict(a), 201)

@router.get("")
def list_(childId:str=Query(...),actor=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    get_child(db,actor,childId); return [assessment_dict(x,actor) for x in page.rows(db.query(models.Assessment).filter_by(child_id=childId).order_by(models.Assessment.date.desc()))]

@router.get("/{assessment_id}")
def get(assessment_id:str,actor=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    a=db.get(models.Assessment,assessment_id)
    if not a: raise AppError(404,"NOT_FOUND","Assessment not found")
    get_child(db,actor,a.child_id); return assessment_dict(a,actor)

@router.patch("/{child_id}/latest")
def update_latest(
    child_id: str,
    data: dict = Body(...),
    actor=Depends(require_roles(*ASSESSMENT_AUTHORS)),
    db: Session = Depends(get_db, scope="function"),
):
    get_child(db, actor, child_id, True)
    latest = (
        db.query(models.Assessment)
        .filter_by(child_id=child_id)
        .order_by(models.Assessment.date.desc(), models.Assessment.id.desc())
        .with_for_update()
        .first()
    )
    if not latest:
        raise AppError(404, "NOT_FOUND", "Assessment not found")
    from ..services.edit_versions import require_edit_version
    require_edit_version(latest, data.pop("expected_edit_version", None))
    stamp = latest.date if latest.date.tzinfo else latest.date.replace(tzinfo=timezone.utc)
    if (latest.assessed_by != actor.id and actor.role not in {"center_head", "lead_therapist"}) or datetime.now(timezone.utc) > stamp + timedelta(days=7):
        raise AppError(403, "ASSESSMENT_LOCKED", "Only the author or clinical supervisor can edit an assessment within seven days")
    vals = _payload(data, actor, child_id)
    vals.pop("assessed_by")
    vals.pop("date")
    db.add(models.AuditEvent(
        actor_id=actor.id,
        center_id=latest.center_id,
        action="assessment.updated",
        target_id=latest.id,
        details={"previous_overall_score": latest.overall_score_pct, "previous_domain_scores": latest.domain_scores},
    ))
    prior = (
        db.query(models.Assessment)
        .filter(models.Assessment.child_id == child_id, models.Assessment.id != latest.id)
        .order_by(models.Assessment.date.desc(), models.Assessment.id.desc())
        .first()
    )
    if prior:
        latest.previous = _snapshot(prior)
    elif latest.previous is None:
        latest.previous = _snapshot(latest)
    for k, v in vals.items():
        setattr(latest, k, v)
    db.commit()
    return assessment_dict(latest)
