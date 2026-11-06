"""Preview or fill missing workflows in a marked local SDG database.

Stop the local app before --apply. A consistent SQLite backup is made before
writes. Only an existing .db below this checkout's .local directory is accepted.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import sys

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--database', type=Path, default=ROOT / '.local/naivisense.db')
    parser.add_argument('--apply', action='store_true')
    parser.add_argument('--refine', action='store_true', help='Refine the marked cohort to the current schema and care contracts')
    parser.add_argument('--verify', action='store_true', help='Check the current cohort without changing it')
    args = parser.parse_args()
    if args.verify and args.apply:
        parser.error('--verify is read-only; do not combine it with --apply')
    local = (ROOT / '.local').resolve()
    target = args.database.resolve()
    if not target.is_relative_to(local) or target.suffix != '.db' or not target.is_file():
        parser.error('Choose an existing .db inside this checkout’s .local directory')
    saved = json.loads((local / 'dev_secrets.json').read_text(encoding='utf-8'))
    os.environ.update(ENVIRONMENT='development', DATABASE_URL='sqlite:///' + target.as_posix(),
        AUTO_CREATE_SCHEMA='false', FIELD_ENCRYPTION_KEY=saved['field'],
        JWT_ACCESS_SECRET=saved['access'], JWT_REFRESH_SECRET=saved['refresh'],
        GOOGLE_OAUTH_STATE_SECRET=saved['oauth'], SERVE_FRONTEND='false',
        UPLOAD_DIR=str(local / 'uploads'), LOG_DIR=str(local / 'logs'), JOBS_ENABLED='false',
        GEMINI_API_KEY='', DEEPSEEK_API_KEY='', MIMO_API_KEY='',
        GOOGLE_CLIENT_ID='', GOOGLE_CLIENT_SECRET='', RECOVERY_SMTP_HOST='')
    sys.path.insert(0, str(ROOT / 'backend'))
    from app import models
    from app.db import SessionLocal, engine
    from app.services.synthetic_workflows import _guard, fill_synthetic_workflows, workflow_counts
    try:
        with SessionLocal() as db:
            manifests = db.query(models.SystemSetting).filter_by(key='sdg_manifest').all()
            eligible = [m.center_id for m in manifests if (m.value or {}).get('synthetic') is True]
            if len(eligible) != 1:
                raise ValueError('Exactly one marked synthetic centre is required')
            center = eligible[0]
            _guard(db, center)
            before = workflow_counts(db, center)
            if args.verify:
                from app.services.sdg_quality import verify_sdg_quality
                print(json.dumps(verify_sdg_quality(db,center),indent=2))
                return
        if not args.apply:
            print(json.dumps({'preview': True, 'database': str(target), 'counts': before}, indent=2))
            return
        stamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
        backup = local / 'backups' / ('pre-workflow-fill-' + stamp + '.db')
        backup.parent.mkdir(exist_ok=True)
        with sqlite3.connect(target) as source, sqlite3.connect(backup) as destination:
            source.backup(destination)
        def protected(connection):
            # Passwords, identities, assessments and booked times must survive exactly.
            queries = ['select * from users order by id', 'select * from children order by id',
                       'select * from assessments order by id',
                       'select id,child_id,therapist_id,scheduled_at,end_at,status,notes from sessions order by id']
            if args.refine:
                queries = ['select id,phone,password_hash,role,center_id from users order by id',
                           'select id,parent_id,center_id from children order by id',
                           'select * from assessments order by id',
                           'select id,child_id,therapist_id,scheduled_at,end_at from sessions order by id']
            return {query: hashlib.sha256(repr(connection.execute(query).fetchall()).encode()).hexdigest() for query in queries}
        with sqlite3.connect(backup) as connection:
            original = protected(connection)
        with SessionLocal() as db:
            report = fill_synthetic_workflows(db, center)
            if args.refine:
                from app.services.sdg_refinement import refine_sdg
                from app.services.sdg_quality import verify_sdg_quality
                report['refinement'] = refine_sdg(db, center)
                db.flush()
                report['quality'] = verify_sdg_quality(db, center)
                report['after'] = workflow_counts(db, center)
            db.flush()
            # Check invariants against the same transaction before committing.
            from sqlalchemy import text
            for query, expected in original.items():
                actual = hashlib.sha256(repr([tuple(row) for row in db.execute(text(query)).all()]).encode()).hexdigest()
                if actual != expected:
                    raise ValueError('Protected demo records changed; workflow fill rolled back')
            if db.execute(text('pragma foreign_key_check')).all():
                raise ValueError('Foreign-key verification failed; workflow fill rolled back')
            db.commit()
        with sqlite3.connect(target) as connection:
            if protected(connection) != original or connection.execute('pragma integrity_check').fetchone()[0] != 'ok':
                raise RuntimeError('Post-fill validation failed; retain the backup for recovery')
        receipt = {**report, 'synthetic': True, 'backup': str(backup), 'database': str(target),
                   'protected_fields_unchanged': True, 'recorded_at': datetime.now(timezone.utc).isoformat()}
        output = local / ('synthetic-workflow-fill-' + stamp + '.json')
        output.write_text(json.dumps(receipt, indent=2) + '\n', encoding='utf-8')
        print(json.dumps({'created': report['created'], 'after': report['after'], 'backup': str(backup),
                          'receipt': str(output), 'protected_fields_unchanged': True}, indent=2))
    finally:
        engine.dispose()


if __name__ == '__main__':
    main()
