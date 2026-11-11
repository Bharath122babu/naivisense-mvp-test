"""Shared rate limits, audit trail and contact verification."""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

revision="0003_security_controls"
down_revision="0002_password_resets"
branch_labels=None
depends_on=None

def upgrade():
    op.create_index("uq_payments_provider_order","payments",["razorpay_order_id"],unique=True)
    op.create_index("uq_payments_provider_payment","payments",["razorpay_payment_id"],unique=True)
    op.create_table("rate_buckets",sa.Column("key",sa.String(64),primary_key=True),sa.Column("window",sa.Integer,primary_key=True),sa.Column("count",sa.Integer,nullable=False))
    op.create_table("email_verifications",sa.Column("token_hash",sa.String(64),primary_key=True),sa.Column("user_id",sa.String(24),sa.ForeignKey("users.id",ondelete="CASCADE"),nullable=False),sa.Column("expires_at",sa.DateTime(timezone=True),nullable=False),sa.Column("used_at",sa.DateTime(timezone=True)),sa.Column("created_at",sa.DateTime(timezone=True),nullable=False))
    op.create_index("ix_email_verifications_user_id","email_verifications",["user_id"])
    op.create_table("audit_events",sa.Column("id",sa.String(24),primary_key=True),sa.Column("created_at",sa.DateTime(timezone=True),nullable=False),sa.Column("updated_at",sa.DateTime(timezone=True),nullable=False),sa.Column("actor_id",sa.String(24)),sa.Column("center_id",sa.String(24)),sa.Column("action",sa.String(80),nullable=False),sa.Column("target_id",sa.String(24)),sa.Column("details",sa.JSON().with_variant(JSONB(),'postgresql'),nullable=False))
    for column in ("actor_id","center_id","action"):op.create_index("ix_audit_events_"+column,"audit_events",[column])

def downgrade():
    op.drop_index("uq_payments_provider_payment",table_name="payments")
    op.drop_index("uq_payments_provider_order",table_name="payments")
    op.drop_table("audit_events")
    op.drop_table("email_verifications")
    op.drop_table("rate_buckets")
