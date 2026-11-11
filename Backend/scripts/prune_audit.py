"""Prune audit retention only when explicitly run by the database owner."""
import argparse
from datetime import datetime,timedelta,timezone
from app.db import SessionLocal
from app import models

def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--retention-days',type=int,default=365);parser.add_argument('--apply',action='store_true');args=parser.parse_args()
    if args.retention_days<365:parser.error('Retain at least 365 days until a reviewed policy allows less')
    with SessionLocal() as db:
        if db.bind.dialect.name=='postgresql':
            from sqlalchemy import text
            if not db.execute(text('SELECT rolsuper FROM pg_roles WHERE rolname=current_user')).scalar_one():raise SystemExit('Run with the database owner maintenance credentials')
        rows=db.query(models.AuditEvent).filter(models.AuditEvent.created_at<datetime.now(timezone.utc)-timedelta(days=args.retention_days))
        count=rows.count()
        if args.apply:rows.delete(synchronize_session=False);db.commit()
        print(f'{count} expired audit rows '+('deleted' if args.apply else 'eligible; dry run only'))

if __name__=='__main__':main()
