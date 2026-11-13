"""Validate bounded bodies before handlers run, without keeping uploads in RAM."""
import asyncio
import tempfile
import io
from http.cookies import SimpleCookie
from pathlib import Path
from starlette.concurrency import run_in_threadpool
from fastapi.responses import JSONResponse
from .errors import error_payload
from .log_keeper import log_event


class BodyLimitMiddleware:
    def __init__(self, app, max_bytes: int, spool_dir=None, max_spools=16):
        self.app=app
        self.max_bytes=max_bytes
        self.spool_dir=Path(spool_dir) if spool_dir else None
        self.max_spools=max_spools
        self.active=0

    async def __call__(self, scope, receive, send):
        if scope['type']!='http' or scope['method'] in {'GET','HEAD','OPTIONS'}:
            return await self.app(scope,receive,send)

        async def reject(code, message, status):
            await JSONResponse(error_payload(code,message,retryable=status==503),status_code=status)(scope,receive,send)

        headers=dict(scope.get('headers',[]))
        multipart=headers.get(b'content-type',b'').lower().startswith(b'multipart/form-data')
        if multipart:
            # Reject revoked accounts/sessions before reserving scarce spool
            # capacity. The handler still checks current resource permissions.
            from .security import decode_token
            from .errors import AppError
            token=None
            auth=headers.get(b'authorization',b'').decode('latin1')
            if auth.lower().startswith('bearer '):token=auth.split(' ',1)[1]
            else:
                cookie=SimpleCookie()
                try:cookie.load(headers.get(b'cookie',b'').decode('latin1'))
                except Exception:pass
                if 'ns_access' in cookie:token=cookie['ns_access'].value
            try:
                payload=decode_token(token) if token else {}
                if payload.get('type')!='access' or not payload.get('sub'):raise AppError(401,'UNAUTHORIZED','Authentication required')
                from .config import get_settings
                if get_settings().production_like and not get_settings().clamav_host:
                    return await reject('SCANNER_NOT_CONFIGURED','Private uploads are disabled until security scanning is configured',503)
                if self.active>=self.max_spools:
                    return await reject('UPLOAD_BUSY','Uploads are busy. Please try again shortly.',503)
                def authenticate():
                    from .db import SessionLocal
                    from .security import get_current_user
                    from starlette.requests import Request
                    with SessionLocal() as db:
                        get_current_user(Request(scope),'Bearer '+token,db)
                await run_in_threadpool(authenticate)
            except AppError as error:
                return await reject(error.code,error.message,error.status_code)
            except Exception as error:
                from sqlalchemy.exc import SQLAlchemyError
                if not isinstance(error,SQLAlchemyError):raise
                return await reject('AUTHENTICATION_UNAVAILABLE','Authentication is temporarily unavailable',503)
            # Admission is atomic on this event loop (no await before increment).
            if self.active>=self.max_spools:
                return await reject('UPLOAD_BUSY','Uploads are busy. Please try again shortly.',503)
            self.active+=1
        downstream_started=False
        try:
            body_limit=self.max_bytes if multipart else min(self.max_bytes,1024*1024)
            if scope.get('path','').startswith('/api/v1/auth/'):
                body_limit=min(body_limit,16*1024)
            deadline=asyncio.get_running_loop().time()+(600 if multipart else 30)
            if multipart and self.spool_dir:
                await run_in_threadpool(self.spool_dir.mkdir,parents=True,exist_ok=True)
            with (tempfile.TemporaryFile(dir=self.spool_dir) if multipart else io.BytesIO()) as body:
                total=0
                while True:
                    remaining_time=deadline-asyncio.get_running_loop().time()
                    if remaining_time<=0:
                        return await reject('REQUEST_TIMEOUT','Request body timed out',408)
                    try: message=await asyncio.wait_for(receive(),timeout=min(20,remaining_time))
                    except asyncio.TimeoutError:
                        return await reject('REQUEST_TIMEOUT','Request body timed out',408)
                    if message['type']=='http.disconnect':return
                    chunk=message.get('body',b'')
                    total+=len(chunk)
                    if total>body_limit:
                        return await reject('REQUEST_TOO_LARGE','Request body is too large',413)
                    if multipart:await run_in_threadpool(body.write,chunk)
                    else:body.write(chunk)
                    if not message.get('more_body',False):break
                await run_in_threadpool(body.seek,0)
                remaining=total

                async def bounded_receive():
                    nonlocal remaining
                    if remaining < 0:
                        return await receive()
                    chunk = await run_in_threadpool(body.read, min(65536, remaining))
                    if not chunk:
                        remaining = -1
                        return {'type': 'http.request', 'body': b'', 'more_body': False}
                    remaining -= len(chunk)
                    more = remaining > 0
                    if not more:
                        remaining = -1
                    return {'type': 'http.request', 'body': chunk, 'more_body': more}

                downstream_started=True
                await self.app(scope,bounded_receive,send)
        except OSError as error:
            if downstream_started:raise
            log_event('REQUEST_SPOOL_FAILED',error=error,component='uploads')
            return await reject('STORAGE_UNAVAILABLE','Upload storage is unavailable. Please try again later.',503)
        finally:
            if multipart:self.active-=1
