from __future__ import annotations
from datetime import datetime, timezone, date, timedelta
import time
from fastapi import APIRouter, Body, Depends, Query, Form, File, UploadFile, Request
from sqlalchemy.orm import Session
from ..pagination import Page
from ..operations import OperationRoute, commit_result
from ..db import get_db
from .. import models
from ..security import get_current_user, require_roles
from ..tenancy import get_child, center_id_for
from ..serializers import home_plan_dict, diet_plan_dict, ai_draft_dict, model_dict
from ..validation import parse_dt, ensure_list, ensure_dict, req_str, bounded_num
from ..errors import AppError
from ..services.ai_provider import GenerationClient as GeminiClient
from ..services.ai_limits import ai_budget
from ..services.rag import retrieve
from ..services.ai_context import ai_child_context
from ..services.center_time import today,aware,center_zone
from ..services.plan_schedule import occurrence_window, scheduled_on, weekday_index
from ..operations import commit_result

home_router=APIRouter(prefix="/home-plans",tags=["home-plans"],route_class=OperationRoute,dependencies=[Depends(ai_budget)])
diet_router=APIRouter(prefix="/diet-plans",tags=["diet-plans"],route_class=OperationRoute,dependencies=[Depends(ai_budget)])

def _progress_log_dict(db: Session, log, log_type: str) -> dict:
    """Serialize a task/meal log with the review state the UI actually uses.

    Historical logs store ``completed`` on the log row and the clinician review
    state on ``Verification``.  The redesigned Centre Head progress UI expects
    pending/approved/rejected, so expose the canonical verification state here
    without changing the parent-facing write contract.
    """
    out=model_dict(log)
    verification=(
        db.query(models.Verification)
        .filter_by(log_id=log.id, log_type=log_type)
        .order_by(models.Verification.created_at.desc())
        .first()
    )
    if verification:
        out["status"]=verification.status
    elif out.get("status") in {None, "completed"}:
        out["status"]="pending"
    out['verification_id']=verification.id if verification else None
    if log_type=='home':out['image_url']=log.evidence_url
    return out

def _validate_guidelines(v,field,allow_strings=False):
    arr=ensure_list(v,field,50)
    out=[]
    for x in arr:
        if allow_strings and isinstance(x,str): out.append(x); continue
        if not isinstance(x,dict): raise AppError(422,"VALIDATION_ERROR",f"{field} entries must be objects")
        out.append({"category":str(x.get("category","general"))[:40],"title":str(x.get("title","")).strip()[:200],"description":str(x.get("description","")).strip()[:3000]})
    return out

def _recurrence(item, field):
    frequency=item.get('frequency','daily')
    if frequency not in {'daily','weekly'}:
        raise AppError(422,'VALIDATION_ERROR',f'Invalid {field} frequency')
    days=ensure_list(item.get('days_of_week',[]),'days_of_week',7)
    if any(weekday_index(day) is None for day in days):
        raise AppError(422,'VALIDATION_ERROR','days_of_week must contain valid weekday names or integers 0-6 (Monday=0)')
    return frequency,days


