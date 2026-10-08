"""Atomic counters shared by workers through the application database."""
import hashlib
import time
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from .. import models
from ..errors import AppError

def consume(db, key:str, limit:int, seconds:int=60):
    window=int(time.time())//seconds
    hashed=hashlib.sha256(key.encode()).hexdigest()
    insert=pg_insert if db.bind.dialect.name=="postgresql" else sqlite_insert
    stmt=insert(models.RateBucket).values(key=hashed,window=window,count=1)
    stmt=stmt.on_conflict_do_update(index_elements=["key","window"],set_={"count":models.RateBucket.count+1}).returning(models.RateBucket.count)
    count=db.execute(stmt).scalar_one()
    db.commit()
    if count>limit: raise AppError(429,"RATE_LIMITED","Too many attempts. Please wait a minute and try again.",retryable=True)

def check(db,key,limit):
    bucket=db.get(models.RateBucket,(hashlib.sha256(key.encode()).hexdigest(),int(time.time())//60))
    if bucket and bucket.count>=limit:raise AppError(429,'RATE_LIMITED','Too many attempts. Please wait a minute and try again.',retryable=True)
