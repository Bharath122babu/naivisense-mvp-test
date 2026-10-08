"""Durable delivery and actor-scoped request results."""
from alembic import op
import sqlalchemy as sa

revision='0004_reliability'
down_revision='0003_security_controls'
branch_labels=None
depends_on=None

def upgrade():
    op.add_column('sessions',sa.Column('calendar_sync_status',sa.String(16),nullable=False,server_default='disabled'))
    op.add_column('sessions',sa.Column('calendar_version',sa.Integer,nullable=False,server_default='0'))
    op.execute("UPDATE sessions SET calendar_sync_status='synced' WHERE calendar_event_id IS NOT NULL")
    op.create_table('operations',
        sa.Column('id',sa.String(64),primary_key=True),
        sa.Column('actor_id',sa.String(24),nullable=False),
        sa.Column('fingerprint',sa.String(64),nullable=False),
        sa.Column('owner',sa.String(32),nullable=False),
        sa.Column('status',sa.String(16),nullable=False),
        sa.Column('response_encrypted',sa.Text,nullable=True),
        sa.Column('status_code',sa.Integer,nullable=True),
        sa.Column('lease_until',sa.DateTime(timezone=True),nullable=False),
        sa.Column('expires_at',sa.DateTime(timezone=True),nullable=False))
    op.create_index('ix_operations_actor_id','operations',['actor_id'])
    op.create_index('ix_operations_expires_at','operations',['expires_at'])
    op.create_table('jobs',
        sa.Column('id',sa.String(24),primary_key=True),
        sa.Column('created_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('updated_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('kind',sa.String(32),nullable=False),
        sa.Column('dedupe_key',sa.String(160),nullable=False,unique=True),
        sa.Column('payload_encrypted',sa.Text,nullable=False),
        sa.Column('status',sa.String(16),nullable=False),
        sa.Column('attempts',sa.Integer,nullable=False),
        sa.Column('available_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('lease_until',sa.DateTime(timezone=True)),
        sa.Column('owner',sa.String(32)),
        sa.Column('error_code',sa.String(80)))
    for column in ('kind','status','available_at'):op.create_index('ix_jobs_'+column,'jobs',[column])

def downgrade():
    op.drop_table('jobs');op.drop_table('operations')
    op.drop_column('sessions','calendar_version');op.drop_column('sessions','calendar_sync_status')
