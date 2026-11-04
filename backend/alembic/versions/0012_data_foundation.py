"""Add provenance without inventing historical consent, dates or asset facts."""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB
revision = '0012_data_foundation'
down_revision = '0011_plan_retirement'
branch_labels = None
depends_on = None
JSON = sa.JSON().with_variant(JSONB(), 'postgresql')

def upgrade():
    op.add_column('children', sa.Column('birth_date', sa.Date(), nullable=True))
    op.add_column('children', sa.Column('intake_schema_versions', JSON, nullable=False, server_default='{}'))
    op.create_table('consent_events', sa.Column('id', sa.String(24), primary_key=True), sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=False), sa.Column('child_id', sa.String(24), sa.ForeignKey('children.id', ondelete='RESTRICT'), nullable=False), sa.Column('recorded_by', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=True), sa.Column('guardian_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=False), sa.Column('purpose', sa.String(40), nullable=False), sa.Column('decision', sa.String(16), nullable=False), sa.Column('authority', sa.String(40), nullable=False), sa.Column('policy_version', sa.String(40), nullable=False), sa.Column('providers', JSON, nullable=False), sa.Column('effective_at', sa.DateTime(timezone=True)), sa.Column('recorded_at', sa.DateTime(timezone=True), nullable=False), sa.Column('record_hash', sa.String(64), nullable=False))
    op.create_table('media_assets', sa.Column('id', sa.String(24), primary_key=True), sa.Column('created_at', sa.DateTime(timezone=True), nullable=False), sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False), sa.Column('url', sa.String(255), unique=True, nullable=False), sa.Column('storage_backend', sa.String(24), nullable=False), sa.Column('content_type', sa.String(120), nullable=False), sa.Column('size_bytes', sa.Integer(), nullable=False), sa.Column('sha256', sa.String(64), nullable=False), sa.Column('owner_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=True), sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=True), sa.Column('child_id', sa.String(24), sa.ForeignKey('children.id', ondelete='RESTRICT'), nullable=True), sa.Column('state', sa.String(24), nullable=False), sa.Column('scan_state', sa.String(24), nullable=False), sa.Column('deleted_at', sa.DateTime(timezone=True)))
    op.create_table('ai_generation_runs', sa.Column('id', sa.String(24), primary_key=True), sa.Column('created_at', sa.DateTime(timezone=True), nullable=False), sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False), sa.Column('center_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=False), sa.Column('child_id', sa.String(24), sa.ForeignKey('children.id', ondelete='RESTRICT'), nullable=False), sa.Column('actor_id', sa.String(24), sa.ForeignKey('users.id', ondelete='RESTRICT'), nullable=False), sa.Column('purpose', sa.String(80), nullable=False), sa.Column('provider', sa.String(24), nullable=False), sa.Column('model', sa.String(120), nullable=False), sa.Column('contract_version', sa.String(40), nullable=False), sa.Column('status', sa.String(32), nullable=False), sa.Column('manifest', JSON, nullable=False), sa.Column('prompt_hash', sa.String(64), nullable=False), sa.Column('output_hash', sa.String(64)), sa.Column('draft_id', sa.String(24), sa.ForeignKey('ai_drafts.id', ondelete='RESTRICT'), nullable=True), sa.Column('error_code', sa.String(80)))
    for table, fields in [('consent_events', ('center_id', 'child_id')), ('media_assets', ('center_id', 'child_id', 'state')), ('ai_generation_runs', ('center_id', 'child_id', 'status'))]:
        for field in fields:
            op.create_index(f'ix_{table}_{field}', table, [field])
    if op.get_bind().dialect.name == 'postgresql':
        op.execute("CREATE FUNCTION ns_immutable_consent() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'Consent history is append only'; END $$")
        op.execute('CREATE TRIGGER consent_history_immutable BEFORE UPDATE OR DELETE ON consent_events FOR EACH ROW EXECUTE FUNCTION ns_immutable_consent()')

def downgrade():
    raise RuntimeError('Data foundation history must be preserved; roll back to a schema-compatible application build')