def _validate_home(data:dict, child_id:str|None=None):
    title=req_str(data,"title",1,200); start=parse_dt(data.get("start_date"),"start_date"); end=parse_dt(data.get("end_date"),"end_date")
    if end<=start: raise AppError(422,"VALIDATION_ERROR","end_date must be after start_date")
    tasks=ensure_list(data.get("tasks",[]),"tasks",10); seen=set(); clean=[]
    if not tasks:raise AppError(422,'VALIDATION_ERROR','A home plan requires at least one task')
    for i,t in enumerate(tasks):
        if not isinstance(t,dict): raise AppError(422,"VALIDATION_ERROR","tasks entries must be objects")
        tid=str(t.get("task_id") or f"task-{i+1}")[:80]
        if tid in seen: raise AppError(422,"VALIDATION_ERROR","task_id values must be unique")
        seen.add(tid); tod=t.get("time_of_day","morning")
        if tod not in {"morning","afternoon","evening"}: raise AppError(422,"VALIDATION_ERROR","Invalid time_of_day")
        freq,days=_recurrence(t,'task')
        clean.append({**t,"task_id":tid,"title":req_str(t,'title',1,200),"time_of_day":tod,"duration_min":int(bounded_num(t.get("duration_min",10),"duration_min",1,240,True)),"frequency":freq,"days_of_week":days,"goals":ensure_list(t.get("goals",[]),"goals",30),"benefits":ensure_list(t.get("benefits",[]),"benefits",30),"materials":ensure_list(t.get("materials",[]),"materials",30),"instructions":ensure_list(t.get("instructions",[]),"instructions",30),"target_count":int(bounded_num(t.get("target_count",1),"target_count",1,100,True))})
    return {"title":title,"description":str(data.get("description") or ""),"general_guidelines":_validate_guidelines(data.get("general_guidelines",[]),"general_guidelines"),"dos":[str(x) for x in ensure_list(data.get("dos",[]),"dos",50)],"donts":[str(x) for x in ensure_list(data.get("donts",[]),"donts",50)],"caregiver_instructions":ensure_dict(data.get("caregiver_instructions",{}),"caregiver_instructions"),"safety":[str(x) for x in ensure_list(data.get("safety",[]),"safety",50)],"notes":str(data.get("notes") or ""),"start_date":start,"end_date":end,"tasks":clean,"ai_draft_diff":data.get("ai_draft_diff")}

def _validate_diet(data:dict):
    title=req_str(data,"title",1,200); start=parse_dt(data.get("start_date"),"start_date"); end=parse_dt(data.get("end_date"),"end_date")
    if end<=start: raise AppError(422,"VALIDATION_ERROR","end_date must be after start_date")
    meals=ensure_list(data.get("meals",[]),"meals",30); clean=[]; seen=set()
    if not meals:raise AppError(422,'VALIDATION_ERROR','A diet plan requires at least one meal')
    for i,m in enumerate(meals):
        if not isinstance(m,dict): raise AppError(422,"VALIDATION_ERROR","meal entries must be objects")
        mid=str(m.get("meal_id") or f"meal-{i+1}")[:80]
        if mid in seen: raise AppError(422,"VALIDATION_ERROR","meal_id values must be unique")
        seen.add(mid); mt=m.get("meal_time")
        if mt not in {"breakfast","lunch","dinner","snack"}: raise AppError(422,"VALIDATION_ERROR","Invalid meal_time")
        foods=ensure_list(m.get("foods",[]),"foods",50)
        for f in foods:
            if not isinstance(f,dict) or not str(f.get("name") or "").strip(): raise AppError(422,"VALIDATION_ERROR","Each food requires a name")
        frequency,days=_recurrence(m,'meal')
        clean.append({**m,"meal_id":mid,"name":req_str(m,'name',1,200),"meal_time":mt,"scheduled_time":str(m.get("scheduled_time") or ""),"calories_approx":int(bounded_num(m.get("calories_approx",0),"calories_approx",0,10000,True)),"foods":foods,"frequency":frequency,"days_of_week":days})
    return {"title":title,"description":str(data.get("description") or data.get("notes") or ""),"start_date":start,"end_date":end,"general_guidelines":_validate_guidelines(data.get("general_guidelines",[]),"general_guidelines"),"meals":clean,"dos":_validate_guidelines(data.get("dos",[]),"dos"),"donts":_validate_guidelines(data.get("donts",[]),"donts"),"caregiver_instructions":ensure_dict(data.get("caregiver_instructions",{}),"caregiver_instructions"),"safety":_validate_guidelines(data.get("safety",[]),"safety"),"notes":str(data.get("notes") or data.get("description") or "")}

def _ai_context(db,user,c,kind):
    base={'child':ai_child_context(db,user,c,kind)}
    query="home therapy activities caregiver routine safety" if kind=="home" else "nutrition feeding diet allergies meal guidance"
    base["retrieved_knowledge"]=retrieve(db,center_id=c.center_id,query=query,top_k=6,
        category='home-plan-context-rag' if kind=='home' else 'diet-context-rag')
    return base

