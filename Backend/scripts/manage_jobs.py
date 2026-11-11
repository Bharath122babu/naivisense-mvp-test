"""Inspect/retry saved delivery failures without printing clinical payloads."""
import argparse
from collections import Counter
from datetime import datetime, timezone
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from app.db import SessionLocal
from app.models import Job

parser=argparse.ArgumentParser()
parser.add_argument('--retry',metavar='JOB_ID',help='Retry one failed job after repairing its delivery provider')
args=parser.parse_args()
with SessionLocal() as db:
    if args.retry:
        job=db.query(Job).filter_by(id=args.retry,status='failed').with_for_update().first()
        if not job:parser.error('Failed job not found')
        job.status='pending';job.attempts=0;job.available_at=datetime.now(timezone.utc);job.error_code=None
        db.commit()
        print('Job queued for retry:',job.id)
    else:
        rows=db.query(Job.id,Job.kind,Job.status,Job.error_code).filter(Job.status!='done').all()
        print('Outstanding jobs:',dict(Counter(row.status for row in rows)))
        for row in rows:
            if row.status=='failed':print(row.id,row.kind,row.error_code)
