"""Allow descriptive Calendar delivery states without rejecting booking writes."""
from alembic import op
import sqlalchemy as sa

revision = '0016_calendar_status_width'
down_revision = '0015_calendar_bindings'
branch_labels = None
depends_on = None


def _resize(old, new):
    if op.get_bind().dialect.name == 'sqlite':
        with op.batch_alter_table('sessions') as batch:
            batch.alter_column('calendar_sync_status', existing_type=sa.String(old),
                               type_=sa.String(new), existing_nullable=False)
    else:
        op.alter_column('sessions', 'calendar_sync_status', existing_type=sa.String(old),
                        type_=sa.String(new), existing_nullable=False)


def upgrade():
    _resize(16, 32)


def downgrade():
    oversized = op.get_bind().execute(sa.text(
        'SELECT count(*) FROM sessions WHERE length(calendar_sync_status) > 16')).scalar_one()
    if oversized:
        raise RuntimeError('Reconcile longer Calendar delivery states before downgrading; existing states must not be truncated.')
    _resize(32, 16)
