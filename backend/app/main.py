from __future__ import annotations
from .log_keeper import configure_logging, log_event
configure_logging()
import uuid
import re
import asyncio
from starlette.concurrency import run_in_threadpool
from pathlib import Path
from contextlib import asynccontextmanager
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, JSONResponse
from sqlalchemy import text, inspect
from sqlalchemy.exc import DataError, IntegrityError, OperationalError, TimeoutError as DatabaseTimeoutError
from starlette.exceptions import HTTPException
import httpx
from .config import get_settings
from .db import Base, engine, SessionLocal
from .errors import AppError, app_error_handler, validation_error_handler, integrity_error_handler, internal_error_handler, error_payload, error_response, http_error_handler, database_error_handler, upstream_error_handler, data_error_handler
from fastapi.exceptions import RequestValidationError
from . import models
from .services import change_events  # Register transactional cache invalidations.
from .routers.auth import router as auth_router
from .routers.users import router as users_router
from .routers.children import router as children_router
from .routers.assessments import router as assessments_router
from .routers.sessions import router as sessions_router, notes_router, timing_router
from .routers.plans import home_router, diet_router
from .routers.clinical import alerts_router, concerns_router, goals_router, reviews_router, notifications_router, diet_requests_router, payments_router, verification_router, attendance_router, reports_router, parent_router, settings_router, videos_router, media_router
from .routers.ai_rag import ai_router, rag_router, chat_router
from .routers.google import router as google_router
from .realtime import sio, manager
from .body_limit import BodyLimitMiddleware
from .schema_version import CURRENT_REVISION
from .services.database_policy import require_runtime_role
from .routers.centre import router as centre_router
from .routers.admin import router as admin_router
from .routers.knowledge_jobs import router as knowledge_jobs_router
from .routers.session_workflows import router as workflow_router

settings=get_settings()

@asynccontextmanager
async def _runtime_lifespan(application: FastAPI):
    Path(settings.upload_dir).mkdir(parents=True, exist_ok=True)
    if settings.production_like:
        with engine.connect() as db:
            if db.execute(text('SELECT version_num FROM alembic_version')).scalar_one()!=CURRENT_REVISION:
                raise RuntimeError('Apply current Alembic migrations before starting production')
            require_runtime_role(db)
    if settings.auto_create_schema:
        if engine.dialect.name == "postgresql":
            raise RuntimeError("PostgreSQL schema must be initialized with Alembic; AUTO_CREATE_SCHEMA is only supported for local SQLite/tests")
        # Upgrade existing local databases before creating newly introduced
        # tables, otherwise metadata would pre-create migration-owned tables.
        if inspect(engine).has_table('center_profiles'):
            from .schema_compat import upgrade_local
            upgrade_local(engine)
        Base.metadata.create_all(bind=engine)
        # Development SQLite checkouts predate migration 0004. Add only the
        # two new columns; production always executes reviewed Alembic SQL.
        columns={column['name'] for column in inspect(engine).get_columns('sessions')}
        with engine.begin() as db:
            if 'calendar_sync_status' not in columns:db.execute(text("ALTER TABLE sessions ADD COLUMN calendar_sync_status VARCHAR(16) NOT NULL DEFAULT 'disabled'"))
            if 'calendar_version' not in columns:db.execute(text('ALTER TABLE sessions ADD COLUMN calendar_version INTEGER NOT NULL DEFAULT 0'))
        for index in models.Payment.__table__.indexes:
            if index.name in {"uq_payments_provider_order","uq_payments_provider_payment"}: index.create(bind=engine,checkfirst=True)
    stop=asyncio.Event()
    if manager:
        manager._redis_connect()
        await asyncio.wait_for(manager.redis.ping(),timeout=5)
    from .services import clinical_history
    from .services import consent_history
    from .services.jobs import worker
    task=asyncio.create_task(worker(stop)) if settings.jobs_enabled else None
    fast_task=asyncio.create_task(worker(stop,"realtime")) if settings.jobs_enabled else None
    knowledge_task=asyncio.create_task(worker(stop,'knowledge')) if settings.jobs_enabled else None
    application.state.job_worker=task
    application.state.realtime_worker=fast_task
    application.state.knowledge_worker=knowledge_task
    try:yield
    finally:
        stop.set()
        for running in (task,fast_task,knowledge_task):
            if running:running.cancel()
        await asyncio.gather(*(running for running in (task,fast_task,knowledge_task) if running),return_exceptions=True)
        if manager:
            listener=getattr(manager,'thread',None)
            if listener:
                listener.cancel()
                await asyncio.gather(listener,return_exceptions=True)
            if manager.pubsub:await manager.pubsub.aclose()
            if manager.redis:await manager.redis.aclose()

