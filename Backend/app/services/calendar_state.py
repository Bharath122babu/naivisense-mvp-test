"""Connection identity and event bindings; never expose credentials to the UI."""
from datetime import datetime, timezone
from .. import models
from ..errors import AppError

def current_connection(db, center_id):
    return db.query(models.CalendarConnection).filter_by(center_id=center_id).order_by(
        models.CalendarConnection.created_at.desc(),models.CalendarConnection.id.desc()).first()

def adopt_legacy(db, profile):
    if profile is None:return None
    profile=db.query(models.CenterProfile).filter_by(user_id=profile.user_id).populate_existing().with_for_update().one()
    connection=current_connection(db,profile.user_id)
    if connection is None and profile.google_refresh_token_encrypted:
        connection=models.CalendarConnection(center_id=profile.user_id,
            subject='legacy:'+(profile.google_email or profile.user_id),email=profile.google_email,
            token_encrypted=profile.google_refresh_token_encrypted,calendar_id='primary',state='active')
        db.add(connection);db.flush()
        # Freeze existing event ownership before future credentials can replace it.
        for session in db.query(models.Session).filter(models.Session.center_id==profile.user_id,
                models.Session.calendar_event_id.is_not(None)):
            db.add(models.CalendarBinding(center_id=profile.user_id,session_id=session.id,
                connection_id=connection.id,event_id=session.calendar_event_id,
                state='synced' if session.calendar_sync_status=='synced' else 'pending',
                meet_state='ready' if session.meeting_link else 'preparing',applied_version=-1))
        db.flush()
    return connection

def binding_for(db, session, connection):
    row=db.query(models.CalendarBinding).filter_by(session_id=session.id,connection_id=connection.id).first()
    if row is None:
        row=models.CalendarBinding(center_id=session.center_id,session_id=session.id,
            connection_id=connection.id,event_id=session.calendar_event_id or 'ns'+session.id,
            state='pending',meet_state='preparing' if session.mode=='online' else 'not_needed')
        db.add(row);db.flush()
    return row

def connect(db,profile,subject,email,token):
    prior=adopt_legacy(db,profile)
    if prior and prior.state=='retired':prior=None
    if prior:
        same=prior.subject==subject or prior.subject.startswith('legacy:') and bool(email) and email==prior.email
        if not same:
            remaining=db.query(models.CalendarBinding.id).filter_by(connection_id=prior.id).filter(
                models.CalendarBinding.state.notin_(['removed','retained'])).first()
            if remaining:
                raise AppError(409,'GOOGLE_ACCOUNT_CHANGE_BLOCKED',
                    'Reconnect the original Google account. Existing Calendar events must be removed through the app before switching accounts.')
            prior.state='disconnected';prior.token_encrypted=None
            prior=None
    if prior is None:
        prior=models.CalendarConnection(center_id=profile.user_id,subject=subject,email=email,
            calendar_id='primary',token_encrypted=token,state='active')
        db.add(prior)
    else:
        prior.subject=subject;prior.email=email;prior.token_encrypted=token
        prior.state='active';prior.error_code=None
    profile.google_email=email;profile.google_refresh_token_encrypted=token
    profile.google_connected_at=datetime.now(timezone.utc)
    db.flush()
    return prior

def connection_snapshot(db,connection_id):
    row=db.get(models.CalendarConnection,connection_id,populate_existing=True)
    if not row or row.state!='active' or not row.token_encrypted:
        raise AppError(409,'GOOGLE_DISCONNECTED','Reconnect the centre Google Calendar.')
    profile=db.get(models.CenterProfile,row.center_id,populate_existing=True)
    if not profile or profile.google_refresh_token_encrypted!=row.token_encrypted:
        raise AppError(409,'GOOGLE_CONNECTION_CHANGED','Calendar connection changed. Refresh and retry.')
    return {'id':row.id,'center_id':row.center_id,'calendar_id':row.calendar_id,'token_encrypted':row.token_encrypted}

def fail_connection(db,snapshot,code):
    row=db.get(models.CalendarConnection,snapshot['id'],populate_existing=True)
    if row and row.token_encrypted==snapshot['token_encrypted']:
        row.state='reconnect_required';row.error_code=code
    profile=db.get(models.CenterProfile,snapshot['center_id'],populate_existing=True)
    if profile and profile.google_refresh_token_encrypted==snapshot['token_encrypted']:
        profile.google_refresh_token_encrypted=None
    db.commit()
