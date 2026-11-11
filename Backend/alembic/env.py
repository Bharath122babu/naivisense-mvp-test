from __future__ import annotations
from logging.config import fileConfig
import os
from alembic import context
from sqlalchemy import engine_from_config, pool
from app.config import _database_url

config = context.config
if config.config_file_name and not config.attributes.get('keep_log_keeper'):
    fileConfig(config.config_file_name, disable_existing_loggers=False)
url = _database_url() if os.getenv("DATABASE_URL") else None
if url:
    config.set_main_option("sqlalchemy.url", url.replace("%", "%%"))

# Migrations are intentionally frozen and explicit. Runtime models are not imported
# here, so historical revisions cannot silently change when ORM definitions evolve.
target_metadata = None

def run_migrations_offline():
    context.configure(url=config.get_main_option("sqlalchemy.url"), literal_binds=True, dialect_opts={"paramstyle": "named"})
    with context.begin_transaction():
        context.run_migrations()

def run_migrations_online():
    supplied=config.attributes.get('connection')
    if supplied is not None:
        context.configure(connection=supplied,target_metadata=target_metadata,compare_type=True,
            version_table_schema=config.attributes.get('version_table_schema'))
        with context.begin_transaction():context.run_migrations()
        return
    connectable = engine_from_config(config.get_section(config.config_ini_section) or {}, prefix="sqlalchemy.", poolclass=pool.NullPool)
    with connectable.connect() as connection:
        context.configure(connection=connection, target_metadata=target_metadata, compare_type=True)
        with context.begin_transaction():
            context.run_migrations()

if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