@asynccontextmanager
async def lifespan(application: FastAPI):
    started=False
    try:
        async with _runtime_lifespan(application):
            started=True
            log_event('SERVER_STARTED',dedupe=False)
            yield
        log_event('SERVER_STOPPED',dedupe=False)
    except Exception as error:
        log_event('SERVER_SHUTDOWN_FAILED' if started else 'SERVER_STARTUP_FAILED',error=error,dedupe=False)
        raise

app=FastAPI(title=settings.app_name,version="2.0.0",docs_url="/docs" if not settings.secure_http else None,openapi_url="/openapi.json" if not settings.secure_http else None,redoc_url=None,lifespan=lifespan)
app.add_exception_handler(AppError,app_error_handler);app.add_exception_handler(RequestValidationError,validation_error_handler);app.add_exception_handler(IntegrityError,integrity_error_handler);app.add_exception_handler(Exception,internal_error_handler)
app.add_exception_handler(HTTPException,http_error_handler)
app.add_exception_handler(DataError,data_error_handler)
app.add_exception_handler(OperationalError,database_error_handler)
app.add_exception_handler(DatabaseTimeoutError,database_error_handler)
app.add_exception_handler(httpx.HTTPError,upstream_error_handler)
app.add_middleware(BodyLimitMiddleware,max_bytes=settings.max_request_bytes,spool_dir=Path(settings.upload_dir)/'.request-spool',max_spools=settings.upload_concurrency)

def _consume_request(key,limit):
    from .services.rate_limits import consume
    with SessionLocal() as db:consume(db,key,limit)

def _audit_request(actor,center,path,request_id,method,status):
    with SessionLocal() as db:
        db.add(models.AuditEvent(actor_id=actor,center_id=center,action='api.'+method.lower(),target_id=None,details={'path':path,'request_id':request_id,'status':status}))
        db.commit()

def _secure_response(response, request: Request):
    request_id=getattr(request.state,"request_id",None)
    if request_id: response.headers["X-Request-ID"]=request_id
    response.headers["X-Content-Type-Options"]="nosniff"
    response.headers["X-Frame-Options"]="DENY"
    response.headers["Referrer-Policy"]="strict-origin-when-cross-origin"
    response.headers["Permissions-Policy"]="camera=(), microphone=(self), geolocation=(self)"
    if settings.secure_http:
        response.headers["Strict-Transport-Security"]="max-age=31536000; includeSubDomains"
    # API responses can use a deny-all CSP. Do not attach that policy to the
    # optional Flutter web shell: Flutter needs to execute its boot script and
    # may use workers/WASM, so an API-only CSP would make the served UI blank.
    if request.url.path.startswith("/api/") or request.url.path in {"/health", "/ready"}:
        response.headers["Content-Security-Policy"]="default-src 'none'; frame-ancestors 'none'; base-uri 'none'"
    else:
        from urllib.parse import urlsplit
        origin=urlsplit(settings.public_app_url or str(request.base_url))
        websocket_origin=("wss://" if origin.scheme=="https" else "ws://")+origin.netloc
        response.headers["Content-Security-Policy"]="default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; worker-src 'self' blob:; connect-src 'self' "+websocket_origin+" https://fonts.gstatic.com https://fonts.googleapis.com; img-src 'self' data: blob: https:; font-src 'self' data: https://fonts.gstatic.com; object-src 'none'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'"
    response.headers["Cache-Control"]="no-store" if request.url.path.startswith("/api/") or response.status_code>=400 else "no-cache"
    if request.url.path.startswith(('/assets/','/canvaskit/')) and response.status_code==200:response.headers['Cache-Control']='public, max-age=300'
    return response

