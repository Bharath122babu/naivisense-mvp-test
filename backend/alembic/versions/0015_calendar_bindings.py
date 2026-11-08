"""Pin Google event identity independently from the appointment lifecycle."""
from alembic import op
import sqlalchemy as sa
revision='0015_calendar_bindings'
down_revision='0014_chat_provenance'
branch_labels=None
depends_on=None

def base():
    return [sa.Column('id',sa.String(24),primary_key=True),sa.Column('created_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('updated_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('center_id',sa.String(24),sa.ForeignKey('users.id',ondelete='RESTRICT'),nullable=False)]

def upgrade():
    op.create_table('calendar_connections',*base(),
        sa.Column('subject',sa.String(255),nullable=False),sa.Column('email',sa.String(254)),
        sa.Column('calendar_id',sa.String(255),nullable=False),sa.Column('token_encrypted',sa.Text()),
        sa.Column('state',sa.String(32),nullable=False),sa.Column('sync_offline',sa.Boolean(),nullable=False),
        sa.Column('last_success_at',sa.DateTime(timezone=True)),sa.Column('error_code',sa.String(80)))
    op.create_index('ix_calendar_connections_center_id','calendar_connections',['center_id'])
    op.create_table('calendar_bindings',*base(),
        sa.Column('session_id',sa.String(24),sa.ForeignKey('sessions.id',ondelete='RESTRICT'),nullable=False),
        sa.Column('connection_id',sa.String(24),sa.ForeignKey('calendar_connections.id',ondelete='RESTRICT'),nullable=False),
        sa.Column('event_id',sa.String(255),nullable=False),sa.Column('state',sa.String(32),nullable=False),
        sa.Column('meet_state',sa.String(32),nullable=False),sa.Column('applied_version',sa.Integer(),nullable=False),
        sa.Column('etag',sa.String(255)),sa.Column('last_success_at',sa.DateTime(timezone=True)),sa.Column('error_code',sa.String(80)),
        sa.UniqueConstraint('session_id','connection_id',name='uq_calendar_session_connection'))
    for field in ('center_id','session_id','connection_id'):
        op.create_index('ix_calendar_bindings_'+field,'calendar_bindings',[field])

def downgrade():
    # Export external-event ownership/recovery records before an explicit downgrade.
    op.drop_table('calendar_bindings')
    op.drop_table('calendar_connections')