def _draft(db,user,c,kind):
    from ..services.provider_boundary import ProviderGuard,release_read
    guard=ProviderGuard.capture(db,user,c)
    ctx=_ai_context(db,user,c,kind)
    if kind=="home":
        system="You are a clinical planning assistant. Produce conservative caregiver home activities grounded only in supplied child context and retrieved knowledge. Never diagnose or prescribe medication. Output JSON only."
        prompt=f"Context: {ctx}\nReturn a home-plan JSON object with title, description, start_date, end_date, general_guidelines (objects), dos (strings), donts (strings), caregiver_instructions (object of string arrays), safety (strings), notes, and <=10 tasks. Each task needs task_id,title,description,icon,time_of_day,duration_min,frequency,days_of_week,goals,benefits,materials,instructions,target_count. Use ISO dates and make it a 4-week draft requiring therapist approval."
    else:
        system="You are a nutrition planning assistant supporting pediatric therapy. Use supplied allergy/feeding context and retrieved knowledge. Do not diagnose, prescribe medication, or invent allergies. Output JSON only."
        prompt=f"Context: {ctx}\nReturn a diet-plan JSON object with title,description,start_date,end_date,general_guidelines,dos,donts,safety (guideline objects), caregiver_instructions, notes, and meals. Meals need meal_id,name,description,meal_time,scheduled_time,calories_approx,foods,instructions,frequency,days_of_week. Create a 4-week draft requiring clinician approval."
    release_read(db)
    from ..services import ai_trace
    started=time.perf_counter();client=GeminiClient();content=ai_trace.generate(db,user,c,client,system,prompt,kind+'_plan',knowledge=ctx.get('retrieved_knowledge'))
    user,c=guard.revalidate(db)
    validated=_validate_home(content,c.id) if kind=="home" else _validate_diet(content)
    structured={k:(v.isoformat() if isinstance(v,datetime) else v) for k,v in validated.items()}
    d=models.AiDraft(center_id=c.center_id,child_id=c.id,generated_by=user.id,type=f"{kind}_plan",status="pending",content="",structured_content=structured,model_used=client.model);db.add(d);db.flush()
    ai_trace.accept(db,structured,d)
    usage=getattr(client,'usage',{})
    db.add(models.AiCall(center_id=c.center_id,called_by=user.id,child_id=c.id,endpoint=f'/{kind}-plans/ai-draft',model=client.model,input_tokens=int(usage.get('promptTokenCount',0)),output_tokens=int(usage.get('candidatesTokenCount',0)),latency_ms=int((time.perf_counter()-started)*1000),redacted_request={'task':kind},response_summary='Draft generated; clinical content omitted'))
    commit_result(db,ai_draft_dict(d));return d

def _serialize_validated(vals: dict) -> dict:
    return {k:(v.isoformat() if isinstance(v,datetime) else v) for k,v in vals.items()}

def _replace_active(db: Session, model, *, child_id: str) -> None:
    retired=datetime.now(timezone.utc)
    for plan in db.query(model).filter_by(child_id=child_id,is_active=True).with_for_update():
        plan.is_active=False
        plan.retired_at=retired
    # Flush the deactivation before inserting the replacement so the partial
    # unique index is respected regardless of ORM statement ordering.
    db.flush()

def _approve_home(db,user,d):
    get_child(db,user,d.child_id,True)
    d=db.query(models.AiDraft).filter_by(id=d.id).populate_existing().with_for_update().one()
    if d.status=="approved":
        existing=db.query(models.HomePlan).filter_by(draft_id=d.id).order_by(models.HomePlan.created_at.desc()).first()
        if existing:return existing
        raise AppError(409,"INVALID_DRAFT_STATE","Approved draft has no linked plan")
    if d.status!="pending": raise AppError(409,"INVALID_DRAFT_STATE","Draft cannot be approved")
    c=db.query(models.Child).filter_by(id=d.child_id).with_for_update().first()
    if not c:raise AppError(404,"NOT_FOUND","Child not found")
    get_child(db,user,c.id,True); vals=_validate_home(d.structured_content or {})
    _replace_active(db,models.HomePlan,child_id=c.id)
    p=models.HomePlan(center_id=c.center_id,child_id=c.id,therapist_id=d.generated_by,title=vals["title"],description=vals["description"],general_guidelines=vals["general_guidelines"],dos=vals["dos"],donts=vals["donts"],caregiver_instructions=vals["caregiver_instructions"],safety=vals["safety"],notes=vals["notes"],start_date=vals["start_date"],end_date=vals["end_date"],tasks=vals["tasks"],ai_draft_diff=vals["ai_draft_diff"],is_active=True,draft_id=d.id)
    db.add(p); d.status="approved"; d.approved_by=user.id; d.approved_at=datetime.now(timezone.utc); db.commit(); return p