async def _harden_request(request:Request,call_next):
    supplied=request.headers.get("x-request-id","")
    request.state.request_id = supplied if re.fullmatch(r'[A-Za-z0-9_-]{8,64}',supplied) else uuid.uuid4().hex
    cookie_auth=bool(request.cookies.get("ns_access") or request.cookies.get("ns_refresh"))
    web=request.headers.get("x-naivisense-client")=="web"
    if request.method not in {"GET","HEAD","OPTIONS"} and (cookie_auth or web):
        allowed=set(settings.origins)
        if settings.public_app_url: allowed.add(settings.public_app_url.rstrip("/"))
        if not settings.secure_http: allowed.add(str(request.base_url).rstrip("/"))
        if not web or request.headers.get("origin") not in allowed or request.headers.get("sec-fetch-site")=="cross-site":
            return _secure_response(JSONResponse(status_code=403,content=error_payload("CSRF_REJECTED","Browser request origin could not be verified")),request)
    # Bound JSON/multipart abuse before application parsers allocate large bodies.
    cl=request.headers.get("content-length")
    if cl:
        try:
            if int(cl)>settings.max_request_bytes:return _secure_response(JSONResponse(status_code=413,content=error_payload("REQUEST_TOO_LARGE","Request body is too large")), request)
        except ValueError:return _secure_response(JSONResponse(status_code=400,content=error_payload("BAD_CONTENT_LENGTH","Invalid Content-Length")), request)
    client_host=request.client.host if request.client else "unknown"
    if settings.trust_proxy:
        forwarded=request.headers.get("x-forwarded-for","").split(",",1)[0].strip()
        if forwarded: client_host=forwarded
    request.state.client_ip=client_host
    if request.url.path.startswith('/api/') and request.method!='OPTIONS':
        from .security import decode_token
        token=request.headers.get('authorization','')
        token=token.split(' ',1)[1] if token.lower().startswith('bearer ') else request.cookies.get('ns_access')
        subject=None
        if token:
            try:
                claims=decode_token(token)
                if claims.get('type')=='access' and re.fullmatch(r'[a-f0-9]{24}',str(claims.get('sub',''))):subject=claims['sub']
            except AppError:pass
        key='general:user:'+subject if subject else 'general:ip:'+client_host
        limit=settings.user_rate_limit_per_minute if subject else settings.rate_limit_per_minute
        try:await run_in_threadpool(_consume_request,key,limit)
        except AppError as error:
            return _secure_response(await app_error_handler(request,error),request)
        except Exception as exc:
            return _secure_response(await database_error_handler(request,exc),request)
    try:
        response=await call_next(request)
    except Exception as exc:
        # The outer ServerErrorMiddleware otherwise bypasses our security and
        # correlation headers. Keep unexpected failures inside this boundary.
        response=await internal_error_handler(request,exc)
    actor=getattr(request.state,'actor_id',None)
    audit=request.method not in {'HEAD','OPTIONS'}
    if actor and audit and request.url.path.startswith('/api/v1/') and response.status_code<400:
        # No payloads, credentials, names or clinical content in access audit.
        try:
            await run_in_threadpool(_audit_request,actor,getattr(request.state,'center_id',None),request.url.path,request.state.request_id,request.method,response.status_code)
        except Exception as error:
            log_event('AUDIT_WRITE_FAILED',error=error,request=request,component='audit')
            response=await app_error_handler(request,AppError(503,'AUDIT_UNAVAILABLE','The request could not be fully recorded. Refresh to check its status before retrying.',retryable=True))
    return _secure_response(response, request)

from sqlalchemy.orm.exc import StaleDataError
@app.exception_handler(StaleDataError)
async def stale_edit_handler(request, error):
    return error_response(request,409,'EDIT_CONFLICT','This record changed. Refresh and compare before saving.')

from .services.admission import RequestAdmission
request_admission=RequestAdmission(settings.api_active_requests,settings.api_write_reserve)

@app.middleware('http')
async def hardening(request:Request,call_next):
    if not request.url.path.startswith('/api/') or request.method=='OPTIONS':
        return await _harden_request(request,call_next)
    try:
        # Admission precedes the rate-store operation, parser and thread queue.
        with request_admission.enter(request.method):
            return await _harden_request(request,call_next)
    except AppError as error:
        request.state.request_id=uuid.uuid4().hex
        return _secure_response(await app_error_handler(request,error),request)

# CORS wraps admission, CSRF and body-limit rejections as well as routes.
app.add_middleware(CORSMiddleware,allow_origins=settings.origins,allow_credentials=True,allow_methods=["GET","POST","PUT","PATCH","DELETE","OPTIONS"],allow_headers=["Authorization","Content-Type","Accept","X-Request-ID","X-Naivisense-Client","Idempotency-Key","If-Match"],expose_headers=["X-Request-ID","Retry-After","Idempotency-Replayed","X-Next-Offset","X-Page-Size"])

