"""Add clinical edit versions and encrypted revision history; preserve existing rows."""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

revision = '0010_clinical_revisions'
down_revision = '0009_resource_revisions'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('goals', sa.Column('version', sa.Integer(), server_default='1', nullable=False))
    op.add_column('reviews', sa.Column('version', sa.Integer(), server_default='1', nullable=False))
    op.create_table('clinical_revisions',
        sa.Column('id', sa.String(24), primary_key=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('center_id', sa.String(24), nullable=False),
        sa.Column('child_id', sa.String(24), nullable=True),
        sa.Column('actor_id', sa.String(24), nullable=True),
        sa.Column('resource', sa.String(40), nullable=False),
        sa.Column('resource_id', sa.String(24), nullable=False),
        sa.Column('operation', sa.String(12), nullable=False),
        sa.Column('changed_fields', sa.JSON().with_variant(JSONB(), 'postgresql'), nullable=False),
        sa.Column('snapshot_encrypted', sa.Text(), nullable=False))
    op.create_index('ix_clinical_revision_record', 'clinical_revisions', ['center_id', 'resource', 'resource_id', 'created_at'])


def downgrade():
    op.drop_table('clinical_revisions')
    for table in ('reviews', 'goals'):
        op.drop_column(table, 'version')