def _approve_diet(db,user,d):
    get_child(db,user,d.child_id,True)
    d=db.query(models.AiDraft).filter_by(id=d.id).populate_existing().with_for_update().one()
    if d.status=="approved":
        existing=db.query(models.DietPlan).filter_by(draft_id=d.id).order_by(models.DietPlan.created_at.desc()).first()
        if existing:return existing
        raise AppError(409,"INVALID_DRAFT_STATE","Approved draft has no linked plan")
    if d.status!="pending": raise AppError(409,"INVALID_DRAFT_STATE","Draft cannot be approved")
    c=db.query(models.Child).filter_by(id=d.child_id).with_for_update().first()
    if not c:raise AppError(404,"NOT_FOUND","Child not found")
    get_child(db,user,c.id,True); vals=_validate_diet(d.structured_content or {})
    _replace_active(db,models.DietPlan,child_id=c.id)
    p=models.DietPlan(center_id=c.center_id,child_id=c.id,therapist_id=d.generated_by,draft_id=d.id,is_active=True,**vals)
    db.add(p); d.status="approved"; d.approved_by=user.id; d.approved_at=datetime.now(timezone.utc); db.commit(); return p


def _preserve_logged_items(db,plan,values,kind):
    model=models.HomeTaskLog if kind=='home' else models.MealLog
    plan_field='home_plan_id' if kind=='home' else 'diet_plan_id'
    item_field='task_id' if kind=='home' else 'meal_id'
    entries=ensure_list(values['tasks' if kind=='home' else 'meals'],'tasks' if kind=='home' else 'meals',30)
    if any(not isinstance(entry,dict) for entry in entries):raise AppError(422,'VALIDATION_ERROR','Plan actions must be objects')
    keep={str(entry.get(item_field)) for entry in entries}
    logged={value for (value,) in db.query(getattr(model,item_field)).filter(getattr(model,plan_field)==plan.id).distinct()}
    if logged-keep:raise AppError(409,'LOGGED_ITEM_REMOVAL','Items with progress logs cannot be removed from a plan')
    original={str(entry.get(item_field)):entry for entry in getattr(plan,'tasks' if kind=='home' else 'meals') or []}
    if any(str(entry.get(item_field)) in logged and entry!=original.get(str(entry.get(item_field))) for entry in entries):
        raise AppError(409,'LOGGED_ITEM_IMMUTABLE','Instructions with recorded evidence must be preserved. Create a replacement plan to change them.')

def _log_day(db,plan,supplied=None):
    current=today(db,plan.center_id)
    try:day=date.fromisoformat(supplied) if supplied else current
    except (ValueError,TypeError):raise AppError(422,'VALIDATION_ERROR','log_date must be YYYY-MM-DD')
    if day not in {current,current-timedelta(days=1)}:raise AppError(422,'INVALID_LOG_DATE','Log today or yesterday only')
    if not plan.is_active or day>aware(plan.end_date).astimezone(center_zone(db,plan.center_id)).date():raise AppError(409,'PLAN_EXPIRED','This plan is inactive or expired')
    if day<aware(plan.start_date).astimezone(center_zone(db,plan.center_id)).date():raise AppError(409,'PLAN_NOT_STARTED','This plan has not started yet')
    return day


def _merge_patch(base, patch):
    merged=dict(base)
    for key,value in patch.items():
        merged[key]=_merge_patch(merged[key],value) if isinstance(value,dict) and isinstance(merged.get(key),dict) else value
    return merged


