"""Protect scalar and structured current references from delayed cleanup."""
from sqlalchemy import Text
from .. import models


def structured_reference_exists(db,url):
    # These are current authoritative JSON documents. Audit/operation/job bodies
    # are deliberately excluded: copying a URL into telemetry is not ownership.
    for cls,fields in (
        (models.Child,('documents','medical','consent_record','home_context','nutrition_profile')),
        (models.HomePlan,('tasks','caregiver_instructions','general_guidelines','safety')),
        (models.DietPlan,('meals','caregiver_instructions','general_guidelines','safety')),
        (models.AiDraft,('structured_content',)),
    ):
        for field in fields:
            if db.query(cls.id).filter(getattr(cls,field).cast(Text).contains(url,autoescape=True)).first():return True
    return False
