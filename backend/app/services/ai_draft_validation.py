"""Task-specific output contracts for summary drafts, separate from published plans."""
from pydantic import BaseModel,Field,ConfigDict,ValidationError
from ..errors import AppError

class DraftBase(BaseModel):
    model_config=ConfigDict(extra='forbid')
    safety_notes:list[str]=Field(min_length=1,max_length=20)
    uncertainties:list[str]=Field(max_length=20)

class TherapyDraft(DraftBase):
    goals:list[str]=Field(min_length=1,max_length=20)
    interventions:list[str]=Field(min_length=1,max_length=20)
    review_criteria:list[str]=Field(min_length=1,max_length=20)

class HomeDraft(DraftBase):
    activities:list[str]=Field(min_length=1,max_length=20)
    routine:list[str]=Field(min_length=1,max_length=20)

class DietDraft(DraftBase):
    summary:str=Field(min_length=1,max_length=6000)
    caregiver_guidance:list[str]=Field(min_length=1,max_length=20)

class ActivitiesDraft(DraftBase):
    activities:list[str]=Field(min_length=1,max_length=20)

class InsightsDraft(DraftBase):
    observations:list[str]=Field(min_length=1,max_length=20)
    review_questions:list[str]=Field(min_length=1,max_length=20)

SCHEMAS={'therapy_plan':TherapyDraft,'home_plan_summary':HomeDraft,'diet_summary':DietDraft,'reinforcement_activities':ActivitiesDraft,'insights':InsightsDraft}

def validate(kind,value):
    import json
    schema=SCHEMAS.get(kind)
    if not schema:return value
    try:
        result=schema.model_validate(value).model_dump()
        if len(json.dumps(result))>50000 or any(len(x)>6000 for v in result.values() if isinstance(v,list) for x in v):raise ValueError('oversized output')
        return result
    except (ValidationError,ValueError,TypeError):raise AppError(502,'AI_INVALID_DRAFT','AI returned an incomplete draft. Please retry; no draft was saved.',retryable=True)

def instruction(kind):
    import json
    return '\nReturn JSON matching this schema exactly; all fields are required: '+json.dumps(SCHEMAS[kind].model_json_schema())
