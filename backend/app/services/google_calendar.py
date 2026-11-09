from __future__ import annotations
import secrets,hashlib
from datetime import datetime, timedelta, timezone
from urllib.parse import urlencode, quote
import httpx, jwt
from sqlalchemy.orm import Session,object_session
from sqlalchemy import update
from ..config import get_settings
from ..errors import AppError
from .. import models
from ..security import encrypt_secret, decrypt_secret
from ..serializers import iso
from .provider_boundary import release_read

settings=get_settings()
AUTH="https://accounts.google.com/o/oauth2/v2/auth"; TOKEN="https://oauth2.googleapis.com/token"; CAL="https://www.googleapis.com/calendar/v3"; USERINFO="https://openidconnect.googleapis.com/v1/userinfo"
CALENDAR_SCOPE='https://www.googleapis.com/auth/calendar.events'
ATTEMPT_KEY='google_oauth_attempt'


def _upstream_error(response,message):
    retryable=response.status_code in {408,429} or response.status_code>=500
    if response.status_code==403:
        try:
            reasons={item.get('reason') for item in response.json().get('error',{}).get('errors',[])}
            retryable=bool(reasons&{'rateLimitExceeded','userRateLimitExceeded','backendError'})
        except (ValueError,TypeError,AttributeError):pass
    wait=getattr(response,'headers',{}).get('Retry-After')
    details={'retry_after':min(3600,max(1,int(wait)))} if isinstance(wait,str) and wait.isdigit() else None
    return AppError(502,'GOOGLE_UPSTREAM_ERROR',message,details=details,retryable=retryable)

def auth_url(db:Session,center_id:str,platform:str='web')->str:
    if not settings.google_client_id or not settings.google_client_secret: raise AppError(503,"GOOGLE_NOT_CONFIGURED","Google OAuth is not configured")
    now=datetime.now(timezone.utc);nonce=secrets.token_urlsafe(24)
    claims={"center_id":center_id,"nonce":nonce,"platform":platform,"iat":now,"exp":now+timedelta(minutes=10)}
    state=jwt.encode(claims,settings.google_oauth_state_secret,algorithm="HS256")
    row=db.query(models.SystemSetting).filter_by(center_id=center_id,key=ATTEMPT_KEY).first()
    if not row:
        row=models.SystemSetting(center_id=center_id,key=ATTEMPT_KEY,updated_by=center_id);db.add(row)
    row.value={'nonce_hash':hashlib.sha256(nonce.encode()).hexdigest(),'used':False}
    db.commit()
    params={"client_id":settings.google_client_id,"redirect_uri":settings.google_redirect_uri,"response_type":"code","scope":"openid email https://www.googleapis.com/auth/calendar.events","access_type":"offline","prompt":"consent","state":state}
    return AUTH+"?"+urlencode(params)

def state_claims(state):
    try:
        claims=jwt.decode(state,settings.google_oauth_state_secret,algorithms=['HS256'],options={'require':['exp','iat','center_id','nonce']})
        if not isinstance(claims['center_id'],str) or not isinstance(claims['nonce'],str):raise ValueError()
        return claims
    except Exception: raise AppError(400,"INVALID_OAUTH_STATE","OAuth state is invalid or expired")


def consume_state(db,state):
    claims=state_claims(state)
    row=db.query(models.SystemSetting).filter_by(center_id=claims['center_id'],key=ATTEMPT_KEY).first()
    expected=hashlib.sha256(claims['nonce'].encode()).hexdigest()
    if not row or row.value.get('used') or row.value.get('nonce_hash')!=expected:
        raise AppError(400,'INVALID_OAUTH_STATE','This connection attempt expired or was already used. Start again.')
    value=dict(row.value)
    changed=db.execute(update(models.SystemSetting).where(models.SystemSetting.id==row.id,models.SystemSetting.value==value).values(value={**value,'used':True})).rowcount
    if changed!=1:raise AppError(400,'INVALID_OAUTH_STATE','Connection attempt already used')
    db.commit()
    return claims

