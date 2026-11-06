"""Record plan retirement without rewriting existing care records.

Legacy NULL retirement dates remain distinguishable from measured retirement
timestamps; progress readers infer a conservative boundary from the successor.
"""
from alembic import op
import sqlalchemy as sa

revision = '0011_plan_retirement'
down_revision = '0010_clinical_revisions'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('home_plans', sa.Column('retired_at', sa.DateTime(timezone=True), nullable=True))
    op.add_column('diet_plans', sa.Column('retired_at', sa.DateTime(timezone=True), nullable=True))


def downgrade():
    op.drop_column('diet_plans', 'retired_at')
    op.drop_column('home_plans', 'retired_at')
