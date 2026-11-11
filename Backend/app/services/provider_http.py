"""Bound total provider work and response bytes; never log upstream bodies."""
import json
import time
import httpx
from ..errors import AppError

MAX_RESPONSE_BYTES=512*1024


def request_json(url,headers,payload,timeout=45.0):
    if not 0<float(timeout)<=60:
        raise AppError(422,'INVALID_PROVIDER_DEADLINE','Provider deadline must be between zero and 60 seconds')
    deadline=time.monotonic()+float(timeout)
    # Allow model inference time while keeping a late read within the provider lease.
    limits=httpx.Timeout(min(45,float(timeout)),connect=min(5,float(timeout)),write=min(5,float(timeout)),pool=min(2,float(timeout)))
    try:
        with httpx.Client(timeout=limits,follow_redirects=False) as client:
            with client.stream('POST',url,headers=headers,json=payload) as response:
                if time.monotonic()>deadline:
                    raise AppError(504,'AI_TIMEOUT','AI did not respond in time. Please retry.',retryable=True)
                if response.status_code>=400:return response.status_code,None
                body=bytearray()
                for chunk in response.iter_bytes():
                    if time.monotonic()>deadline:
                        raise AppError(504,'AI_TIMEOUT','AI did not respond in time. Please retry.',retryable=True)
                    body.extend(chunk)
                    if len(body)>MAX_RESPONSE_BYTES:
                        raise AppError(502,'AI_RESPONSE_TOO_LARGE','AI returned too much content; no result was accepted')
                if time.monotonic()>deadline:
                    raise AppError(504,'AI_TIMEOUT','AI did not respond in time. Please retry.',retryable=True)
                return response.status_code,json.loads(body)
    except httpx.TimeoutException:
        raise AppError(504,'AI_TIMEOUT','AI did not respond in time. Please retry.',retryable=True) from None
    except (httpx.HTTPError,ValueError,UnicodeError):
        raise AppError(502,'AI_UPSTREAM_ERROR','AI provider returned an invalid response',retryable=True) from None
