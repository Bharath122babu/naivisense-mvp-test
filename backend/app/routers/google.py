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
    if not state:return HTMLResponse('<h1>Connect Google Calendar from NaiviSense</h1><p>Open centre settings and choose Connect Google Calendar. This return address cannot start a connection.</p>',status_code=400,headers={'Cache-Control':'no-store'})
    try:claims=state_claims(state)
    except AppError:
        return HTMLResponse('<h1>Calendar connection expired</h1><p>This connection attempt is invalid or expired. Return to NaiviSense and start Connect Google Calendar again.</p><p><a href="/">Return to NaiviSense</a></p>',status_code=400,headers={'Cache-Control':'no-store','Referrer-Policy':'no-referrer'})
    outcome='error'
    if code and not error:
        try:exchange_code(db,code,state);outcome='connected'
        except AppError as exc:
            db.rollback();outcome='permission_required' if exc.code=='GOOGLE_PERMISSION_REQUIRED' else 'account_change_blocked' if exc.code=='GOOGLE_ACCOUNT_CHANGE_BLOCKED' else 'error'
    else:
        try:consume_state(db,state);outcome='cancelled' if error=='access_denied' else 'error'
        except AppError:db.rollback();outcome='error'
    if claims.get('platform')=='android':
        messages={'connected':'Google Calendar connected. Return to MVP Testing to see the connection.',
            'cancelled':'Connection cancelled. Your Calendar was not connected.',
            'permission_required':'Calendar permission was not granted. Return to the app and reconnect with Calendar event access.',
            'account_change_blocked':'Reconnect the original Google account; existing Calendar events must be resolved before switching accounts.',
            'error':'Google Calendar could not connect. Return to the app and try again.'}
        return HTMLResponse('<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>NaiviSense Calendar</title></head><body style="font-family:system-ui;padding:32px;max-width:560px;margin:auto"><h1>NaiviSense</h1><p>'+messages[outcome]+'</p></body></html>',headers={'Cache-Control':'no-store','Referrer-Policy':'no-referrer','Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'"})
    url=get_settings().public_app_url
    if url:return RedirectResponse(url.rstrip('/')+'/#/center-head/calendar?google='+outcome,status_code=303)
    return {'connected':outcome=='connected'}
@router.get("/auth")
def auth(platform:Literal['web','android']='web',user=Depends(require_roles("center_head")),db:Session=Depends(get_db,scope="function")):return {"url":auth_url(db,user.id,platform)}

@router.get('/status')
def status(user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    from ..config import get_settings
    settings=get_settings();profile=db.get(models.CenterProfile,user.id)
    from ..services.calendar_state import adopt_legacy
    connection=adopt_legacy(db,profile) if profile else None
    if connection:db.commit()
    configured=bool(settings.google_client_id and settings.google_client_secret)
    state=connection.state if connection else 'not_connected'
    connected=bool(connection and state=='active' and profile.google_refresh_token_encrypted)
    counts={}
    from sqlalchemy import func
    for value,count in db.query(models.Session.calendar_sync_status,func.count()).filter(
            models.Session.center_id==user.id,models.Session.status=='scheduled').group_by(models.Session.calendar_sync_status):counts[value]=count
    return {'configured':configured,'connected':connected,'state':state,
        'email':connection.email if connection else None,'connected_at':profile.google_connected_at if profile else None,
        'last_success_at':connection.last_success_at if connection else None,
        'calendar':connection.calendar_id if connection else 'primary','sync_offline':bool(connection and connection.sync_offline),
        'scope':'https://www.googleapis.com/auth/calendar.events','counts':counts,
        'connection_verified':bool(connection and connection.last_success_at)}

@router.put('/preferences')
def preferences(data:dict=Body(...),user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope='function')):
    from ..services.calendar_state import adopt_legacy
    connection=adopt_legacy(db,db.get(models.CenterProfile,user.id))
    if not connection:raise AppError(409,'GOOGLE_NOT_CONNECTED','Connect Google Calendar first.')
    value=data.get('sync_offline')
    if not isinstance(value,bool):raise AppError(422,'VALIDATION_ERROR','Choose whether to export offline appointments.')
    connection.sync_offline=value
    from .sessions import _queue_calendar
    from datetime import datetime,timezone
    sessions=db.query(models.Session).filter(models.Session.center_id==user.id,models.Session.status=='scheduled',
        models.Session.mode=='offline',models.Session.end_at>=datetime.now(timezone.utc)).order_by(models.Session.id).with_for_update().all()
    queued=0
    for session in sessions:
        version=session.calendar_version;_queue_calendar(db,session)
        if version!=session.calendar_version:queued+=1
    db.commit();return {'sync_offline':value,'queued':queued}

@router.delete('/connection')
def disconnect_calendar(user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    return disconnect(db,user.id)

@router.post('/sync-upcoming')
def sync_upcoming(user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope="function")):
    from datetime import datetime,timezone
    from .sessions import _queue_calendar
    profile=db.get(models.CenterProfile,user.id)
    if not profile or not profile.google_refresh_token_encrypted:raise AppError(409,'GOOGLE_NOT_CONNECTED','Connect Google Calendar first')
    sessions=db.query(models.Session).filter(models.Session.center_id==user.id,models.Session.status.in_(['scheduled','cancelled']),
        models.Session.end_at>=datetime.now(timezone.utc)).all()
    queued=0
    for session in sessions:
        version=session.calendar_version
        _queue_calendar(db,session)
        if session.calendar_version!=version:queued+=1
    db.commit()
    return {'queued':queued,'skipped':len(sessions)-queued}

@router.post('/check-upcoming')
def check_upcoming(user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope='function')):
    from ..services.calendar_delivery import enqueue_checks
    count=enqueue_checks(db,user.id);db.commit()
    return {'queued':count}

@router.post('/retain-old-events')
def retain_old_events(data:dict=Body(...),user=Depends(require_roles('center_head')),db:Session=Depends(get_db,scope='function')):
    from ..services.calendar_state import current_connection
    if data.get('confirm_retained_events') is not True:raise AppError(422,'VALIDATION_ERROR','Confirm that old Google events will remain in their original account.')
    profile=db.query(models.CenterProfile).filter_by(user_id=user.id).with_for_update().one()
    connection=current_connection(db,user.id)
    if not connection or connection.state!='disconnected':raise AppError(409,'GOOGLE_STILL_CONNECTED','Disconnect the old Google account before releasing its event mappings.')
    rows=db.query(models.CalendarBinding).filter_by(connection_id=connection.id).filter(models.CalendarBinding.state!='removed').all()
    for binding in rows:
        binding.state='retained'
        session=db.get(models.Session,binding.session_id)
        if session and session.status=='scheduled':
            session.calendar_version+=1;session.calendar_event_id=None;session.calendar_provider=None;session.meeting_link=None
            session.calendar_sync_status='not_connected' if session.mode=='online' else 'disabled'
    connection.state='retired';connection.token_encrypted=None
    db.add(models.AuditEvent(actor_id=user.id,center_id=user.id,action='calendar.old_events_retained',target_id=connection.id,details={'count':len(rows)}))
    db.commit();return {'retained':len(rows)}
@router.post("/meet")
def meet(data:dict=Body(...),user=Depends(require_roles("center_head","therapist")),db:Session=Depends(get_db,scope="function")):
    from .sessions import _ensure_session,_queue_calendar
    sid=data.get('sessionId') or data.get('session_id')
    session=_ensure_session(db,user,sid,True)
    if session.mode!='online' or session.status!='scheduled':raise AppError(409,'INVALID_SESSION_STATE','Meet is available for scheduled online sessions.')
    if session.calendar_sync_status=='synced' and session.meeting_link:return {'meeting_link':session.meeting_link}
    _queue_calendar(db,session);db.commit()
    return {'meeting_link':None,'calendar_sync_status':session.calendar_sync_status}

@router.post('/calendar')
@router.put('/calendar')
@router.delete('/calendar/{event_id}')
def legacy_calendar(event_id:str|None=None,user=Depends(require_roles('center_head','therapist'))):
    raise AppError(409,'USE_SESSION_WORKFLOW','Create, change or cancel the appointment in NaiviSense. Calendar changes follow its saved booking.')


def _calendar_permission(db,user,event_id):
    if user.role=="therapist":
        session=db.query(models.Session).filter_by(center_id=center_id_for(user),therapist_id=user.id,calendar_event_id=event_id).first()
        if not session: raise AppError(403,"FORBIDDEN","Calendar event is not linked to your session")
