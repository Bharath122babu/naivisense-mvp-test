"""Retain encrypted answer-time source descriptions and warning notices."""
from alembic import op
import sqlalchemy as sa

revision = '0014_chat_provenance'
down_revision = '0013_active_chat_threads'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('chat_messages', sa.Column('metadata_encrypted', sa.Text(), nullable=True))
    op.create_table('form_drafts',
        sa.Column('id',sa.String(24),primary_key=True),
        sa.Column('created_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('updated_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('actor_id',sa.String(24),sa.ForeignKey('users.id',ondelete='CASCADE'),nullable=False),
        sa.Column('center_id',sa.String(24),sa.ForeignKey('users.id',ondelete='CASCADE'),nullable=False),
        sa.Column('actor_role',sa.String(40),nullable=False),
        sa.Column('draft_key',sa.String(120),nullable=False),
        sa.Column('content_encrypted',sa.Text(),nullable=False),
        sa.UniqueConstraint('actor_id','draft_key',name='uq_form_draft_actor_key'))
    op.create_index('ix_form_drafts_actor_id','form_drafts',['actor_id'])
    op.create_index('ix_form_drafts_center_id','form_drafts',['center_id'])


def downgrade():
    # Export conversation provenance before rollback if it must be retained.
    op.drop_table('form_drafts')
    op.drop_column('chat_messages', 'metadata_encrypted')