def _update_draft(db,user,draft_id,data,kind):
    draft=db.get(models.AiDraft,draft_id)
    if not draft or draft.center_id!=center_id_for(user) or draft.type!=kind+'_plan':
        raise AppError(404,'NOT_FOUND','Draft not found')
    get_child(db,user,draft.child_id,True)
    draft=db.query(models.AiDraft).filter_by(id=draft_id).populate_existing().with_for_update().one()
    if draft.status not in {'pending','approved'}:
        raise AppError(409,'INVALID_DRAFT_STATE','Draft cannot be edited')
    plan=None
    if draft.status=='approved':
        model=models.HomePlan if kind=='home' else models.DietPlan
        plan=db.query(model).filter_by(draft_id=draft.id,child_id=draft.child_id,center_id=draft.center_id).with_for_update().one_or_none()
        if not plan:raise AppError(409,'INVALID_DRAFT_STATE','Approved draft has no linked plan')
    from ..services.edit_versions import require_edit_version
    require_edit_version(plan or draft,data.pop('expected_edit_version',None))
    base=(home_plan_dict(plan) if kind=='home' else diet_plan_dict(plan)) if plan else ensure_dict(draft.structured_content,'structured_content')
    patch=ensure_dict(data['structured_content'],'structured_content') if 'structured_content' in data else {k:v for k,v in data.items() if k not in {'childId','child_id'}}
    merged=_merge_patch(base,patch)
    if plan:_preserve_logged_items(db,plan,merged,kind)
    values=_validate_home(merged) if kind=='home' else _validate_diet(merged)
    draft.structured_content=_serialize_validated(values)
    if plan:
        for key,value in values.items():setattr(plan,key,value)
    db.commit()
    return (home_plan_dict(plan) if kind=='home' else diet_plan_dict(plan)) if plan else ai_draft_dict(draft)

@home_router.post("")
def home_create(data:dict=Body(...),user=Depends(require_roles("therapist")),db:Session=Depends(get_db,scope="function")):
    c=get_child(db,user,data.get("child_id"),True)
    c=db.query(models.Child).filter_by(id=c.id).with_for_update().first()
    vals=_validate_home(data); _replace_active(db,models.HomePlan,child_id=c.id)
    p=models.HomePlan(center_id=c.center_id,child_id=c.id,therapist_id=user.id,is_active=True,**vals);db.add(p);db.flush();return commit_result(db,home_plan_dict(p))
