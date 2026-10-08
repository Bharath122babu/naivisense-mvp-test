"""Build a fresh synthetic database beside the active team-test database.

Never deletes/replaces the active database. Activation happens only after audit.
"""
import argparse,json,os
from datetime import datetime,timezone
from pathlib import Path

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--seed',type=Path,required=True)
    parser.add_argument('--data-dir',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args()
    data_dir=args.data_dir.resolve();output=args.output.resolve()
    if output.parent!=data_dir or output.name=='team-test.db' or output.exists():
        raise SystemExit('Output must be a new staged file in the named demo data directory')
    saved=json.loads((data_dir/'secrets.json').read_text())
    os.environ.update(saved)
    origin=(data_dir/'PUBLIC_URL.txt').read_text().strip()
    os.environ.update(ENVIRONMENT='testing',PUBLIC_TEST_MODE='true',DATABASE_URL='sqlite:///'+output.as_posix(),
        PUBLIC_APP_URL=origin,ALLOWED_ORIGINS=origin,AUTO_CREATE_SCHEMA='true',UPLOAD_DIR=str(data_dir/'uploads'),LOG_DIR=str(data_dir/'logs'))
    from app.db import Base,engine,SessionLocal
    from app import models
    from app.services.sdg_seed import import_sdg
    Base.metadata.create_all(engine)
    data=json.loads(args.seed.read_text(encoding='utf-8-sig'))
    with SessionLocal() as db:
        try:
            report=import_sdg(db,data)
            db.commit()
        except Exception:
            db.rollback();raise
    engine.dispose()
    stamp='2026-10-08'
    (data_dir/f'SDG_IMPORT_PRIVATE_{stamp}.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
    public={k:v for k,v in report.items() if k not in {'credentials','children'}}
    (data_dir/f'SDG_IMPORT_REPORT_{stamp}.json').write_text(json.dumps(public,indent=2),encoding='utf-8')
    print(json.dumps(public))

if __name__=='__main__':main()
