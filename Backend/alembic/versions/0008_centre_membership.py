"""Isolate unapproved applications from authenticated accounts. No data rewrites."""
from alembic import op
import sqlalchemy as sa

revision='0008_centre_membership'
down_revision='0007_session_workflows'
branch_labels=None
depends_on=None

def upgrade():
    op.create_table('centre_join_requests',
        sa.Column('id',sa.String(24),primary_key=True),
        sa.Column('created_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('updated_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('center_id',sa.String(24),sa.ForeignKey('users.id',ondelete='CASCADE'),nullable=False),
        sa.Column('name',sa.String(100),nullable=False),sa.Column('phone',sa.String(20),nullable=False),
        sa.Column('email',sa.String(254)),sa.Column('requested_role',sa.String(16),nullable=False),
        sa.Column('status',sa.String(16),nullable=False),
        sa.Column('receipt_hash',sa.String(64),nullable=False,unique=True),
        sa.Column('expires_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('reviewed_by',sa.String(24)),sa.Column('reviewed_at',sa.DateTime(timezone=True)),
        sa.Column('user_id',sa.String(24),sa.ForeignKey('users.id',ondelete='SET NULL')),
        sa.CheckConstraint("status IN ('pending','approved','rejected')",name='ck_join_status'),
        sa.CheckConstraint("requested_role IN ('parent','clinician')",name='ck_join_role'))
    op.create_index('ix_join_queue','centre_join_requests',['center_id','status','created_at'])
    op.create_index('uq_join_pending_phone','centre_join_requests',['center_id','phone'],unique=True,
        sqlite_where=sa.text("status='pending'"),postgresql_where=sa.text("status='pending'"))

def downgrade():
    op.drop_table('centre_join_requests')