@home_router.get("/active")
def home_active(childId:str=Query(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    get_child(db,user,childId);p=db.query(models.HomePlan).filter_by(child_id=childId,is_active=True).order_by(models.HomePlan.created_at.desc()).first();
    if not p:raise AppError(404,"NOT_FOUND","No active home plan")
    return home_plan_dict(p,user)
@home_router.get("/pending")
def home_pending(childId:str=Query(...),user=Depends(require_roles('center_head','therapist','lead_therapist','dietician','clinical_psychologist')),db:Session=Depends(get_db,scope="function")):
    get_child(db,user,childId);d=db.query(models.AiDraft).filter_by(child_id=childId,type="home_plan",status="pending").order_by(models.AiDraft.created_at.desc()).first();
    if not d:raise AppError(404,"NOT_FOUND","No pending home-plan draft")
    return ai_draft_dict(d)
@home_router.post("/{child_id}/ai-draft")
def home_ai(child_id:str,user=Depends(require_roles("therapist","lead_therapist")),db:Session=Depends(get_db,scope="function")):return ai_draft_dict(_draft(db,user,get_child(db,user,child_id,True),"home"))
@home_router.patch("/drafts/{draft_id}")
def home_draft_update(draft_id:str,data:dict=Body(...),user=Depends(require_roles("therapist","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    return _update_draft(db,user,draft_id,data,'home')
@home_router.post("/drafts/{draft_id}/approve")
def home_approve(draft_id:str,user=Depends(require_roles("therapist","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    d=db.get(models.AiDraft,draft_id)
    if not d or d.center_id!=center_id_for(user) or d.type!="home_plan":raise AppError(404,"NOT_FOUND","Draft not found")
    return home_plan_dict(_approve_home(db,user,d))
@home_router.patch("/{plan_id}")
def home_update(plan_id:str,data:dict=Body(...),user=Depends(require_roles("therapist","lead_therapist")),db:Session=Depends(get_db,scope="function")):
    p=db.get(models.HomePlan,plan_id)
    if not p or p.center_id!=center_id_for(user):raise AppError(404,"NOT_FOUND","Plan not found")
    get_child(db,user,p.child_id,True)
    p=db.query(models.HomePlan).filter_by(id=plan_id).populate_existing().with_for_update().one()
    from ..services.edit_versions import require_edit_version
    require_edit_version(p,data.pop('expected_edit_version',None))
    merged=_merge_patch(home_plan_dict(p),data)
    _preserve_logged_items(db,p,merged,'home');vals=_validate_home(merged)
    for k,v in vals.items():setattr(p,k,v)
    if p.draft_id:
        d=db.get(models.AiDraft,p.draft_id)
        if d:d.structured_content={k:(v.isoformat() if isinstance(v,datetime) else v) for k,v in vals.items()}
    db.commit();return home_plan_dict(p)
def _home_occurrence(db,user,plan_id,task_id,log_date,*,require_scheduled=False):
    plan=db.get(models.HomePlan,plan_id)
    if not plan:raise AppError(404,'NOT_FOUND','Plan not found')
    child=get_child(db,user,plan.child_id,True)
    plan=db.query(models.HomePlan).filter_by(id=plan_id).populate_existing().with_for_update().one()
    day=_log_day(db,plan,log_date)
    task=next((t for t in (plan.tasks or []) if str(t.get('task_id'))==task_id),None)
    if not task or task.get('archived'):raise AppError(404,'NOT_FOUND','Task not found')
    query=db.query(models.HomeTaskLog).filter_by(home_plan_id=plan.id,task_id=task_id,child_id=child.id)
    start,end=occurrence_window(task,day)
    query=query.filter(models.HomeTaskLog.log_date>=start,models.HomeTaskLog.log_date<end)
    log=query.populate_existing().with_for_update().first()
    if require_scheduled and not log and not scheduled_on(task,day):
        raise AppError(422,'CARE_ITEM_NOT_SCHEDULED','This task is not scheduled for that day')
    verification=db.query(models.Verification).filter_by(log_id=log.id,log_type='home').populate_existing().with_for_update().one_or_none() if log else None
    return plan,child,day,log,verification


def _unreviewed(log,verification,user):
    if log.logged_by!=user.id:raise AppError(403,'FORBIDDEN','Only your own progress evidence can be changed')
    if log.status in {'approved','rejected'} or (verification and verification.status in {'approved','rejected'}):
        raise AppError(409,'LOG_ALREADY_REVIEWED','This task has already been reviewed and cannot be changed or undone')


def _log_result(db,log,verification,kind):
    db.flush()
    value=_progress_log_dict(db,log,kind)
    # Keep the current meal-log object and success flag while restoring the
    # original identifiers/envelopes for consumers that need the review item.
    result=model_dict(log) if kind=='diet' else {}
    return {**result,'success':True,'log':value,'verification':model_dict(verification) if verification else None}


@home_router.post("/{plan_id}/tasks/{task_id}/log")
def home_log(request:Request,plan_id:str,task_id:str,note:str=Form("Completed"),log_date:str|None=Form(None),image:UploadFile|None=File(None),user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function")):
    from ..services.storage import save_upload_sync,commit_upload,enqueue_replaced_media,delete_media_file
    from pathlib import Path
    note=req_str({'note':note},'note',0,5000)
    plan,child,day,log,verification=_home_occurrence(db,user,plan_id,task_id,log_date,require_scheduled=True)
    if image and log:_unreviewed(log,verification,user)
    path=None;url=None
    if image:
        identity=(user.id,center_id_for(user),user.role)
        snapshot=(plan.child_id,plan.updated_at,day,log.id if log else None)
        db.rollback()  # No pooled transaction/row lock during upload or Blob I/O.
        path,url=save_upload_sync(image,category='evidence',allowed={'image/jpeg':'.jpg','image/png':'.png','image/webp':'.webp'},max_bytes=5*1024*1024)
    try:
        if image:
            user=get_current_user(request,request.headers.get('authorization'),db)
            if identity!=(user.id,center_id_for(user),user.role):raise AppError(409,'ACCESS_CHANGED','Your access changed during upload')
            plan,child,day,log,verification=_home_occurrence(db,user,plan_id,task_id,log_date,require_scheduled=True)
            if snapshot!=(plan.child_id,plan.updated_at,day,log.id if log else None):
                raise AppError(409,'PLAN_CHANGED','The task or progress record changed during upload; refresh before trying again')
            if log:_unreviewed(log,verification,user)
        if not log:
            log=models.HomeTaskLog(center_id=child.center_id,home_plan_id=plan.id,child_id=child.id,task_id=task_id,logged_by=user.id,status='completed',notes=note,log_date=day)
            db.add(log);db.flush()
            verification=models.Verification(center_id=child.center_id,log_id=log.id,log_type='home',child_id=child.id)
            db.add(verification)
        if image:
            enqueue_replaced_media(db,log.evidence_url)
            log.evidence_url=url;log.notes=note
            return commit_upload(db,path,lambda:_log_result(db,log,verification,'home'))
        return commit_result(db,_log_result(db,log,verification,'home'))
    except Exception:
        db.rollback()
        if path:
            # The durable orphan reservation covers provider/cleanup failures.
            try:delete_media_file(Path(path))
            except Exception:pass
        raise
@home_router.delete("/{plan_id}/tasks/{task_id}/log",status_code=204)
def home_unlog(plan_id:str,task_id:str,log_date:str|None=None,user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function")):
    from ..services.storage import enqueue_replaced_media
    _,_,_,log,verification=_home_occurrence(db,user,plan_id,task_id,log_date)
    if log:
        _unreviewed(log,verification,user)
        enqueue_replaced_media(db,log.evidence_url)
        if verification:db.delete(verification)
        db.delete(log)
    db.commit();return None

@home_router.get("/{plan_id}/task-logs")
def home_task_logs(plan_id:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    p=db.get(models.HomePlan,plan_id)
    if not p:raise AppError(404,"NOT_FOUND","Plan not found")
    get_child(db,user,p.child_id)
    rows=(page.rows(db.query(models.HomeTaskLog).filter_by(home_plan_id=p.id).order_by(models.HomeTaskLog.logged_at.asc())))
    return [_progress_log_dict(db,row,"home") for row in rows]

@diet_router.post("")
def diet_create(data:dict=Body(...),user=Depends(require_roles("therapist","dietician")),db:Session=Depends(get_db,scope="function")):
    c=get_child(db,user,data.get("child_id"),True)
    c=db.query(models.Child).filter_by(id=c.id).with_for_update().first()
    vals=_validate_diet(data); _replace_active(db,models.DietPlan,child_id=c.id)
    p=models.DietPlan(center_id=c.center_id,child_id=c.id,therapist_id=user.id,is_active=True,**vals);db.add(p);db.flush();return commit_result(db,diet_plan_dict(p))
@diet_router.get("/active")
def diet_active(childId:str=Query(...),user=Depends(get_current_user),db:Session=Depends(get_db,scope="function")):
    get_child(db,user,childId);p=db.query(models.DietPlan).filter_by(child_id=childId,is_active=True).order_by(models.DietPlan.created_at.desc()).first();
    if not p:raise AppError(404,"NOT_FOUND","No active diet plan")
    return diet_plan_dict(p,user)
@diet_router.get("/pending")
def diet_pending(childId:str=Query(...),user=Depends(require_roles('center_head','therapist','lead_therapist','dietician','clinical_psychologist')),db:Session=Depends(get_db,scope="function")):
    get_child(db,user,childId);d=db.query(models.AiDraft).filter_by(child_id=childId,type="diet_plan",status="pending").order_by(models.AiDraft.created_at.desc()).first();
    if not d:raise AppError(404,"NOT_FOUND","No pending diet-plan draft")
    return ai_draft_dict(d)
@diet_router.post("/{child_id}/ai-draft")
def diet_ai(child_id:str,user=Depends(require_roles("therapist","dietician")),db:Session=Depends(get_db,scope="function")):return ai_draft_dict(_draft(db,user,get_child(db,user,child_id,True),"diet"))
@diet_router.patch("/drafts/{draft_id}/update")
@diet_router.patch("/drafts/{draft_id}")
def diet_draft_update(draft_id:str,data:dict=Body(...),user=Depends(require_roles("therapist","dietician")),db:Session=Depends(get_db,scope="function")):
    return _update_draft(db,user,draft_id,data,'diet')
@diet_router.post("/drafts/{draft_id}/approve")
def diet_approve(draft_id:str,user=Depends(require_roles("therapist","dietician")),db:Session=Depends(get_db,scope="function")):
    d=db.get(models.AiDraft,draft_id)
    if not d or d.center_id!=center_id_for(user) or d.type!="diet_plan":raise AppError(404,"NOT_FOUND","Draft not found")
    return diet_plan_dict(_approve_diet(db,user,d))
@diet_router.patch('/{plan_id}')
def diet_update(plan_id:str,data:dict=Body(...),user=Depends(require_roles('therapist','dietician')),db:Session=Depends(get_db,scope='function')):
    p=db.get(models.DietPlan,plan_id)
    if not p or p.center_id!=center_id_for(user):raise AppError(404,'NOT_FOUND','Plan not found')
    get_child(db,user,p.child_id,True)
    p=db.query(models.DietPlan).filter_by(id=plan_id).populate_existing().with_for_update().one()
    from ..services.edit_versions import require_edit_version
    require_edit_version(p,data.pop('expected_edit_version',None))
    merged=_merge_patch(diet_plan_dict(p),data)
    _preserve_logged_items(db,p,merged,'diet')
    for key,value in _validate_diet(merged).items():setattr(p,key,value)
    db.commit()
    return diet_plan_dict(p)

@diet_router.post("/{plan_id}/meals/{meal_id}/log")
def diet_log(plan_id:str,meal_id:str,data:dict=Body(default={}),user=Depends(require_roles("parent")),db:Session=Depends(get_db,scope="function")):
    p=db.get(models.DietPlan,plan_id)
    if not p:raise AppError(404,"NOT_FOUND","Plan not found")
    c=get_child(db,user,p.child_id,True)
    p=db.query(models.DietPlan).filter_by(id=plan_id).populate_existing().with_for_update().one()
    day=_log_day(db,p,data.get("log_date"))
    meal=next((m for m in p.meals or [] if str(m.get('meal_id'))==meal_id),None)
    if meal is None:raise AppError(404,"NOT_FOUND","Meal not found")
    query=db.query(models.MealLog).filter_by(diet_plan_id=p.id,meal_id=meal_id,child_id=c.id)
    start,end=occurrence_window(meal,day)
    query=query.filter(models.MealLog.log_date>=start,models.MealLog.log_date<end)
    existing=query.first()
    if existing:
        verification=db.query(models.Verification).filter_by(log_id=existing.id,log_type='diet').first()
        return _log_result(db,existing,verification,'diet')
    if not scheduled_on(meal,day):raise AppError(422,'CARE_ITEM_NOT_SCHEDULED','This meal is not scheduled for that day')
    if data.get('status','completed')!='completed':raise AppError(422,'VALIDATION_ERROR','A new meal log must be completed')
    l=models.MealLog(center_id=c.center_id,diet_plan_id=p.id,child_id=c.id,meal_id=meal_id,logged_by=user.id,status="completed",notes=req_str({"note":data.get("notes") or ""},"note",0,5000),log_date=day);db.add(l);db.flush()
    verification=models.Verification(center_id=c.center_id,log_id=l.id,log_type='diet',child_id=c.id);db.add(verification)
    return commit_result(db,_log_result(db,l,verification,'diet'))

@diet_router.get("/{plan_id}/meal-logs")
def diet_meal_logs(plan_id:str,user=Depends(get_current_user),db:Session=Depends(get_db,scope="function"),page:Page=Depends()):
    p=db.get(models.DietPlan,plan_id)
    if not p:raise AppError(404,"NOT_FOUND","Plan not found")
    get_child(db,user,p.child_id)
    rows=(page.rows(db.query(models.MealLog).filter_by(diet_plan_id=p.id).order_by(models.MealLog.logged_at.asc())))
    return [_progress_log_dict(db,row,"diet") for row in rows]
