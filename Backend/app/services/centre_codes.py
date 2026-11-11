"""Atomic city sequence allocation across workers and database backends."""
import re
from .. import models
from ..errors import AppError

def assign_code(db,profile):
    if profile.centre_code:return profile.centre_code
    letters=re.sub('[^A-Z]','',(profile.city or '').upper())
    city=letters[:3] if len(letters)>=3 else 'GEN'
    if db.bind.dialect.name=='postgresql':
        from sqlalchemy.dialects.postgresql import insert
    else:
        from sqlalchemy.dialects.sqlite import insert
    statement=insert(models.CentreCodeSequence).values(city_code=city,value=1)
    value=db.execute(statement.on_conflict_do_update(index_elements=['city_code'],set_={'value':models.CentreCodeSequence.value+1}).returning(models.CentreCodeSequence.value)).scalar_one()
    if value>9999:raise AppError(409,'CENTRE_CODE_EXHAUSTED','This city code needs an expanded numbering range')
    profile.centre_code=f'NVS-{city}-{value:04d}'
    return profile.centre_code