prefix=settings.api_prefix
app.include_router(centre_router,prefix=prefix)
from .routers.membership import router as membership_router
app.include_router(membership_router,prefix=prefix)
app.include_router(admin_router,prefix=prefix)
for r in [auth_router,users_router,children_router,assessments_router,sessions_router,notes_router,timing_router,home_router,diet_router,verification_router,alerts_router,concerns_router,goals_router,reviews_router,videos_router,diet_requests_router,attendance_router,notifications_router,google_router,rag_router,reports_router,ai_router,chat_router,payments_router,settings_router,parent_router,media_router]: app.include_router(r,prefix=prefix)
app.include_router(workflow_router,prefix=prefix)
app.include_router(knowledge_jobs_router,prefix=prefix)
from .routers.form_drafts import router as form_drafts_router
app.include_router(form_drafts_router,prefix=prefix)

@app.get("/health")
def health():return {"status":"ok","version":"2.0.0","release_commit":settings.release_commit or None}
@app.get("/ready")
def ready():
    try:
        with engine.connect() as c:
            c.execute(text("SELECT 1"))
            if engine.dialect.name == "postgresql":
                revision=c.execute(text("SELECT version_num FROM alembic_version LIMIT 1")).scalar_one_or_none()
                if revision != CURRENT_REVISION:
                    raise RuntimeError("database migration is not at expected revision")
                if settings.production_like:
                    require_runtime_role(c)
        if settings.redis_url:
            try:
                import redis
                with redis.Redis.from_url(settings.redis_url,socket_connect_timeout=2,socket_timeout=2) as broker:broker.ping()
            except Exception:raise AppError(503,'REALTIME_BROKER_UNAVAILABLE','Realtime delivery is not ready',retryable=True)
        from .services.readiness import check_delivery,check_storage,failed_jobs
        delivery=check_delivery(app,settings)
        storage=check_storage(settings)
        from .services.compatibility import identity
        return {"status":"ready","database":"ok","revision":CURRENT_REVISION if engine.dialect.name=="postgresql" else "test-schema","release_commit":settings.release_commit or None,"realtime":"shared" if settings.redis_url else "single-worker","delivery":delivery,"storage":storage,"failed_jobs":failed_jobs(),'compatibility':identity(settings),
            'capabilities':{'private_uploads':'enabled' if settings.clamav_host else 'disabled_unconfigured' if settings.production_like else 'development_unscanned',
                            'clinical_ai':settings.ai_clinical_tasks_enabled or not settings.production_like,
                            'reference_processing':settings.ai_reference_processing_enabled or not settings.production_like}}
    except AppError:
        raise
    except Exception:
        raise AppError(503,"DATABASE_UNAVAILABLE","Database is not ready or migrations are incomplete",retryable=True)

# Optional one-origin Flutter web hosting. The local launcher builds Flutter
# into FRONTEND_DIST and enables this so a single localhost/cloudflared URL
# serves both the UI and API (including Socket.IO through the ASGI wrapper).
if settings.serve_frontend and settings.frontend_dist:
    _frontend_root=Path(settings.frontend_dist).expanduser().resolve()
    _frontend_index=_frontend_root / "index.html"
    if not _frontend_index.is_file():
        raise RuntimeError(f"SERVE_FRONTEND is enabled but index.html is missing in {_frontend_root}")

    @app.get("/{full_path:path}", include_in_schema=False)
    async def frontend_spa(full_path:str):
        if full_path.startswith("api/") or full_path in {"docs","openapi.json","ready","health"}:
            return JSONResponse(status_code=404,content=error_payload("NOT_FOUND","Route not found"))
        candidate=(_frontend_root / full_path).resolve()
        try:
            candidate.relative_to(_frontend_root)
        except ValueError:
            return JSONResponse(status_code=404,content=error_payload("NOT_FOUND","Route not found"))
        if candidate.is_file():
            return FileResponse(candidate)
        # Asset requests should fail as assets, not receive HTML with the wrong MIME type.
        if Path(full_path).suffix:
            return JSONResponse(status_code=404,content=error_payload("NOT_FOUND","Asset not found"))
        return FileResponse(_frontend_index)

# Uvicorn imports `asgi_app`; Socket.IO wraps FastAPI only when dependency is installed.
if sio:
    import socketio
    asgi_app=socketio.ASGIApp(sio,other_asgi_app=app,socketio_path="socket.io")
else:
    asgi_app=app
