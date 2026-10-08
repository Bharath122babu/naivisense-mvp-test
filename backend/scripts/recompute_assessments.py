"""Preview corrected assessment arithmetic. Historical data is never written."""
import argparse
from app.db import SessionLocal
from app import models
from app.routers.assessments import compute

def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--dry-run',action='store_true');parser.parse_args()
    changed=0
    with SessionLocal() as db:
        for row in db.query(models.Assessment).yield_per(200):
            _,score,risk=compute(row.domain_data or {})
            if (score,risk)!=(row.overall_score_pct,row.risk_level):
                print(f'{row.id}: {row.overall_score_pct}/{row.risk_level} -> {score}/{risk}');changed+=1
    print(f'{changed} assessment(s) differ. No records changed; obtain clinical review before any historical correction.')

if __name__=='__main__':main()
