"""The deployed cloud app must not recreate a SQLite demo after config loss."""
from pathlib import Path
from dotenv import dotenv_values


def require_private_data_profile(env_file:Path):
    if not env_file.is_file() or env_file.is_symlink():
        raise RuntimeError('Cloud data configuration is missing; restore private settings before starting')
    values=dotenv_values(env_file)
    if str(values.get('REQUIRE_POSTGRES','')).lower()!='true' or not str(values.get('DATABASE_URL','')).startswith(
            ('postgresql+psycopg://','postgresql://','postgres://')):
        raise RuntimeError('Cloud app requires its configured PostgreSQL database; SQLite fallback is disabled')
    if values.get('MEDIA_STORAGE_BACKEND')!='vercel_blob' or not all(values.get(k) for k in ('BLOB_STORE_ID','BLOB_READ_WRITE_TOKEN')):
        raise RuntimeError('Cloud app requires its configured private media store; local-only fallback is disabled')
