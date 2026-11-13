"""Digital parent consent documents, child consent status, and guardian verification models."""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

revision = '0017_digital_consent_system'
down_revision = '0016_calendar_status_width'
branch_labels = None
depends_on = None

JSON = sa.JSON().with_variant(JSONB(), 'postgresql')


def upgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)
    tables = set(insp.get_table_names())

    if 'consent_documents' not in tables:
        op.create_table(
            'consent_documents',
            sa.Column('id', sa.String(24), primary_key=True),
            sa.Column('version', sa.String(32), nullable=False),
            sa.Column('category', sa.String(40), nullable=False),
            sa.Column('title', sa.String(160), nullable=False),
            sa.Column('summary', sa.Text(), nullable=False),
            sa.Column('body', sa.Text(), nullable=False),
            sa.Column('is_required', sa.Boolean(), nullable=False, server_default='0'),
            sa.Column('effective_date', sa.DateTime(timezone=True), nullable=False),
            sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
            sa.Column('is_active', sa.Boolean(), nullable=False, server_default='1'),
            sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
            sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False),
        )
        op.create_index('ix_consent_documents_category', 'consent_documents', ['category'])
        op.create_index('ix_consent_documents_version', 'consent_documents', ['version'])

    if 'child_consents' not in tables:
        op.create_table(
            'child_consents',
            sa.Column('id', sa.String(24), primary_key=True),
            sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=False),
            sa.Column('child_id', sa.String(24), sa.ForeignKey('children.id', ondelete='RESTRICT'), nullable=False),
            sa.Column('guardian_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=False),
            sa.Column('category', sa.String(40), nullable=False),
            sa.Column('status', sa.String(20), nullable=False),
            sa.Column('purpose', sa.String(120), nullable=False),
            sa.Column('policy_version', sa.String(32), nullable=False),
            sa.Column('granted_at', sa.DateTime(timezone=True), nullable=True),
            sa.Column('effective_at', sa.DateTime(timezone=True), nullable=True),
            sa.Column('withdrawn_at', sa.DateTime(timezone=True), nullable=True),
            sa.Column('revocation_reason', sa.Text(), nullable=True),
            sa.Column('method', sa.String(40), nullable=False, server_default='digital_app_auth'),
            sa.Column('evidence_meta', JSON, nullable=False, server_default='{}'),
            sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
            sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False),
            sa.UniqueConstraint('child_id', 'category', name='uq_child_consent_category'),
        )
        op.create_index('ix_child_consents_center_id', 'child_consents', ['center_id'])
        op.create_index('ix_child_consents_child_id', 'child_consents', ['child_id'])
        op.create_index('ix_child_consents_guardian_id', 'child_consents', ['guardian_id'])
        op.create_index('ix_child_consents_category', 'child_consents', ['category'])

    if 'guardian_verifications' not in tables:
        op.create_table(
            'guardian_verifications',
            sa.Column('id', sa.String(24), primary_key=True),
            sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=False),
            sa.Column('child_id', sa.String(24), sa.ForeignKey('children.id', ondelete='RESTRICT'), nullable=False),
            sa.Column('guardian_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=False),
            sa.Column('relationship', sa.String(40), nullable=False, server_default='parent'),
            sa.Column('verification_status', sa.String(20), nullable=False, server_default='verified'),
            sa.Column('verified_by', sa.String(24), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
            sa.Column('verified_at', sa.DateTime(timezone=True), nullable=True),
            sa.Column('dispute_reason', sa.Text(), nullable=True),
            sa.Column('notes', sa.Text(), nullable=True),
            sa.Column('document_url', sa.Text(), nullable=True),
            sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
            sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False),
            sa.UniqueConstraint('child_id', 'guardian_id', name='uq_child_guardian_verification'),
        )
        for field in ('center_id', 'child_id', 'guardian_id', 'verification_status'):
            op.create_index(f'ix_guardian_verifications_{field}', 'guardian_verifications', [field])


def downgrade():
    op.drop_table('guardian_verifications')
    op.drop_table('child_consents')
    op.drop_table('consent_documents')
