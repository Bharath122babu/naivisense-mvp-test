"""Add transactional resource versions. Preserve all existing business data."""
from alembic import op
import sqlalchemy as sa

revision = '0009_resource_revisions'
down_revision = '0008_centre_membership'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table('resource_revisions',
        sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='CASCADE'), primary_key=True),
        sa.Column('child_id', sa.String(24), primary_key=True),
        sa.Column('resource', sa.String(32), primary_key=True),
        sa.Column('revision', sa.Integer(), nullable=False))


def downgrade():
    op.drop_table('resource_revisions')
