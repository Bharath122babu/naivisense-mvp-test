"""Project saved appointments to their pinned Google connection."""
from datetime import datetime,timezone,timedelta
from sqlalchemy import update
from .. import models
from ..db import SessionLocal
from ..errors import AppError
from ..serializers import iso
from .calendar_state import adopt_legacy,binding_for,connection_snapshot

def queue(db,session,*,recheck=False):
    from .jobs import enqueue
    profile=db.get(models.CenterProfile,session.center_id)
    connection=adopt_legacy(db,profile) if profile else None
    # A booking is durable independently of its external event or meeting link.
    if session.mode!='online' or session.status=='cancelled':session.meeting_link=None
    wants=session.status=='scheduled' and (session.mode=='online' or bool(connection and connection.sync_offline))
    if not connection or connection.state!='active' or not connection.token_encrypted:
        session.calendar_sync_status=('cleanup_required' if session.calendar_event_id else
            'not_connected' if session.mode=='online' and session.status=='scheduled' else 'disabled')
        if session.calendar_event_id:
            session.calendar_version+=1
            enqueue(db,'calendar',{'session_id':session.id,'version':session.calendar_version,
                **({'connection_id':connection.id} if connection else {})},'calendar:'+session.id)
        return
    old=db.query(models.CalendarBinding).filter(models.CalendarBinding.session_id==session.id,
        models.CalendarBinding.connection_id!=connection.id,models.CalendarBinding.state.notin_(['removed','retained'])).first()
    if old:
        session.calendar_sync_status='connection_changed';session.meeting_link=None
        return
    if not wants and not session.calendar_event_id:
        session.calendar_sync_status='disabled';session.calendar_provider=None
        return
    binding=binding_for(db,session,connection)
    if wants and binding.state=='removed':binding.event_id='ns'+session.id+'v'+str(session.calendar_version+1)
    if wants and binding.state=='drifted' and not recheck:
        session.calendar_sync_status='drifted';session.meeting_link=None
        return
    session.calendar_version+=1
    session.calendar_provider='google';session.calendar_event_id=binding.event_id
    session.calendar_sync_status='pending' if wants else 'cancellation_pending'
    if session.mode=='online' and wants:session.meeting_link=None
    binding.state='pending'
    binding.meet_state='preparing' if wants and session.mode=='online' else 'not_needed'
    binding.error_code=None
    enqueue(db,'calendar',{'session_id':session.id,'version':session.calendar_version,
        'connection_id':connection.id},'calendar:'+session.id)

def _instant(value):
    try:return datetime.fromisoformat(value.replace('Z','+00:00')).astimezone(timezone.utc)
    except (ValueError,AttributeError):return None