def exchange_code(db:Session, code:str, state:str)->str:
    claims=consume_state(db,state);center_id=claims['center_id'];p=db.get(models.CenterProfile,center_id)
    if not p: raise AppError(404,"NOT_FOUND","Center not found")
    release_read(db)
    try:
        with httpx.Client(timeout=20) as c:
            r=c.post(TOKEN,data={"code":code,"client_id":settings.google_client_id,"client_secret":settings.google_client_secret,"redirect_uri":settings.google_redirect_uri,"grant_type":"authorization_code"})
            if r.status_code>=400: raise AppError(502,"GOOGLE_OAUTH_FAILED","Google OAuth token exchange failed")
            t=r.json()
    except (httpx.HTTPError,ValueError):raise AppError(502,'GOOGLE_OAUTH_FAILED','Google connection failed. Start the connection again.',retryable=True)
    if CALENDAR_SCOPE not in str(t.get('scope','')).split():
        raise AppError(403,'GOOGLE_PERMISSION_REQUIRED','Approve Calendar event access to connect the centre calendar')
    refresh=t.get("refresh_token")
    if not refresh: raise AppError(400,"GOOGLE_OAUTH_FAILED","Google did not return an offline refresh token")
    email=None;subject=None
    # Resolve display email through the authenticated OIDC userinfo endpoint;
    # never trust claims from an unverified ID token.
    access=t.get("access_token")
    if access:
        try:
            with httpx.Client(timeout=10) as c:
                info=c.get(USERINFO,headers={"Authorization":f"Bearer {access}"})
                if info.status_code==200:
                    identity=info.json()
                    if identity.get('email_verified') is True:
                        email=identity.get('email');subject=identity.get('sub')
        except (httpx.HTTPError,ValueError):
            pass
    if not email or not subject:
        raise AppError(502,'GOOGLE_IDENTITY_UNAVAILABLE','Could not verify the connected Google account. Start again.',retryable=True)
    db.rollback()
    row=db.query(models.SystemSetting).filter_by(center_id=center_id,key=ATTEMPT_KEY).first()
    value=dict(row.value) if row else {}
    if value.get('nonce_hash')!=hashlib.sha256(claims['nonce'].encode()).hexdigest() or value.get('invalidated'):
        raise AppError(400,'INVALID_OAUTH_STATE','Connection attempt cancelled. Start again.')
    changed=db.execute(update(models.SystemSetting).where(models.SystemSetting.id==row.id,models.SystemSetting.value==value).values(value={**value,'completed':True})).rowcount
    if changed!=1:raise AppError(400,'INVALID_OAUTH_STATE','Connection attempt changed. Start again.')
    p=db.get(models.CenterProfile,center_id)
    actor=db.get(models.User,center_id)
    if not actor or actor.deleted_at is not None or actor.role!='center_head':raise AppError(403,'FORBIDDEN','Centre head is no longer active')
    from .calendar_state import connect
    connect(db,p,subject,email,encrypt_secret(refresh))
    db.commit(); return center_id


def disconnect(db,center_id):
    profile=db.get(models.CenterProfile,center_id)
    if not profile:raise AppError(404,'NOT_FOUND','Centre profile not found')
    from .calendar_state import adopt_legacy
    connection=adopt_legacy(db,profile)
    token=decrypt_secret(profile.google_refresh_token_encrypted) if profile.google_refresh_token_encrypted else None
    if connection:
        connection.state='disconnected';connection.token_encrypted=None
    row=db.query(models.SystemSetting).filter_by(center_id=center_id,key=ATTEMPT_KEY).first()
    if row:row.value={**row.value,'used':True,'invalidated':True}
    profile.google_refresh_token_encrypted=None;profile.google_email=None;profile.google_connected_at=None
    db.commit()
    revoked=True
    if token:
        try:
            with httpx.Client(timeout=20) as client:
                result=client.post('https://oauth2.googleapis.com/revoke',data={'token':token})
                revoked=result.status_code in (200,400)
        except httpx.HTTPError:revoked=False
    return {'connected':False,'revocation_confirmed':revoked}

