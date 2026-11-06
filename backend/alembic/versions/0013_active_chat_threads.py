"""Keep one open chat per caregiver and child, preserving chat history."""
from alembic import op
import sqlalchemy as sa

revision = '0013_active_chat_threads'
down_revision = '0012_data_foundation'
branch_labels = None
depends_on = None


def upgrade():
    op.execute('''
        UPDATE chat_threads SET is_active = FALSE WHERE id IN (
            SELECT id FROM (
                SELECT id, ROW_NUMBER() OVER (
                    PARTITION BY center_id, parent_id, child_id ORDER BY updated_at DESC, id
                ) AS position
                FROM chat_threads WHERE is_active IS TRUE AND child_id IS NOT NULL
            ) AS ranked WHERE position > 1
        )
    ''')
    active = sa.text('is_active IS TRUE')
    op.create_index('uq_chat_thread_one_active', 'chat_threads', ['center_id', 'parent_id', 'child_id'],
                    unique=True, postgresql_where=active, sqlite_where=active)


def downgrade():
    op.drop_index('uq_chat_thread_one_active', table_name='chat_threads')
