"""CI-only Docker rehearsal for restricted roles and encrypted backup recovery."""
import os
import secrets
import subprocess
import tempfile
from pathlib import Path
import backup_restore as backup
import rollback_production
import promote_production


def redact(text, values):
    for value in values:
        if len(value) >= 16:
            text = text.replace(value, '[REDACTED-CI-SECRET]')
    return text


def main():
    if os.environ.get('CI') != 'true':
        raise RuntimeError('This rehearsal is only enabled in CI')
    with tempfile.TemporaryDirectory(prefix='naivisense-operations-') as temporary:
        root = Path(temporary)
        env_file = root / 'production.env'
        values = {'PUBLIC_DOMAIN': 'app.example.test', 'ACME_EMAIL': 'ci@example.test', 'RELEASE_TAG': 'operations-ci',
                  'RECOVERY_SMTP_HOST': 'smtp.example.test', 'RECOVERY_SMTP_USER': 'ci@example.test',
                  'RECOVERY_SMTP_PASSWORD': secrets.token_hex(32), 'RECOVERY_SMTP_FROM': 'ci@example.test'}
        for name in ('POSTGRES_PASSWORD', 'RUNTIME_DB_PASSWORD', 'JWT_ACCESS_SECRET', 'JWT_REFRESH_SECRET',
                     'GOOGLE_OAUTH_STATE_SECRET', 'FIELD_ENCRYPTION_KEY','BACKUP_ENCRYPTION_KEY'):
            values[name] = secrets.token_hex(32)
        env_file.write_text(''.join(f'{name}={value}\n' for name, value in values.items()))
        hidden = [value for name, value in values.items() if any(marker in name for marker in ('PASSWORD', 'SECRET', 'KEY'))]

        def run(command):
            result = subprocess.run(command, cwd=backup.ROOT, capture_output=True, timeout=300)
            if result.returncode:
                output = (result.stdout + result.stderr).decode(errors='replace')
                print(redact(output, hidden)[-24000:], flush=True)
                raise RuntimeError('Disposable operations command failed')
            return result.stdout

        # Diagnostics are enabled only inside this explicit CI rehearsal.
        # The general backup CLI continues to suppress provider output.
        original_run = backup._run
        backup._run = run
        base = backup.compose(env_file, 'naivisense-operations-ci')
        restored = backup.compose(env_file, 'naivisense-ci-restore-test')
        stage = 'build production container'
        try:
            print('Operations stage: ' + stage, flush=True)
            run(base + ['build', 'migrate'])
            stage = 'start restricted API and dependencies'
            print('Operations stage: ' + stage, flush=True)
            run(base + ['up', '-d', '--wait', '--wait-timeout', '180', 'api'])
            stage = 'seed disposable database and protected media'
            print('Operations stage: ' + stage, flush=True)
            run(base + ['exec', '-T', '-e', 'NAIVISENSE_CI_OPERATIONS=true', 'api', 'python', 'scripts/ci_backup_data.py', 'seed'])
            stage = 'rehearse immutable API image switching without changing the database'
            print('Operations stage: ' + stage, flush=True)
            container = run(base + ['ps', '--status', 'running', '--quiet', 'api']).decode().strip()
            image = run(['docker', 'inspect', '--format', '{{.Image}}', container]).decode().strip()
            revision = backup.runpy.run_path(str(backup.ROOT/'backend/app/schema_version.py'))['CURRENT_REVISION']
            rollback_production.rollback(env_file, 'naivisense-operations-ci', image, revision,
                                         execute=lambda command: run(command).decode().strip())
            # This mechanics rehearsal uses the same reviewed image; deployment
            # acceptance must separately check the actual previous release image.
            run(base + ['exec', '-T', '-e', 'NAIVISENSE_CI_OPERATIONS=true', 'api', 'python', 'scripts/ci_backup_data.py', 'verify'])
            stage = 'rehearse verified promotion and failed-public-check rollback'
            print('Operations stage: ' + stage, flush=True)
            os.environ['NAIVISENSE_CI_PROMOTION']='true'
            execute=lambda command: run(command).decode().strip()
            def probe(_origin,expected):promote_production.readiness(base,expected,execute)
            promote_production.promote(env_file,'naivisense-operations-ci','1'*40,execute=execute,probe=probe)
            def failed_probe(*_):raise RuntimeError('Injected public readiness failure')
            try:
                promote_production.promote(env_file,'naivisense-operations-ci','2'*40,execute=execute,probe=failed_probe)
            except RuntimeError as error:
                if 'previous image was restored' not in str(error):raise
            else:raise RuntimeError('Injected health failure did not block promotion')
            promote_production.readiness(base,revision,execute)
            run(base + ['exec', '-T', '-e', 'NAIVISENSE_CI_OPERATIONS=true', 'api', 'python', 'scripts/ci_backup_data.py', 'verify'])
            os.environ.pop('NAIVISENSE_CI_PROMOTION',None)
            key = secrets.token_bytes(32)
            stage = 'create encrypted consistent backup'
            print('Operations stage: ' + stage, flush=True)
            backup.create_backup(env_file, root / 'backup', key, project='naivisense-operations-ci')
            stage = 'restore into isolated project and check restricted role'
            print('Operations stage: ' + stage, flush=True)
            backup.restore_drill(env_file, root / 'backup', 'naivisense-ci-restore-test', key)
            stage = 'verify recovered data, protected media and encryption key'
            print('Operations stage: ' + stage, flush=True)
            run(restored + ['run', '--rm', '--no-deps', '-T', '-e', 'NAIVISENSE_CI_OPERATIONS=true', 'api', 'python', 'scripts/ci_backup_data.py', 'verify'])
            print('Production role/startup and encrypted database/media recovery rehearsal passed', flush=True)
        except Exception:
            print('Operations failed at stage: ' + stage, flush=True)
            for project in (base, restored):
                try:
                    output = run(project + ['logs', '--no-color', '--tail=60'])
                    print(redact(output.decode(errors='replace'), hidden)[-24000:], flush=True)
                except Exception:
                    print('Disposable container logs unavailable', flush=True)
            raise
        finally:
            for project in (restored, base):
                try:
                    run(project + ['down', '--volumes'])
                except Exception:
                    print('Disposable project cleanup failed', flush=True)
            backup._run = original_run


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Operations CI rehearsal failed; inspect the redacted stage diagnostics')
        raise SystemExit(1)
