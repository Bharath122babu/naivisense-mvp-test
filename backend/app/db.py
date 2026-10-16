from __future__ import annotations
from sqlalchemy import create_engine, event
from sqlalchemy.orm import DeclarativeBase, sessionmaker
from .config import get_settings

class Base(DeclarativeBase):
    pass

settings=get_settings()
connect_args={"check_same_thread": False} if settings.database_url.startswith("sqlite") else {"connect_timeout": 10}
engine=create_engine(settings.database_url, pool_pre_ping=True, pool_recycle=300,
                     hide_parameters=True, future=True, connect_args=connect_args)
if settings.database_url.startswith("sqlite"):
    @event.listens_for(engine, "connect")
    def _sqlite_fk(dbapi_connection, _):
        cur=dbapi_connection.cursor(); cur.execute("PRAGMA foreign_keys=ON"); cur.close()
SessionLocal=sessionmaker(bind=engine, autoflush=False, expire_on_commit=False, future=True)

def get_db():
    db=SessionLocal()
    try:
        yield db
    finally:
        db.close()