def deliver(payload,*,guard=None):
    from .google_calendar import get_event,create_event,update_event,delete_event
    from .jobs import _calendar_audience,enqueue
    from .provider_boundary import release_read
    with SessionLocal() as db:
        session=db.get(models.Session,payload['session_id'])
        if not session or session.calendar_version!=payload['version']:return
        if not payload.get('connection_id'):
            # Upgrade legacy work only after credentials can pin its ownership.
            profile=db.get(models.CenterProfile,session.center_id)
            connection=adopt_legacy(db,profile) if profile else None
            if not connection or connection.state!='active' or not connection.token_encrypted:
                raise AppError(409,'GOOGLE_NOT_CONNECTED','Reconnect the original centre Calendar to reconcile its saved event.')
            queue(db,session);db.commit();return
        connection=connection_snapshot(db,payload['connection_id'])
        binding=db.query(models.CalendarBinding).filter_by(session_id=session.id,connection_id=connection['id']).first()
        if not binding:return
        row=db.get(models.CalendarConnection,connection['id'])
        wants=session.status!='cancelled' and (session.mode=='online' or row.sync_offline)
        if payload.get('check_only') and (not wants or session.calendar_sync_status!='synced'):return
        version=session.calendar_version;event_id=binding.event_id
        audience=_calendar_audience(db,session)
        desired={'start':{'dateTime':iso(session.scheduled_at)},'end':{'dateTime':iso(session.end_at)},
            'summary':'NaiviSense appointment','location':session.offline_location or '' if session.mode=='offline' else '',
            'visibility':'private','guestsCanModify':False,'guestsCanInviteOthers':False,'guestsCanSeeOtherGuests':False}
        online=session.mode=='online';first=binding.applied_version<0
        session_id=session.id;center_id=session.center_id
        release_read(db)
        try:
            event=get_event(db,center_id,event_id,connection=connection)
            if not wants:
                if event:delete_event(db,center_id,event_id,connection=connection)
                state='removed';link=None;meet='not_needed'
            else:
                if event is None and not first:
                    raise AppError(409,'GOOGLE_EVENT_REMOVED','The Google event was deleted. Review this appointment before restoring it.')
                if event is None:
                    if payload.get('check_only'):raise AppError(409,'GOOGLE_EVENT_REMOVED','Google event was deleted. Review before restoring.')
                    event=create_event(db,center_id,event_id=event_id,summary=desired['summary'],
                        start=_instant(desired['start']['dateTime']),end=_instant(desired['end']['dateTime']),
                        attendees=list(audience[2]),with_meet=online,location=desired['location'],connection=connection)
                if not event:raise AppError(409,'GOOGLE_EVENT_REMOVED','The Google event is unavailable. Review this appointment.')
                # Preserve Google RSVP fields for unchanged guests. Only patch actual changes.
                guests={item.get('email','').lower():item for item in event.get('attendees',[])}
                patch={key:value for key,value in desired.items() if
                    (_instant(event.get(key,{}).get('dateTime'))!=_instant(value['dateTime']) if key in {'start','end'}
                     else event.get(key,False if isinstance(value,bool) else '')!=value)}
                if set(guests)!=set(email.lower() for email in audience[2]):
                    patch['attendees']=[{'email':email,**({'responseStatus':guests[email.lower()]['responseStatus']}
                        if email.lower() in guests and guests[email.lower()].get('responseStatus') else {})} for email in audience[2]]
                conference=event.get('conferenceData') or {}
                conference_state=(conference.get('createRequest') or {}).get('status',{}).get('statusCode')
                link=event.get('hangoutLink') or next((entry.get('uri') for entry in conference.get('entryPoints',[]) if entry.get('entryPointType')=='video'),None)
                if payload.get('check_only') and (patch or online and not link):
                    raise AppError(409,'GOOGLE_EVENT_DRIFT','Google differs from the saved appointment. Review before applying the app booking.')
                if online and not link and conference_state!='pending':
                    patch['conferenceData']={'createRequest':{'requestId':event_id+'m'+str(version),
                        'conferenceSolutionKey':{'type':'hangoutsMeet'}}}
                elif not online and conference:patch['conferenceData']=None
                if patch:
                    event=update_event(db,center_id,event_id,patch,connection=connection,etag=event.get('etag'))
                    if not event:raise AppError(409,'GOOGLE_EVENT_REMOVED','Google event was removed during synchronization.')
                conference=event.get('conferenceData') or {}
                link=event.get('hangoutLink') or next((entry.get('uri') for entry in conference.get('entryPoints',[]) if entry.get('entryPointType')=='video'),None)
                if online and not link:
                    raise AppError(502,'MEETING_LINK_PENDING','Appointment is saved; Google Meet is still preparing.',retryable=True)
                state='synced';meet='ready' if online else 'not_needed'
                if not online:link=None
        except AppError as error:
            db.rollback()
            current_session=db.get(models.Session,session_id,populate_existing=True)
            if not current_session or current_session.calendar_version!=version:return
            binding=db.query(models.CalendarBinding).filter_by(session_id=session_id,connection_id=connection['id']).first()
            if binding:
                binding.error_code=error.code
                if error.code=='MEETING_LINK_PENDING':
                    binding.meet_state='preparing';binding.applied_version=version
                if error.code in {'GOOGLE_EVENT_REMOVED','GOOGLE_EVENT_DRIFT'}:binding.state='drifted'
            if error.code in {'GOOGLE_EVENT_REMOVED','GOOGLE_EVENT_DRIFT'}:
                db.execute(update(models.Session).where(models.Session.id==session_id,models.Session.calendar_version==version).values(calendar_sync_status='drifted',meeting_link=None))
            db.commit()
            raise
        db.expire_all()
        if guard:guard.revalidate(db)
        live=db.get(models.Session,session_id,populate_existing=True)
        binding=db.query(models.CalendarBinding).filter_by(session_id=session_id,connection_id=connection['id']).first()
        if binding.state=='retained':db.commit();return
        # Record remote side effects even if a newer booking now needs reconciliation.
        binding.etag=event.get('etag') if event else None
        binding.applied_version=version;binding.state=state;binding.meet_state=meet
        binding.error_code=None;binding.last_success_at=datetime.now(timezone.utc)
        current=db.get(models.CalendarConnection,connection['id'],populate_existing=True)
        if current.token_encrypted!=connection['token_encrypted'] or current.state!='active':
            binding.state='cleanup_required';db.commit();return
        current.last_success_at=datetime.now(timezone.utc);current.error_code=None
        if not live:db.commit();return
        if live.calendar_version!=version or _calendar_audience(db,live)!=audience:
            queue(db,live);db.commit();return
        live.calendar_sync_status='synced' if state=='synced' else 'disabled'
        live.meeting_link=link;live.calendar_synced_at=datetime.now(timezone.utc)
        if state=='removed':live.calendar_event_id=None;live.calendar_provider=None
        child=db.get(models.Child,live.child_id)
        for uid in {live.center_id,live.therapist_id,child.parent_id if child else None}-{None}:
            enqueue(db,'realtime',{'user_id':uid,'event':'sessionUpdated','data':{'sessionId':live.id,'childId':live.child_id}},f'calendar-notify:{live.id}:{version}:{uid}')
        db.commit()

def enqueue_checks(db,center_id=None):
    from .jobs import enqueue
    now=datetime.now(timezone.utc)
    query=db.query(models.CalendarBinding,models.Session).join(models.Session,models.Session.id==models.CalendarBinding.session_id).join(
        models.CalendarConnection,models.CalendarConnection.id==models.CalendarBinding.connection_id).filter(
        models.CalendarConnection.state=='active',models.CalendarBinding.state=='synced',
        models.Session.calendar_sync_status=='synced',models.Session.status=='scheduled',models.Session.end_at>=now,
        models.Session.scheduled_at<now+timedelta(days=43))
    if center_id:query=query.filter(models.Session.center_id==center_id)
    count=0
    for binding,session in query.order_by(models.CalendarBinding.last_success_at.asc(),models.Session.id).limit(100):
        if not center_id and binding.last_success_at and (now-binding.last_success_at.replace(tzinfo=timezone.utc)).total_seconds()<600:continue
        enqueue(db,'calendar_check',{'session_id':session.id,'version':session.calendar_version,'connection_id':binding.connection_id,'check_only':True},
            'calendar-check:'+session.id+':'+str(int(now.timestamp())//600))
        count+=1
    return count
