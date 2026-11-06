from __future__ import annotations
from .log_keeper import log_event
import sqlite3
import re
from fastapi import Request
from fastapi.responses import JSONResponse
from fastapi.encoders import jsonable_encoder
from fastapi.exceptions import RequestValidationError
from sqlalchemy.exc import IntegrityError
from starlette.exceptions import HTTPException
import httpx

class AppError(Exception):
    def __init__(self, status_code:int, code:str, message:str, details=None, retryable:bool=False):
        self.status_code=status_code; self.code=code; self.message=message; self.details=details; self.retryable=retryable
        super().__init__(message)

def error_payload(code:str, message:str, details=None, retryable:bool=False):
    return {"error":{"code":code,"message":message,"details":details,"retryable":retryable}}

def error_response(request:Request, status:int, code:str, message:str, details=None, retryable=False, headers=None):
    response_headers=dict(headers or {})
    request_id=getattr(request.state,"request_id",None)
    if request_id: response_headers["X-Request-ID"]=request_id
    if retryable and status in {429,503}:
        response_headers.setdefault("Retry-After","60" if status==429 else "5")
    response_headers["Cache-Control"]="no-store"
    return JSONResponse(status_code=status,content=error_payload(code,message,jsonable_encoder(details),retryable),headers=response_headers)

async def app_error_handler(request:Request, exc:AppError):
    if exc.status_code >= 500:
        log_event(exc.code,error=exc,request=request,status=exc.status_code)
    wait=exc.details.get('retry_after') if isinstance(exc.details,dict) else None
    headers={'Retry-After':str(wait)} if exc.status_code==429 and isinstance(wait,int) and wait>0 else None
    return error_response(request,exc.status_code,exc.code,exc.message,exc.details,exc.retryable,headers=headers)

async def validation_error_handler(request:Request, exc:RequestValidationError):
    # Validator messages/context and arbitrary mapping keys can contain the
    # submitted password or clinical value. Only expose structural diagnostics.
    details=[]
    for error in exc.errors()[:50]:
        kind=error.get('type','validation_error')
        kind=kind if isinstance(kind,str) and re.fullmatch(r'[a-z0-9_.]{1,80}',kind) else 'validation_error'
        loc=[part if (type(part) is int and 0<=part<=1000000) or
             (index<2 and kind!='extra_forbidden' and isinstance(part,str) and
              re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]{0,79}',part))
             else 'field' for index,part in enumerate(error.get('loc',())[:10])]
        details.append({'type':kind,'loc':loc,'msg':'This field is required' if kind=='missing' else 'Please check this field'})
    return error_response(request,422,"VALIDATION_ERROR","Please check the request fields",details)

async def integrity_error_handler(request:Request, exc:IntegrityError):
    return error_response(request,409,"CONFLICT","This request conflicts with an existing record")

async def data_error_handler(request:Request, exc:Exception):
    # Never echo driver messages, SQL parameters or clinical data.
    return error_response(request,422,'VALIDATION_ERROR','Please check the request field lengths and values')

async def http_error_handler(request:Request, exc:HTTPException):
    if exc.status_code >= 500:
        log_event('HTTP_SERVER_FAILURE',error=exc,request=request,status=exc.status_code)
    code,message={
        400:("BAD_REQUEST","Invalid request"),
        401:("UNAUTHORIZED","Authentication required"),
        403:("FORBIDDEN","This action is not permitted"),
        404:("NOT_FOUND","Route or item not found"),
        405:("METHOD_NOT_ALLOWED","This method is not supported for this endpoint"),
        413:("REQUEST_TOO_LARGE","Request body is too large"),
        429:("RATE_LIMITED","Too many requests. Please wait before trying again"),
    }.get(exc.status_code,("HTTP_ERROR","The request could not be completed"))
    # Framework errors may carry arbitrary details. Never echo those to clients.
    return error_response(request,exc.status_code,code,message,retryable=exc.status_code in {429,503,504},headers=exc.headers)

async def database_error_handler(request:Request, exc:Exception):
    original=getattr(exc,"orig",None)
    sqlstate=getattr(original,"sqlstate",None)
    # Bad queries/schema are programming faults, not a temporary outage.
    if sqlstate and not sqlstate.startswith(("08","53","57")) and sqlstate not in {'55P03','40001','40P01'}:
        return await internal_error_handler(request,exc)
    if isinstance(original,sqlite3.OperationalError) and not any(
        marker in str(original).lower() for marker in ("locked","busy","unable to open database","disk i/o")
    ):
        return await internal_error_handler(request,exc)
    log_event('DATABASE_UNAVAILABLE',error=exc,request=request,status=503,component='database')
    return error_response(request,503,"DATABASE_UNAVAILABLE","The database is temporarily unavailable. Please try again shortly",retryable=True)

async def upstream_error_handler(request:Request, exc:httpx.HTTPError):
    timeout=isinstance(exc,httpx.TimeoutException)
    log_event('UPSTREAM_TIMEOUT' if timeout else 'UPSTREAM_UNAVAILABLE',error=exc,request=request,status=504 if timeout else 502,component='integration')
    return error_response(request,504 if timeout else 502,"UPSTREAM_TIMEOUT" if timeout else "UPSTREAM_UNAVAILABLE","A connected service is temporarily unavailable. Please try again shortly",retryable=True)

async def internal_error_handler(request:Request, exc:Exception):
    request_id=getattr(request.state,"request_id",None)
    # Exception messages can contain SQL parameters, passwords or clinical data.
    log_event('INTERNAL_ERROR',error=exc,request=request,status=500)
    details={"request_id":request_id} if request_id else None
    return error_response(request,500,"INTERNAL_ERROR","An unexpected server error occurred. Please contact support if this continues",details)
