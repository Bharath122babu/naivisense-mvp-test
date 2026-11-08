from datetime import datetime,timezone
from zoneinfo import ZoneInfo
from .. import models

def center_zone(db,center_id):
    profile=db.get(models.CenterProfile,center_id)
    return ZoneInfo(profile.timezone if profile else 'Asia/Kolkata')

def aware(value):return value if value.tzinfo else value.replace(tzinfo=timezone.utc)

def today(db,center_id):return datetime.now(timezone.utc).astimezone(center_zone(db,center_id)).date()

def booking_start(db,user,data):
    from ..errors import AppError
    from ..validation import parse_dt
    from ..tenancy import center_id_for
    local=data.get('scheduled_local')
    if not local:
        if not data.get('scheduled_at'):raise AppError(422,'VALIDATION_ERROR','Choose an appointment date and time.')
        return parse_dt(data['scheduled_at'],'scheduled_at')
    if data.get('scheduled_at'):raise AppError(422,'VALIDATION_ERROR','Provide either centre-local time or a UTC instant, not both.')
    try:
        value=datetime.fromisoformat(local)
        if value.tzinfo is not None:raise ValueError()
    except (ValueError,TypeError):raise AppError(422,'VALIDATION_ERROR','Choose a valid centre-local date and time.')
    zone=center_zone(db,center_id_for(user))
    candidates={value.replace(tzinfo=zone,fold=fold).astimezone(timezone.utc) for fold in (0,1)
        if value.replace(tzinfo=zone,fold=fold).astimezone(timezone.utc).astimezone(zone).replace(tzinfo=None)==value}
    if len(candidates)!=1:
        raise AppError(422,'AMBIGUOUS_LOCAL_TIME','This centre-local time is missing or ambiguous because of daylight saving. Choose another time.')
    return candidates.pop()
