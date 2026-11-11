"""Generate random development-only DB/signing secrets; never overwrite existing values."""
import os
from pathlib import Path
import secrets
import sys

root = Path(__file__).resolve().parents[1]
target = root / '.env.dev'
if target.exists():
    print('Refusing to overwrite existing .env.dev; rotate explicitly if required.',file=sys.stderr)
    sys.exit(1)
values = {name: secrets.token_hex(32) for name in (
    'POSTGRES_PASSWORD','RUNTIME_DB_PASSWORD','JWT_ACCESS_SECRET','JWT_REFRESH_SECRET',
    'GOOGLE_OAUTH_STATE_SECRET','FIELD_ENCRYPTION_KEY')}
values['API_BIND_IP'] = '127.0.0.1'
# owner-readable only and do not echo secrets.
fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
with os.fdopen(fd, 'w', encoding='utf-8') as f:
    f.write('# DEVELOPMENT ONLY: do not reuse these values in production.\n')
    for key, value in values.items(): f.write(f'{key}={value}\n')
print('Created .env.dev with private random development credentials (contents not displayed).')
