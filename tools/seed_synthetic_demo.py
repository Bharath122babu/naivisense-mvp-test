"""Create the README's synthetic accounts in a NEW local SQLite database.

Run before the local launcher. Existing databases are never replaced or edited.
"""
import argparse
import json
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=ROOT / '.local/naivisense.db')
    args = parser.parse_args()
    target = args.output.resolve()
    local = (ROOT / '.local').resolve()
    if not target.is_relative_to(local) or target.suffix != '.db' or target.exists():
        parser.error('Choose a new .db file inside .local; existing databases are never changed')
    local.mkdir(exist_ok=True)
    target.parent.mkdir(parents=True, exist_ok=True)
    from run_local import ensure_dev_secrets
    saved = ensure_dev_secrets()
    os.environ.update(
        ENVIRONMENT='development', DATABASE_URL='sqlite:///' + target.as_posix(),
        AUTO_CREATE_SCHEMA='true', FIELD_ENCRYPTION_KEY=saved['field'],
        JWT_ACCESS_SECRET=saved['access'], JWT_REFRESH_SECRET=saved['refresh'],
        GOOGLE_OAUTH_STATE_SECRET=saved['oauth'], UPLOAD_DIR=str(local / 'uploads'),
        LOG_DIR=str(local / 'logs'), SERVE_FRONTEND='false', JOBS_ENABLED='false',
        GEMINI_API_KEY='', DEEPSEEK_API_KEY='', MIMO_API_KEY='',
        GOOGLE_CLIENT_ID='', GOOGLE_CLIENT_SECRET='', RECOVERY_SMTP_HOST='',
        AUTO_SCHEDULE_RECURRING_SESSIONS='false',
    )
    sys.path.insert(0, str(ROOT / 'backend'))
    from app.db import Base, engine, SessionLocal
    from app import models
    from app.services.sdg_seed import import_sdg
    data = json.loads((ROOT / 'backend/fixtures/naivisense_seed.json').read_text(encoding='utf-8-sig'))
    def phone(index):
        return '+91' + str(9000000000 + index)
    data['centre_head']['phone'] = phone(2)
    for index, staff in enumerate(data['staff'], 3):
        staff['phone'] = phone(index)
    for index, family in enumerate(data['families'], 9):
        family['parent']['phone'] = phone(index)
    # Exclusive creation prevents two seed invocations selecting the same output.
    with target.open('xb'):
        pass
    Base.metadata.create_all(engine)
    try:
        with SessionLocal() as db:
            report = import_sdg(db, data, password_factory=lambda: '12345678abcd')
            admin = db.query(models.User).filter_by(role='platform_admin').one()
            admin.name, admin.phone = 'Arjun Rao', phone(1)
            db.commit()
        print(json.dumps({'synthetic': True, 'database': str(target), 'accounts': 17,
                          'children': report['counts']['children'] if 'children' in report['counts'] else 10}))
    finally:
        engine.dispose()


if __name__ == '__main__':
    main()
