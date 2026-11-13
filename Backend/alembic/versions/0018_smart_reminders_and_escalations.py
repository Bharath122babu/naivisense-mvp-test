"""Smart reminders, notification preferences, device push tokens, and clinical escalation engine."""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

revision = '0018_smart_reminders_and_escalations'
down_revision = '0017_digital_consent_system'
branch_labels = None
depends_on = None

JSON = sa.JSON().with_variant(JSONB(), 'postgresql')


def upgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)
    tables = set(insp.get_table_names())

    # 1. Notification Preferences
    if 'notification_preferences' not in tables:
        op.create_table(
            'notification_preferences',
            sa.Column('id', sa.String(24), primary_key=True),
            sa.Column('user_id', sa.String(24), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
            sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
            sa.Column('appointment_reminders', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('home_activity_reminders', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('documentation_reminders', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('clinical_review_reminders', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('diet_reminders', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('in_app_enabled', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('push_enabled', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('email_enabled', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('quiet_hours_enabled', sa.Boolean(), server_default='false', nullable=False),
            sa.Column('quiet_hours_start', sa.String(5), server_default='22:00', nullable=False),
            sa.Column('quiet_hours_end', sa.String(5), server_default='07:00', nullable=False),
            sa.Column('timezone', sa.String(50), server_default='Asia/Kolkata', nullable=False),
            sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.UniqueConstraint('user_id', name='uq_user_notification_preference'),
        )
        op.create_index('ix_notif_pref_center', 'notification_preferences', ['center_id'])

    # 2. Device Push Tokens
    if 'device_push_tokens' not in tables:
        op.create_table(
            'device_push_tokens',
            sa.Column('id', sa.String(24), primary_key=True),
            sa.Column('user_id', sa.String(24), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
            sa.Column('token', sa.String(255), nullable=False),
            sa.Column('platform', sa.String(20), server_default='android', nullable=False),
            sa.Column('device_name', sa.String(100), nullable=True),
            sa.Column('is_active', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('last_used_at', sa.DateTime(timezone=True), nullable=True),
            sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.UniqueConstraint('token', name='uq_device_push_token'),
        )
        op.create_index('ix_device_push_user', 'device_push_tokens', ['user_id'])

    # 3. Smart Reminders
    if 'smart_reminders' not in tables:
        op.create_table(
            'smart_reminders',
            sa.Column('id', sa.String(24), primary_key=True),
            sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
            sa.Column('recipient_id', sa.String(24), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
            sa.Column('entity_type', sa.String(50), nullable=False),
            sa.Column('entity_id', sa.String(24), nullable=False),
            sa.Column('child_id', sa.String(24), sa.ForeignKey('children.id', ondelete='SET NULL'), nullable=True),
            sa.Column('category', sa.String(40), nullable=False),
            sa.Column('title', sa.String(200), nullable=False),
            sa.Column('body', sa.Text(), nullable=False),
            sa.Column('scheduled_at', sa.DateTime(timezone=True), nullable=False),
            sa.Column('recipient_timezone', sa.String(50), server_default='UTC', nullable=False),
            sa.Column('channel', sa.String(20), server_default='in_app', nullable=False),
            sa.Column('status', sa.String(20), server_default='scheduled', nullable=False),
            sa.Column('delivery_confirmed_at', sa.DateTime(timezone=True), nullable=True),
            sa.Column('failure_reason', sa.Text(), nullable=True),
            sa.Column('retry_count', sa.Integer(), server_default='0', nullable=False),
            sa.Column('dedupe_key', sa.String(160), nullable=False),
            sa.Column('metadata_json', JSON, server_default='{}', nullable=False),
            sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.UniqueConstraint('dedupe_key', name='uq_smart_reminder_dedupe'),
        )
        op.create_index('ix_smart_reminders_recipient', 'smart_reminders', ['recipient_id'])
        op.create_index('ix_smart_reminders_status_time', 'smart_reminders', ['status', 'scheduled_at'])
        op.create_index('ix_smart_reminders_entity', 'smart_reminders', ['entity_type', 'entity_id'])

    # 4. Escalation Policies
    if 'escalation_policies' not in tables:
        op.create_table(
            'escalation_policies',
            sa.Column('id', sa.String(24), primary_key=True),
            sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
            sa.Column('policy_type', sa.String(50), nullable=False),
            sa.Column('target_role', sa.String(40), nullable=False),
            sa.Column('escalate_to_role', sa.String(40), nullable=False),
            sa.Column('threshold_hours', sa.Integer(), nullable=False),
            sa.Column('business_hours_only', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('is_active', sa.Boolean(), server_default='true', nullable=False),
            sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.UniqueConstraint('center_id', 'policy_type', name='uq_center_escalation_policy'),
        )
        op.create_index('ix_escalation_policies_center', 'escalation_policies', ['center_id'])

    # 5. Escalation Events
    if 'escalation_events' not in tables:
        op.create_table(
            'escalation_events',
            sa.Column('id', sa.String(24), primary_key=True),
            sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
            sa.Column('policy_id', sa.String(24), sa.ForeignKey('escalation_policies.id', ondelete='SET NULL'), nullable=True),
            sa.Column('entity_type', sa.String(50), nullable=False),
            sa.Column('entity_id', sa.String(24), nullable=False),
            sa.Column('from_user_id', sa.String(24), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
            sa.Column('escalated_to_user_id', sa.String(24), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
            sa.Column('reason', sa.Text(), nullable=False),
            sa.Column('status', sa.String(20), server_default='active', nullable=False),
            sa.Column('acknowledged_at', sa.DateTime(timezone=True), nullable=True),
            sa.Column('acknowledged_by', sa.String(24), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
            sa.Column('resolution_notes', sa.Text(), nullable=True),
            sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        )
        op.create_index('ix_escalation_events_center_status', 'escalation_events', ['center_id', 'status'])
        op.create_index('ix_escalation_events_escalated_to', 'escalation_events', ['escalated_to_user_id'])
        op.create_index('ix_escalation_events_entity', 'escalation_events', ['entity_type', 'entity_id'])


def downgrade():
    op.drop_table('escalation_events')
    op.drop_table('escalation_policies')
    op.drop_table('smart_reminders')
    op.drop_table('device_push_tokens')
    op.drop_table('notification_preferences')
