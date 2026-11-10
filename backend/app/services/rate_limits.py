"""Atomic counters shared by workers through the application database."""
import hashlib
import time
from functools import lru_cache
# Redis is an optional acceleration for isolated SQLite development. In any
# configured Redis environment, missing the driver must fail closed rather
# than silently resetting distributed rate-limit budgets.
try:
    from redis import Redis, RedisError
except ImportError:
    Redis = None
    class RedisError(Exception):
        pass
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from .. import models
from ..errors import AppError
from ..config import get_settings

@lru_cache(maxsize=4)
def _redis(url):
    if Redis is None:
        raise AppError(503, 'RATE_LIMIT_STORE_UNAVAILABLE',
                       'Redis rate limiting is configured but its driver is unavailable', retryable=True)
    return Redis.from_url(url,socket_connect_timeout=1,socket_timeout=1,max_connections=32)

def _redis_count(key,window,seconds,increment):
    url=get_settings().redis_url
    if not url:return None
    ident='ns:rate:'+hashlib.sha256(key.encode()).hexdigest()+':'+str(window)
    try:
        client=_redis(url)
        if not increment:return int(client.get(ident) or 0)
        return int(client.eval("local n=redis.call('INCR',KEYS[1]); if n==1 then redis.call('EXPIRE',KEYS[1],ARGV[1]); end; return n",1,ident,seconds+2))
    except RedisError:
        # Switching counter stores during an outage would reset the budget.
        raise AppError(503,'RATE_LIMIT_STORE_UNAVAILABLE','Request limiting is temporarily unavailable. Please retry.',retryable=True)

def consume(db, key:str, limit:int, seconds:int=60, *, durable:bool=False):
    def exceeded():
        wait=seconds-int(time.time())%seconds
        raise AppError(429,'RATE_LIMITED','Usage limit reached. Please wait before trying again.',
            details={'retry_after':wait},retryable=True)
    window=(int(time.time())//seconds)*(seconds//60) if seconds>=60 else int(time.time())//seconds
    count=None if durable else _redis_count(key,window,seconds,True)
    if count is not None:
        if count>limit:exceeded()
        return
    hashed=hashlib.sha256(key.encode()).hexdigest()
    insert=pg_insert if db.bind.dialect.name=="postgresql" else sqlite_insert
    stmt=insert(models.RateBucket).values(key=hashed,window=window,count=1)
    stmt=stmt.on_conflict_do_update(index_elements=["key","window"],set_={"count":models.RateBucket.count+1}).returning(models.RateBucket.count)
    count=db.execute(stmt).scalar_one()
    db.commit()
    if count>limit:exceeded()

def check(db,key,limit):
    count=_redis_count(key,int(time.time())//60,60,False)
    if count is not None:
        if count>=limit:raise AppError(429,'RATE_LIMITED','Too many attempts. Please wait before trying again.',retryable=True)
        return
    bucket=db.get(models.RateBucket,(hashlib.sha256(key.encode()).hexdigest(),int(time.time())//60))
    if bucket and bucket.count>=limit:raise AppError(429,'RATE_LIMITED','Too many attempts. Please wait a minute and try again.',retryable=True)
