"""Stage only the API and compiled frontend for a private test-hosting repository."""
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / '.local/render-deploy'


def main():
    if not (ROOT / 'naivisense/build/web/index.html').is_file():
        raise SystemExit('Build the web frontend first')
    if DEST.exists():
        raise SystemExit('Deployment directory already exists; preserve it and review changes explicitly')
    DEST.mkdir(parents=True)
    files = []
    for name in ('app', 'alembic', 'scripts'):
        files.extend(p for p in (ROOT / 'backend' / name).rglob('*')
                     if p.is_file() and '__pycache__' not in p.parts and p.suffix not in {'.pyc', '.log', '.db'})
    files.extend(ROOT / 'backend' / name for name in ('alembic.ini', 'requirements.lock'))
    files.extend(p for p in (ROOT / 'naivisense/build/web').rglob('*') if p.is_file())
    for source in files:
        target = DEST / source.relative_to(ROOT)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
    shutil.copy2(ROOT / 'deploy/Dockerfile.team-test', DEST / 'Dockerfile')
    shutil.copy2(ROOT / 'deploy/render.team-test.yaml', DEST / 'render.yaml')
    (DEST / '.gitignore').write_text('.env*\n.local/\n.team-test/\n__pycache__/\n*.db\n*.log\n*.key\n*.keystore\n')
    (DEST / 'README.md').write_text(
        '# NaiviSense disposable team test\n\nDeployment snapshot; keep this repository private. '
        'Free Render server and PostgreSQL for synthetic data only. Free database expires after 30 days. '
        'Uploaded files disappear on server sleep/restart/redeploy. Email, SMS and AI providers are not configured. '
        'Render generates four private signing/encryption secrets and a temporary owner password. '
        'The initial owner phone is +919000000001; change the password at first login. '
        'Never commit credentials, databases, uploaded files, APKs or local tools.\n')
    print(f'Prepared {len(files)} application files in {DEST}; no local data or secrets copied.')


if __name__ == '__main__':
    main()