def _access_token(profile:models.CenterProfile,connection=None)->str:
    from .calendar_state import adopt_legacy,connection_snapshot,fail_connection
    db=object_session(profile)
    if connection is None:
        row=adopt_legacy(db,profile)
        if not row:raise AppError(409,'GOOGLE_NOT_CONNECTED','Connect Google Calendar in centre settings.')
        connection=connection_snapshot(db,row.id)
    else:
        live=connection_snapshot(db,connection['id'])
        if live!=connection:raise AppError(409,'GOOGLE_CONNECTION_CHANGED','Calendar connection changed.')
    rt=decrypt_secret(connection['token_encrypted'])
    release_read(db)
    try:
        with httpx.Client(timeout=20) as client:
            response=client.post(TOKEN,data={'refresh_token':rt,'client_id':settings.google_client_id,
                'client_secret':settings.google_client_secret,'grant_type':'refresh_token'})
            if response.status_code>=400:
                if response.json().get('error')=='invalid_grant':
                    fail_connection(db,connection,'GOOGLE_DISCONNECTED')
                    raise AppError(409,'GOOGLE_DISCONNECTED','Google access expired or was revoked. Reconnect the original account.')
                raise _upstream_error(response,'Could not refresh Google access token')
            token=response.json().get('access_token')
            if not token:raise AppError(502,'GOOGLE_INVALID_RESPONSE','Google did not return access credentials.',retryable=True)
            return token
    except (httpx.HTTPError,ValueError):
        raise AppError(502,'GOOGLE_UNAVAILABLE','Google could not be reached. The appointment is saved; sync will retry.',retryable=True)


def _event_request(db,center_id,method,event_id=None,*,body=None,params=None,connection=None,etag=None):
    from .calendar_state import adopt_legacy,connection_snapshot
    profile=db.get(models.CenterProfile,center_id)
    if not profile:raise AppError(404,'NOT_FOUND','Centre profile not found')
    if connection is None:
        if db.new or db.dirty or db.deleted:raise RuntimeError('Calendar provider calls require committed booking writes')
        row=adopt_legacy(db,profile)
        if not row:raise AppError(409,'GOOGLE_NOT_CONNECTED','Connect Google Calendar first.')
        connection_id=row.id
        db.commit()  # Adopted ownership must survive release_read's rollback.
        connection=connection_snapshot(db,connection_id)
    if connection['center_id']!=center_id:raise AppError(403,'FORBIDDEN','Calendar belongs to another centre')
    token=_access_token(profile,connection)
    url=CAL+'/calendars/'+quote(connection['calendar_id'],safe='')+'/events'
    if event_id:url+='/'+quote(event_id,safe='')
    headers={'Authorization':'Bearer '+token}
    if etag:headers['If-Match']=etag
    try:
        with httpx.Client(timeout=20) as client:
            response=client.request(method,url,headers=headers,params=params,json=body)
        if response.status_code in (404,410):return None
        if response.status_code==409 and method=='POST':
            return get_event(db,center_id,body['id'],connection=connection)
        if response.status_code==412:
            raise AppError(409,'GOOGLE_EVENT_CHANGED','Google event changed during synchronization. Retry will compare it again.',retryable=True)
        if response.status_code==401:
            raise AppError(502,'GOOGLE_AUTH_RETRY','Google rejected temporary access. Sync will refresh access and retry.',retryable=True)
        if response.status_code>=400:raise _upstream_error(response,'Google Calendar request failed')
        return {} if response.status_code==204 else response.json()
    except (httpx.HTTPError,ValueError):
        raise AppError(502,'GOOGLE_UNAVAILABLE','Google could not be reached. Sync will retry.',retryable=True)


def get_event(db,center_id,event_id,*,connection=None):
    event=_event_request(db,center_id,'GET',event_id,connection=connection)
    return None if event and event.get('status')=='cancelled' else event


def create_event(db,center_id,*,summary,start,end,description='',attendees=None,with_meet=False,event_id=None,connection=None,location=None):
    body={'summary':summary,'description':description,'start':{'dateTime':iso(start)},'end':{'dateTime':iso(end)},
        'visibility':'private','guestsCanModify':False,'guestsCanInviteOthers':False,'guestsCanSeeOtherGuests':False}
    if event_id:body['id']=event_id
    if location:body['location']=location
    if attendees:body['attendees']=[{'email':email} for email in attendees]
    params={'sendUpdates':'all' if attendees else 'none'}
    if with_meet:
        body['conferenceData']={'createRequest':{'requestId':event_id or secrets.token_hex(16),
            'conferenceSolutionKey':{'type':'hangoutsMeet'}}}
        params['conferenceDataVersion']='1'
    return _event_request(db,center_id,'POST',body=body,params=params,connection=connection)


def update_event(db,center_id,event_id,body,*,connection=None,etag=None):
    return _event_request(db,center_id,'PATCH',event_id,body=body,params={'sendUpdates':'all','conferenceDataVersion':'1'},connection=connection,etag=etag)


def delete_event(db,center_id,event_id,*,connection=None):
    _event_request(db,center_id,'DELETE',event_id,params={'sendUpdates':'all'},connection=connection)
