"""Centre configuration, recurring logs and bounded assessment snapshots."""
from alembic import op
import sqlalchemy as sa
import json,secrets,re
from datetime import timezone
from zoneinfo import ZoneInfo
def ensure_phone(value):
    # Frozen normalization rules: do not import mutable runtime validation.
    value=re.sub(r'[\s()\-]','',value)
    if re.fullmatch(r'[6-9][0-9]{9}',value):value='+91'+value
    elif re.fullmatch(r'91[6-9][0-9]{9}',value):value='+'+value
    if not re.fullmatch(r'\+[1-9][0-9]{9,14}',value):raise ValueError('Invalid legacy phone')
    return value

revision='0005_spec_fixes'
down_revision='0004_reliability'
branch_labels=None
depends_on=None

def upgrade():
    bind=op.get_bind()
    # Fail safely on incompatible legacy phones/collisions. Print IDs only.
    users=sa.Table('users',sa.MetaData(),autoload_with=bind)
    normalized={};seen={}
    for row in bind.execute(sa.select(users.c.id,users.c.phone)).mappings():
        try:phone=ensure_phone(row['phone'])
        except Exception:raise RuntimeError('Review invalid legacy phone for user '+row['id']) from None
        if phone in seen:raise RuntimeError('Phone collision between users '+seen[phone]+' and '+row['id'])
        seen[phone]=row['id'];normalized[row['id']]=phone
    # Temporary unique values allow swaps safely; transaction rolls back on failure.
    for uid in normalized:bind.execute(users.update().where(users.c.id==uid).values(phone='m'+secrets.token_hex(9)))
    for uid,phone in normalized.items():bind.execute(users.update().where(users.c.id==uid).values(phone=phone))
    with op.batch_alter_table('center_profiles') as batch:
        batch.alter_column('latitude',existing_type=sa.Float(),nullable=True)
        batch.alter_column('longitude',existing_type=sa.Float(),nullable=True)
    op.add_column('center_profiles',sa.Column('address',sa.Text(),nullable=True))
    op.add_column('center_profiles',sa.Column('city',sa.String(80),nullable=True))
    op.add_column('center_profiles',sa.Column('contact_phone',sa.String(20),nullable=True))
    op.add_column('center_profiles',sa.Column('contact_email',sa.String(254),nullable=True))
    op.add_column('center_profiles',sa.Column('timezone',sa.String(64),server_default='Asia/Kolkata',nullable=False))
    op.add_column('center_profiles',sa.Column('geofence_m',sa.Integer(),server_default='500',nullable=False))
    centres=sa.Table('center_profiles',sa.MetaData(),autoload_with=bind)
    zones={row.user_id:ZoneInfo(row.timezone) for row in bind.execute(sa.select(centres.c.user_id,centres.c.timezone))}
    verifications=sa.Table('verifications',sa.MetaData(),autoload_with=bind)
    op.add_column('home_task_logs',sa.Column('log_date',sa.Date(),nullable=True))
    op.add_column('meal_logs',sa.Column('log_date',sa.Date(),nullable=True))
    for table,plan,item,kind,constraint in [('home_task_logs','home_plan_id','task_id','home','uq_home_task_day'),('meal_logs','diet_plan_id','meal_id','diet','uq_meal_day')]:
        logs=sa.Table(table,sa.MetaData(),autoload_with=bind);unique=set()
        for row in bind.execute(sa.select(logs).order_by(logs.c.logged_at,logs.c.id)).mappings():
            stamp=row['logged_at'];stamp=stamp if stamp.tzinfo else stamp.replace(tzinfo=timezone.utc)
            day=stamp.astimezone(zones.get(row['center_id'],ZoneInfo('Asia/Kolkata'))).date()
            key=(row[plan],row[item],row['child_id'],day)
            if key in unique:
                bind.execute(verifications.delete().where(verifications.c.log_id==row['id'],verifications.c.log_type==kind))
                bind.execute(logs.delete().where(logs.c.id==row['id']))
            else:
                unique.add(key);bind.execute(logs.update().where(logs.c.id==row['id']).values(log_date=day))
        with op.batch_alter_table(table) as batch:
            batch.alter_column('log_date',existing_type=sa.Date(),nullable=False)
            batch.create_unique_constraint(constraint,[plan,item,'child_id','log_date'])
    assessments=sa.Table('assessments',sa.MetaData(),autoload_with=bind)
    for row in bind.execute(sa.select(assessments.c.id,assessments.c.previous)).mappings():
        previous=row['previous']
        if isinstance(previous,str):previous=json.loads(previous)
        if isinstance(previous,dict):bind.execute(assessments.update().where(assessments.c.id==row['id']).values(previous={k:v for k,v in previous.items() if k not in {'previous','domain_data'}}))
    drafts=sa.Table('ai_drafts',sa.MetaData(),autoload_with=bind)
    for kind,table in [('home_plan','home_plans'),('diet_plan','diet_plans')]:
        plans=sa.Table(table,sa.MetaData(),autoload_with=bind)
        bind.execute(drafts.update().where(drafts.c.type==kind,drafts.c.status=='approved',~drafts.c.id.in_(sa.select(plans.c.draft_id).where(plans.c.draft_id.is_not(None)))).values(status='pending',approved_by=None,approved_at=None))
    profiles=sa.Table('therapist_profiles',sa.MetaData(),autoload_with=bind)
    timings=sa.Table('session_timings',sa.MetaData(),autoload_with=bind)
    from datetime import datetime
    for profile in bind.execute(sa.select(profiles)).mappings():
        slots=profile['available_slots'] or []
        if isinstance(slots,str):slots=json.loads(slots)
        for slot in slots:
            if not isinstance(slot,dict) or not all(k in slot for k in ('day','from_time','to_time')):continue
            match=[timings.c.therapist_id==profile['user_id'],timings.c.day==slot['day'],timings.c.from_time==slot['from_time'],timings.c.to_time==slot['to_time']]
            if not bind.execute(sa.select(timings.c.id).where(*match)).first():
                now=datetime.now(timezone.utc)
                bind.execute(timings.insert().values(id=secrets.token_hex(12),center_id=profile['center_id'],therapist_id=profile['user_id'],day=slot['day'],from_time=slot['from_time'],to_time=slot['to_time'],mode=slot.get('mode','offline'),capacity=1,created_at=now,updated_at=now))

def downgrade():
    for table,constraint in [('home_task_logs','uq_home_task_day'),('meal_logs','uq_meal_day')]:
        with op.batch_alter_table(table) as batch:
            batch.drop_constraint(constraint,type_='unique');batch.drop_column('log_date')
    with op.batch_alter_table('center_profiles') as batch:
        for name in ('address','city','contact_phone','contact_email','timezone','geofence_m'):batch.drop_column(name)
    # Historical snapshot trimming and duplicate cleanup are irreversible.
