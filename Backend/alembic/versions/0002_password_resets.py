"""Persist single-use password recovery links.

Revision ID: 0002_password_resets
Revises: 0001_python_postgres
"""
from alembic import op
import sqlalchemy as sa

revision = "0002_password_resets"
down_revision = "0001_python_postgres"
branch_labels = None
depends_on = None

def upgrade():
    op.create_table(
        "password_resets",
        sa.Column("token_hash",sa.String(64),primary_key=True),
        sa.Column("user_id",sa.String(24),sa.ForeignKey("users.id",ondelete="CASCADE"),nullable=False),
        sa.Column("expires_at",sa.DateTime(timezone=True),nullable=False),
        sa.Column("used_at",sa.DateTime(timezone=True),nullable=True),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False),
    )
    op.create_index("ix_password_resets_user_id","password_resets",["user_id"])

def downgrade():
    op.drop_index("ix_password_resets_user_id",table_name="password_resets")
    op.drop_table("password_resets")
