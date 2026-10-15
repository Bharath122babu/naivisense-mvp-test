"""CI-only Docker rehearsal for restricted roles and encrypted backup recovery."""
import os
import secrets
import tempfile
from pathlib import Path
from backup_restore import create_backup,restore_drill,compose,_run


def main():
    if os.environ.get('CI')!='true':raise RuntimeError('This rehearsal is only enabled in CI')
    with tempfile.TemporaryDirectory(prefix='naivisense-operations-') as temporary:
        root=Path(temporary);env_file=root/'production.env'
        values={'PUBLIC_DOMAIN':'app.example.test','ACME_EMAIL':'ci@example.test','RELEASE_TAG':'operations-ci',
            'RECOVERY_SMTP_HOST':'smtp.example.test','RECOVERY_SMTP_USER':'ci@example.test',
            'RECOVERY_SMTP_PASSWORD':secrets.token_hex(32),'RECOVERY_SMTP_FROM':'ci@example.test'}
        for name in ('POSTGRES_PASSWORD','RUNTIME_DB_PASSWORD','JWT_ACCESS_SECRET','JWT_REFRESH_SECRET',
                'GOOGLE_OAUTH_STATE_SECRET','FIELD_ENCRYPTION_KEY'):values[name]=secrets.token_hex(32)
        env_file.write_text(''.join(f'{name}={value}\n' for name,value in values.items()))
        base=compose(env_file,'naivisense-operations-ci')
        _run(base+['build','migrate'])
        _run(base+['up','-d','--wait','--wait-timeout','180','api'])
        _run(base+['exec','-T','-e','NAIVISENSE_CI_OPERATIONS=true','api','python','scripts/ci_backup_data.py','seed'])
        key=secrets.token_bytes(32)
        create_backup(env_file,root/'backup',key,project='naivisense-operations-ci')
        restore_drill(env_file,root/'backup','naivisense-ci-restore-test',key)
        restored=compose(env_file,'naivisense-ci-restore-test')
        _run(restored+['run','--rm','--no-deps','-T','-e','NAIVISENSE_CI_OPERATIONS=true','api','python','scripts/ci_backup_data.py','verify'])
        _run(restored+['down','--volumes'])
        _run(base+['down','--volumes'])
        print('Production role/startup and encrypted database/media recovery rehearsal passed')


if __name__=='__main__':
    try:main()
    except Exception:
        print('Operations CI rehearsal failed; inspect Docker health and stage logs')
        raise SystemExit(1)
