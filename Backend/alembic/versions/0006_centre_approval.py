"""Centre approval, city codes and self-service password enrolment.

Existing centres stay active. Existing users retain their current sign-in flow.
"""
from alembic import op
import sqlalchemy as sa
import re

revision='0006_centre_approval'
down_revision='0005_spec_fixes'
branch_labels=None
depends_on=None

def upgrade():
    bind=op.get_bind()
    op.add_column('users',sa.Column('must_change_password',sa.Boolean(),nullable=False,server_default=sa.false()))
    op.add_column('center_profiles',sa.Column('centre_code',sa.String(20),nullable=True))
    op.add_column('center_profiles',sa.Column('status',sa.String(16),nullable=False,server_default='pending'))
    op.add_column('center_profiles',sa.Column('status_reason',sa.Text(),nullable=True))
    op.add_column('center_profiles',sa.Column('reviewed_by',sa.String(24),nullable=True))
    op.add_column('center_profiles',sa.Column('reviewed_at',sa.DateTime(timezone=True),nullable=True))
    op.add_column('center_profiles',sa.Column('registration_number',sa.String(80),nullable=True))
    op.add_column('center_profiles',sa.Column('registration_doc_url',sa.Text(),nullable=True))
    with op.batch_alter_table('center_profiles') as batch:
        batch.create_unique_constraint('uq_centre_code',['centre_code'])
        batch.create_check_constraint('ck_centre_status',"status IN ('pending','active','suspended','rejected')")
        batch.create_foreign_key('fk_centre_reviewer','users',['reviewed_by'],['id'],ondelete='SET NULL')
    op.create_table('centre_code_sequences',sa.Column('city_code',sa.String(3),primary_key=True),sa.Column('value',sa.Integer(),nullable=False))
    op.create_table('invitations',
        sa.Column('token_hash',sa.String(64),primary_key=True),
        sa.Column('user_id',sa.String(24),sa.ForeignKey('users.id',ondelete='CASCADE'),nullable=False),
        sa.Column('expires_at',sa.DateTime(timezone=True),nullable=False),
        sa.Column('used_at',sa.DateTime(timezone=True),nullable=True),
        sa.Column('created_by',sa.String(24),sa.ForeignKey('users.id',ondelete='SET NULL'),nullable=True),
        sa.Column('created_at',sa.DateTime(timezone=True),nullable=False))
    op.create_index('ix_invitations_user_id','invitations',['user_id'])
    profiles=sa.Table('center_profiles',sa.MetaData(),autoload_with=bind)
    sequence=sa.Table('centre_code_sequences',sa.MetaData(),autoload_with=bind)
    counts={}
    for row in bind.execute(sa.select(profiles.c.user_id,profiles.c.city).order_by(profiles.c.created_at,profiles.c.user_id)):
        letters=re.sub('[^A-Z]','',(row.city or '').upper())
        city=letters[:3] if len(letters)>=3 else 'GEN'
        counts[city]=counts.get(city,0)+1
        if counts[city]>9999:raise RuntimeError('Expand the centre city-code range before migration')
        bind.execute(profiles.update().where(profiles.c.user_id==row.user_id).values(status='active',centre_code=f'NVS-{city}-{counts[city]:04d}'))
    for city,value in counts.items():bind.execute(sequence.insert().values(city_code=city,value=value))

def downgrade():
    op.drop_table('invitations')
    op.drop_table('centre_code_sequences')
    with op.batch_alter_table('center_profiles') as batch:
        batch.drop_constraint('fk_centre_reviewer',type_='foreignkey')
        batch.drop_constraint('uq_centre_code',type_='unique')
        batch.drop_constraint('ck_centre_status',type_='check')
        for name in ('centre_code','status','status_reason','reviewed_by','reviewed_at','registration_number','registration_doc_url'):batch.drop_column(name)
    op.drop_column('users','must_change_password')
