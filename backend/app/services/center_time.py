from datetime import datetime,timezone
from zoneinfo import ZoneInfo
from .. import models

def center_zone(db,center_id):
    profile=db.get(models.CenterProfile,center_id)
    return ZoneInfo(profile.timezone if profile else 'Asia/Kolkata')

def aware(value):return value if value.tzinfo else value.replace(tzinfo=timezone.utc)

def today(db,center_id):return datetime.now(timezone.utc).astimezone(center_zone(db,center_id)).date()
