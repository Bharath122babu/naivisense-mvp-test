"""Add session workflows without modifying existing clinical data."""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

revision='0007_session_workflows'
down_revision='0006_centre_approval'
branch_labels=None
depends_on=None

def upgrade():
    for col in (
        sa.Column('notes_published',sa.Boolean(),nullable=False,server_default=sa.true()),
        sa.Column('outcome_reason',sa.Text()),sa.Column('follow_up_owner',sa.String(24)),
        sa.Column('follow_up_due',sa.DateTime(timezone=True)),
        sa.Column('follow_up_status',sa.String(20),nullable=False,server_default='none'),
        sa.Column('follow_up_resolution',sa.Text())):
        op.add_column('sessions',col)
    def base():
        return [sa.Column('id',sa.String(24),primary_key=True),sa.Column('created_at',sa.DateTime(timezone=True),nullable=False),sa.Column('updated_at',sa.DateTime(timezone=True),nullable=False),
            sa.Column('center_id',sa.String(24),sa.ForeignKey('users.id'),nullable=False),
            sa.Column('child_id',sa.String(24),sa.ForeignKey('children.id'),nullable=False),
            sa.Column('session_id',sa.String(24),sa.ForeignKey('sessions.id'),nullable=False)]
    js=sa.JSON().with_variant(JSONB(),'postgresql')
    op.create_table('session_feedback',*base(),sa.Column('parent_id',sa.String(24),sa.ForeignKey('users.id'),nullable=False),sa.Column('therapist_id',sa.String(24),sa.ForeignKey('users.id'),nullable=False),sa.Column('rating',sa.Integer(),nullable=False),sa.Column('comment',sa.Text(),nullable=False),sa.Column('history',js,nullable=False),sa.Column('reply',sa.Text()),sa.Column('replied_by',sa.String(24)),sa.UniqueConstraint('session_id','parent_id',name='uq_session_feedback_parent'),sa.CheckConstraint('rating >= 1 AND rating <= 5',name='ck_feedback_rating'))
    op.create_table('session_change_requests',*base(),sa.Column('parent_id',sa.String(24),sa.ForeignKey('users.id'),nullable=False),sa.Column('kind',sa.String(20),nullable=False),sa.Column('reason',sa.Text(),nullable=False),sa.Column('requested_at',sa.DateTime(timezone=True)),sa.Column('status',sa.String(20),nullable=False),sa.Column('resolution',sa.Text()),sa.Column('resolved_by',sa.String(24)))
    op.create_table('session_note_drafts',*base(),sa.Column('actor_id',sa.String(24),sa.ForeignKey('users.id'),nullable=False),sa.Column('content_encrypted',sa.Text(),nullable=False),sa.UniqueConstraint('session_id','actor_id',name='uq_session_note_draft'))
    op.create_table('ai_leases',sa.Column('slot',sa.Integer(),primary_key=True),sa.Column('owner',sa.String(64),nullable=False),sa.Column('expires_at',sa.DateTime(timezone=True),nullable=False))
    for table in ('session_feedback','session_change_requests'):
        for col in ('center_id','child_id','session_id'):op.create_index(f'ix_{table}_{col}',table,[col])
    op.create_index('ix_session_change_requests_status','session_change_requests',['status'])
    op.create_index('uq_session_change_pending','session_change_requests',['session_id','parent_id'],unique=True,sqlite_where=sa.text("status='pending'"),postgresql_where=sa.text("status='pending'"))
    op.create_index('ix_sessions_follow_up_queue','sessions',['center_id','follow_up_status','follow_up_owner','follow_up_due'])

def downgrade():
    for table in ('ai_leases','session_note_drafts','session_change_requests','session_feedback'):op.drop_table(table)
    op.drop_index('ix_sessions_follow_up_queue',table_name='sessions')
    with op.batch_alter_table('sessions') as batch:
        for col in ('notes_published','outcome_reason','follow_up_owner','follow_up_due','follow_up_status','follow_up_resolution'):batch.drop_column(col)
