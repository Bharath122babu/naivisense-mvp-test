from __future__ import annotations
from fastapi import APIRouter, Body, Depends, Query
from fastapi.responses import RedirectResponse,HTMLResponse
from typing import Literal
from sqlalchemy.orm import Session
from ..db import get_db
from .. import models
from ..security import require_roles
from ..tenancy import center_id_for
from ..errors import AppError
from ..validation import parse_dt, bounded_num
from ..services.google_calendar import auth_url, exchange_code, create_event, update_event, delete_event,disconnect,consume_state,state_claims

router=APIRouter(prefix="/google",tags=["google"])
@router.get("/callback")
def callback(code:str|None=Query(None),state:str|None=Query(None),error:str|None=Query(None),db:Session=Depends(get_db,scope="function")):
    from ..config import get_settings
    if not state:raise AppError(422,'VALIDATION_ERROR','OAuth state is required')
    claims=state_claims(state)
    outcome='error'
    if code and not error:
        try:exchange_code(db,code,state);outcome='connected'
        except AppError as exc:
            db.rollback();outcome='permission_required' if exc.code=='GOOGLE_PERMISSION_REQUIRED' else 'error'
    else:
        consume_state(db,state);outcome='cancelled' if error=='access_denied' else 'error'
    if claims.get('platform')=='android':
        messages={'connected':'Google Calendar connected. Return to MVP Testing to see the connection.',
            'cancelled':'Connection cancelled. Your Calendar was not connected.',
            'permission_required':'Calendar permission was not granted. Return to the app and reconnect with Calendar event access.',
            'error':'Google Calendar could not connect. Return to the app and try again.'}
        return HTMLResponse('<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>NaiviSense Calendar</title></head><body style="font-family:system-ui;padding:32px;max-width:560px;margin:auto"><h1>NaiviSense</h1><p>'+messages[outcome]+'</p></body></html>',headers={'Cache-Control':'no-store','Referrer-Policy':'no-referrer','Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'"})
    url=get_settings().public_app_url
    if url:return RedirectResponse(url.rstrip('/')+'/#/center-head/profile?google='+outcome,status_code=303)
    return {'connected':outcome=='connected'}
@router.get("/auth")
def auth(platform:Literal['web','android']='web',user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):return {"url":auth_url(db,user.id,platform)}

@router.get('/status')
def status(user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    from ..config import get_settings
    settings=get_settings();profile=db.get(models.CenterProfile,user.id)
    configured=bool(settings.google_client_id and settings.google_client_secret)
    connected=bool(profile and profile.google_refresh_token_encrypted)
    return {'configured':configured,'connected':connected,'email':profile.google_email if connected else None,
        'connected_at':profile.google_connected_at if connected else None,'calendar':'primary','scope':'https://www.googleapis.com/auth/calendar.events'}

@router.delete('/connection')
def disconnect_calendar(user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    return disconnect(db,user.id)

@router.post('/sync-upcoming')
def sync_upcoming(user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    from datetime import datetime,timezone
    from ..services.jobs import enqueue
    profile=db.get(models.CenterProfile,user.id)
    if not profile or not profile.google_refresh_token_encrypted:raise AppError(409,'GOOGLE_NOT_CONNECTED','Connect Google Calendar first')
    sessions=db.query(models.Session).filter(models.Session.center_id==user.id,models.Session.status=='scheduled',
        models.Session.mode=='online',models.Session.scheduled_at>=datetime.now(timezone.utc)).all()
    for session in sessions:
        session.calendar_version+=1;session.calendar_sync_status='pending'
        enqueue(db,'calendar',{'session_id':session.id,'version':session.calendar_version},'calendar:'+session.id)
    db.commit()
    return {'queued':len(sessions)}
@router.post("/meet")
def meet(data:dict=Body(...),user=Depends(require_roles("center_head","therapist")),db:Session=Depends(get_db,scope="function")):
    from datetime import datetime, timezone
    sid=data.get("sessionId") or data.get("session_id")
    if not sid: raise AppError(422,"VALIDATION_ERROR","session_id is required")
    s=db.get(models.Session,sid)
    if not s or s.center_id!=center_id_for(user):raise AppError(404,"NOT_FOUND","Session not found")
    if user.role=="therapist" and s.therapist_id!=user.id: raise AppError(403,"FORBIDDEN","This is not your session")
    if s.calendar_event_id and s.meeting_link:
        return {"meeting_link":s.meeting_link}
    e=create_event(db,s.center_id,summary="NaiviSense therapy session",start=s.scheduled_at,end=s.end_at,with_meet=True)
    s.meeting_link=e.get("hangoutLink");s.calendar_event_id=e.get("id");s.calendar_provider="google"
    s.calendar_sync_status="synced";s.calendar_synced_at=datetime.now(timezone.utc)
    db.commit();return {"meeting_link":s.meeting_link}
@router.post("/calendar")
def calendar_create(data:dict=Body(...),user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):
    cid=center_id_for(user);start=parse_dt(data.get("scheduledAt") or data.get("scheduled_at"),"scheduled_at");duration=int(bounded_num(data.get("durationMin") or data.get("duration_min") or 45,"duration_min",15,240,True));from datetime import timedelta
    return create_event(db,cid,summary=str(data.get("summary") or data.get("childName") or "NaiviSense session"),start=start,end=start+timedelta(minutes=duration),attendees=[x for x in [data.get("parentEmail"),data.get("therapistEmail")] if x],with_meet=bool(data.get("withMeet",True)))
@router.put("/calendar")
def calendar_update(data:dict=Body(...),user=Depends(require_roles("center_head","therapist")),db:Session=Depends(get_db,scope="function")):
    event_id=data.get("eventId") or data.get("event_id")
    if not event_id:raise AppError(422,"VALIDATION_ERROR","eventId is required")
    _calendar_permission(db,user,event_id)
    body={k:v for k,v in data.items() if k in {"summary","description","start","end","attendees"}};return update_event(db,center_id_for(user),event_id,body)
@router.delete("/calendar/{event_id}",status_code=204)
def calendar_delete(event_id:str,user=Depends(require_roles("center_head","therapist")),db:Session=Depends(get_db,scope="function")):
    _calendar_permission(db,user,event_id)
    delete_event(db,center_id_for(user),event_id)
    db.query(models.Session).filter_by(center_id=center_id_for(user),calendar_event_id=event_id).update(
        {"calendar_event_id":None,"meeting_link":None,"calendar_sync_status":"disabled"},synchronize_session=False)
    db.commit()
    return None

def _calendar_permission(db,user,event_id):
    if user.role=="therapist":
        session=db.query(models.Session).filter_by(center_id=center_id_for(user),therapist_id=user.id,calendar_event_id=event_id).first()
        if not session: raise AppError(403,"FORBIDDEN","Calendar event is not linked to your session")
