from __future__ import annotations
import asyncio
from http.cookies import SimpleCookie
from .security import authenticate_access
from .db import SessionLocal
from .config import get_settings
from starlette.concurrency import run_in_threadpool

settings = get_settings()
try:
    import socketio
except ImportError:
    if settings.production_like:
        raise RuntimeError("python-socketio is required in production")
    socketio=None
socket_origins = "*" if settings.tunnel_mode and not settings.production_like else settings.origins

def _authenticate(token):
    with SessionLocal() as db:
        user=authenticate_access(token,db)
        from .services.centre_access import require_active_centre,require_password_change
        require_active_centre(db,user)
        require_password_change(user)
        return user.id,user.id if user.role=='center_head' else user.center_id

if socketio:
    class AuthorizedRedisManager(socketio.AsyncRedisManager):
        async def _handle_emit(self,message):
            room=message.get('room')
            # Every receiving process authenticates its own live sockets.
            if not isinstance(room,str) or not room.startswith('user:'):return
            for sid,_ in list(self.get_participants(message.get('namespace') or '/',room)):
                try: session=await self.server.get_session(sid)
                except KeyError:continue
                if await _active(sid,session):
                    from .services.delivery_access import realtime_data
                    args=list(message.get('data') or [])
                    if args:
                        allowed=await run_in_threadpool(realtime_data,room.removeprefix('user:'),message.get('event'),args[0])
                        if allowed is None:continue
                        args[0]=allowed
                    local=dict(message,room=sid,data=args)
                    await super()._handle_emit(local)

        async def _publish(self,data):
            # The base manager logs and swallows failures. Raise so the saved
            # outbox job retries instead of incorrectly marking delivery done.
            result=await asyncio.wait_for(super()._publish(data),timeout=5)
            if result is None:raise RuntimeError('REALTIME_BROKER_UNAVAILABLE')
            return result

def broker_manager(url,channel='naivisense-events'):
    # An idle subscription is healthy. A short socket read timeout drops live
    # subscriptions/messages on quiet systems; only publication is time-bounded.
    return AuthorizedRedisManager(url,channel=channel,redis_options={
        'socket_connect_timeout':3,'socket_timeout':None,'health_check_interval':15})


manager=broker_manager(settings.redis_url) if socketio and settings.redis_url else None
sio = socketio.AsyncServer(async_mode="asgi", client_manager=manager, cors_allowed_origins=socket_origins, logger=False, engineio_logger=False,max_http_buffer_size=16384) if socketio else None

def _budget(key,limit):
    from .services.rate_limits import consume
    with SessionLocal() as db:consume(db,key,limit)

if sio:
    @sio.event
    async def connect(sid,environ,auth):
        try:await run_in_threadpool(_budget,'socket:connect:ip:'+str(environ.get('REMOTE_ADDR','unknown')),settings.socket_connect_ip_per_minute)
        except Exception:return False
        if auth is not None and not isinstance(auth,dict):return False
        token=(auth or {}).get("token")
        if not token:
            cookie=SimpleCookie()
            try: cookie.load(environ.get("HTTP_COOKIE",""))
            except Exception: return False
            token=cookie["ns_access"].value if "ns_access" in cookie else None
            origin=environ.get("HTTP_ORIGIN")
            allowed=set(settings.origins)
            if settings.public_app_url: allowed.add(settings.public_app_url.rstrip("/"))
            if not settings.secure_http:
                allowed.add(environ.get("wsgi.url_scheme","http")+"://"+environ.get("HTTP_HOST",""))
            if origin not in allowed: return False
        if not token:return False
        try:
            user_id,center_id=await run_in_threadpool(_authenticate,token)
            await run_in_threadpool(_budget,'socket:connect:user:'+user_id,20)
        except Exception:return False
        await sio.save_session(sid,{"user_id":user_id,"center_id":center_id,"token":token})
        await sio.enter_room(sid,f"user:{user_id}")
        return True

    @sio.on("joinRoom")
    async def join_room(sid, requested_user_id):
        session=await sio.get_session(sid)
        try:await run_in_threadpool(_budget,'socket:join:'+session['user_id'],60)
        except Exception:return {"ok":False}
        if not await _active(sid,session): return {"ok":False}
        # Client can only join its own room; caller-supplied room IDs are never trusted.
        if str(requested_user_id)!=str(session.get("user_id")):return {"ok":False}
        await sio.enter_room(sid,f"user:{session['user_id']}")
        return {"ok":True}

async def _active(sid,session):
    try:
        await run_in_threadpool(_authenticate,session["token"])
        return True
    except Exception:
        await sio.disconnect(sid)
        return False

async def emit_user(user_id:str,event:str,data:dict):
    if not sio: return
    from .services.delivery_access import realtime_data
    data=await run_in_threadpool(realtime_data,user_id,event,data)
    if data is None:return
    if manager:
        await sio.emit(event,data,room=f'user:{user_id}')
        return
    # Revalidate before sending sensitive events to an established connection.
    for sid,_ in list(sio.manager.get_participants("/",f"user:{user_id}")):
        session=await sio.get_session(sid)
        if await _active(sid,session): await sio.emit(event,data,to=sid)
