"""Explicit write contracts. Clinical free text remains bounded, not truncated."""
from typing import Annotated, Literal
from pydantic import BaseModel, ConfigDict, Field, StrictBool, StrictInt

Text = Annotated[str, Field(max_length=10000)]
Identifier = Annotated[str, Field(min_length=24, max_length=24, pattern=r'^[a-f0-9]+$')]
Score = Annotated[StrictInt, Field(ge=0, le=10)]
Therapy = Literal['speech','ot','behavior','special_ed','physical','social_skills','sensory_integration','aba']

class WriteContract(BaseModel):
    model_config = ConfigDict(extra='forbid')
    expected_edit_version: Annotated[str,Field(max_length=80)]|None=None

class Schedule(WriteContract):
    enrollment_mode: Literal['online','offline']
    days: Annotated[list[Annotated[StrictInt, Field(ge=0,le=6)]], Field(max_length=7)]
    from_time: Annotated[str, Field(pattern=r'^(?:[01]\d|2[0-3]):[0-5]\d$')]
    to_time: Annotated[str, Field(pattern=r'^(?:[01]\d|2[0-3]):[0-5]\d$')]

class Assignment(WriteContract):
    therapist_id: Identifier
    therapy_type: Therapy
    schedule: Annotated[list[Schedule], Field(min_length=1,max_length=30)]

Strings = Annotated[list[Annotated[str, Field(max_length=1000)]], Field(max_length=100)]

class ChildCreate(WriteContract):
    name: Annotated[str, Field(min_length=1,max_length=100)]
    nickname: Annotated[str, Field(max_length=120)] | None = None
    dob: Annotated[str, Field(max_length=80)]
    gender: Literal['boy','girl','other']
    severity: Literal['mild','moderate','severe']
    diagnosis: Strings
    therapy_targets: Strings
    primary_concerns: Strings = []
    parent_id: Identifier
    parent_email: Annotated[str, Field(max_length=254)] | None = None
    photo_url: Annotated[str, Field(max_length=2000)] | None = None
    therapists: Annotated[list[Assignment], Field(min_length=1,max_length=30)]
    medical: dict = {}
    emergency_contact: dict = {}
    documents: Annotated[list, Field(max_length=100)] = []
    home_context: dict = {}
    goals: dict = {}
    consent_record: dict = {}
    functional_baseline: dict = {}
    nutrition_profile: dict = {}
    previous_therapy: dict = {}

class StaffEnrollment(WriteContract):
    name: Annotated[str, Field(min_length=2,max_length=100)]
    phone: Annotated[str, Field(max_length=20)]
    email: Annotated[str, Field(max_length=254)] | None = None
    password: Annotated[str, Field(min_length=8,max_length=128)] | None = None
    role: Annotated[str, Field(max_length=40)] | None = None
    qualification: Annotated[str, Field(max_length=255)] | None = None
    certifications: Strings = []
    years_experience: Annotated[StrictInt, Field(ge=0,le=80)] = 0
    workplace_type: Annotated[str, Field(max_length=32)] = 'clinic'
    organization_name: Annotated[str, Field(max_length=255)] | None = None
    license_number: Annotated[str, Field(max_length=128)] | None = None
    age_groups: Strings = []
    conditions_handled: Strings = []
    therapy_methods: Strings = []
    session_modes: Annotated[list[Literal['online','offline']], Field(max_length=2)] = []
    session_duration: Annotated[StrictInt, Field(ge=15,le=240)] = 45
    identity_proof_type: Annotated[str, Field(max_length=32)] | None = None
    available_days: Annotated[list[Annotated[StrictInt, Field(ge=0,le=6)]], Field(max_length=7)] = []
    available_slots: Annotated[list[dict], Field(max_length=50)] = []
    dob: Annotated[str, Field(max_length=80)] | None = None
    gender: Literal['male','female','other'] | None = None

class SessionCreate(WriteContract):
    override_availability: StrictBool = False
    child_id: Identifier
    therapist_id: Identifier | None = None
    scheduled_at: Annotated[str, Field(max_length=80)] | None = None
    scheduled_local: Annotated[str, Field(max_length=80)] | None = None
    duration_min: Annotated[StrictInt, Field(ge=15, le=240)] = 45
    type: Therapy
    mode: Literal['online','offline'] = 'offline'
    offline_location: Annotated[str, Field(max_length=2000)] | None = None

class SessionUpdate(WriteContract):
    override_availability: StrictBool = False
    scheduled_at: Annotated[str, Field(max_length=80)] | None = None
    scheduled_local: Annotated[str, Field(max_length=80)] | None = None
    duration_min: Annotated[StrictInt, Field(ge=15, le=240)] | None = None
    type: Therapy | None = None
    mode: Literal['online','offline'] | None = None
    offline_location: Annotated[str, Field(max_length=2000)] | None = None

class SessionNotes(WriteContract):
    expected_draft_version: Annotated[str, Field(max_length=80)] | None = None
    publish_to_parent: StrictBool = True
    mood: Annotated[str, Field(max_length=80)] | None = None
    attention_score: Score | None = None
    communication_score: Score | None = None
    motor_score: Score | None = None
    behavior_score: Score | None = None
    activities: Annotated[list[Annotated[str, Field(max_length=1000)]], Field(max_length=100)] | None = None
    what_worked: Text | None = None
    what_didnt_work: Text | None = None
    homework: Text | None = None
    observations: Text | None = None
    progress_log: Text | None = None
    tantrums_observed: Text | None = None
    resolution_notes: Text | None = None
    follow_up_required: StrictBool | None = None
    notes: Text | None = None
    # Accepted for compatibility; the server always supplies the actual date.
    submitted_at: Annotated[str, Field(max_length=80)] | None = None

class PaymentCreate(WriteContract):
    parent_id: Identifier | None = None
    child_id: Identifier | None = None
    session_id: Identifier | None = None
    amount_paise: Annotated[StrictInt, Field(ge=1, le=100000000)]
    type: Annotated[str, Field(max_length=32)] = 'other'
    currency: Annotated[str, Field(min_length=3,max_length=3,pattern=r'^[A-Za-z]{3}$')] = 'INR'
    status: Literal['pending','paid','failed','refunded'] = 'pending'
    notes: Annotated[str, Field(max_length=5000)] | None = None
    razorpay_order_id: Annotated[str, Field(max_length=120)] | None = None
    razorpay_payment_id: Annotated[str, Field(max_length=120)] | None = None
    paid_at: Annotated[str, Field(max_length=80)] | None = None

class CentreUpdate(WriteContract):
    registration_number: Annotated[str, Field(max_length=80)] | None = None
    center_name: Annotated[str, Field(min_length=2,max_length=160)] | None = None
    address: Annotated[str, Field(max_length=5000)] | None = None
    city: Annotated[str, Field(max_length=80)] | None = None
    contact_phone: Annotated[str, Field(max_length=20)] | None = None
    contact_email: Annotated[str, Field(max_length=254)] | None = None
    timezone: Annotated[str, Field(min_length=1,max_length=64)] | None = None
    geofence_m: Annotated[StrictInt, Field(ge=100,le=5000)] | None = None
    latitude: Annotated[float, Field(ge=-90,le=90,allow_inf_nan=False)] | None = None
    longitude: Annotated[float, Field(ge=-180,le=180,allow_inf_nan=False)] | None = None
