from __future__ import annotations
from datetime import datetime, timezone, date
from sqlalchemy import String, Integer, Float, Boolean, DateTime, Date, ForeignKey, Text, JSON, UniqueConstraint, Index, CheckConstraint, text
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column
from .db import Base
import secrets

def new_id() -> str:
    return secrets.token_hex(12)

JSONType = JSON().with_variant(JSONB(), "postgresql")

def utcnow(): return datetime.now(timezone.utc)

class IdTsMixin:
    id: Mapped[str] = mapped_column(String(24), primary_key=True, default=new_id)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False)

class User(Base, IdTsMixin):
    __tablename__="users"
    role: Mapped[str]=mapped_column(String(40), index=True)
    phone: Mapped[str]=mapped_column(String(20), unique=True, index=True)
    email: Mapped[str|None]=mapped_column(String(254), unique=True, nullable=True)
    password_hash: Mapped[str]=mapped_column(Text)
    name: Mapped[str]=mapped_column(String(100))
    photo_url: Mapped[str|None]=mapped_column(Text, nullable=True)
    is_verified: Mapped[bool]=mapped_column(Boolean, default=False)
    must_change_password: Mapped[bool]=mapped_column(Boolean, default=False, nullable=False)
    center_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="SET NULL"), index=True, nullable=True)
    deleted_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True, index=True)
    deleted_by: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="SET NULL"), nullable=True)

class PasswordReset(Base):
    __tablename__="password_resets"
    token_hash: Mapped[str]=mapped_column(String(64), primary_key=True)
    user_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    expires_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), nullable=False)
    used_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

class Invitation(Base):
    __tablename__='invitations'
    token_hash: Mapped[str]=mapped_column(String(64), primary_key=True)
    user_id: Mapped[str]=mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), index=True)
    expires_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), nullable=False)
    used_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    created_by: Mapped[str|None]=mapped_column(String(24), ForeignKey('users.id', ondelete='SET NULL'), nullable=True)
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

class CentreJoinRequest(Base, IdTsMixin):
    __tablename__='centre_join_requests'
    __table_args__=(
        CheckConstraint("status IN ('pending','approved','rejected')",name='ck_join_status'),
        CheckConstraint("requested_role IN ('parent','clinician')",name='ck_join_role'),
        Index('ix_join_queue','center_id','status','created_at'),
        Index('uq_join_pending_phone','center_id','phone',unique=True,
              sqlite_where=text("status='pending'"),postgresql_where=text("status='pending'")),)
    center_id: Mapped[str]=mapped_column(String(24),ForeignKey('users.id',ondelete='CASCADE'))
    name: Mapped[str]=mapped_column(String(100))
    phone: Mapped[str]=mapped_column(String(20))
    email: Mapped[str|None]=mapped_column(String(254),nullable=True)
    requested_role: Mapped[str]=mapped_column(String(16))
    status: Mapped[str]=mapped_column(String(16),default='pending')
    receipt_hash: Mapped[str]=mapped_column(String(64),unique=True)
    expires_at: Mapped[datetime]=mapped_column(DateTime(timezone=True))
    reviewed_by: Mapped[str|None]=mapped_column(String(24),nullable=True)
    reviewed_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True),nullable=True)
    user_id: Mapped[str|None]=mapped_column(String(24),ForeignKey('users.id',ondelete='SET NULL'),nullable=True)

class CentreCodeSequence(Base):
    __tablename__='centre_code_sequences'
    city_code: Mapped[str]=mapped_column(String(3), primary_key=True)
    value: Mapped[int]=mapped_column(Integer, nullable=False)

class EmailVerification(Base):
    __tablename__="email_verifications"
    token_hash: Mapped[str]=mapped_column(String(64), primary_key=True)
    user_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    expires_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), nullable=False)
    used_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

class RateBucket(Base):
    __tablename__="rate_buckets"
    key: Mapped[str]=mapped_column(String(64), primary_key=True)
    window: Mapped[int]=mapped_column(Integer, primary_key=True)
    count: Mapped[int]=mapped_column(Integer, nullable=False, default=1)

class ResourceRevision(Base):
    """Invalidation versions, committed atomically with business writes."""
    __tablename__='resource_revisions'
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), primary_key=True)
    child_id: Mapped[str]=mapped_column(String(24), primary_key=True, default='')
    resource: Mapped[str]=mapped_column(String(32), primary_key=True)
    revision: Mapped[int]=mapped_column(Integer, nullable=False, default=1)

class AuditEvent(Base, IdTsMixin):
    __tablename__="audit_events"
    actor_id: Mapped[str|None]=mapped_column(String(24), nullable=True, index=True)
    center_id: Mapped[str|None]=mapped_column(String(24), nullable=True, index=True)
    action: Mapped[str]=mapped_column(String(80), index=True)
    target_id: Mapped[str|None]=mapped_column(String(24), nullable=True)
    details: Mapped[dict]=mapped_column(JSONType, default=dict)

class ClinicalRevision(Base, IdTsMixin):
    __tablename__='clinical_revisions'
    __table_args__=(Index('ix_clinical_revision_record','center_id','resource','resource_id','created_at'),)
    center_id: Mapped[str]=mapped_column(String(24))
    child_id: Mapped[str|None]=mapped_column(String(24),nullable=True)
    actor_id: Mapped[str|None]=mapped_column(String(24),nullable=True)
    resource: Mapped[str]=mapped_column(String(40))
    resource_id: Mapped[str]=mapped_column(String(24))
    operation: Mapped[str]=mapped_column(String(12))
    changed_fields: Mapped[list]=mapped_column(JSONType,default=list)
    snapshot_encrypted: Mapped[str]=mapped_column(Text)

class CenterProfile(Base):
    __tablename__="center_profiles"
    __table_args__=(CheckConstraint("status IN ('pending','active','suspended','rejected')",name='ck_centre_status'),)
    user_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    center_name: Mapped[str]=mapped_column(String(160))
    latitude: Mapped[float|None]=mapped_column(Float, nullable=True)
    longitude: Mapped[float|None]=mapped_column(Float, nullable=True)
    address: Mapped[str|None]=mapped_column(Text, nullable=True)
    city: Mapped[str|None]=mapped_column(String(80), nullable=True)
    contact_phone: Mapped[str|None]=mapped_column(String(20), nullable=True)
    contact_email: Mapped[str|None]=mapped_column(String(254), nullable=True)
    timezone: Mapped[str]=mapped_column(String(64), default='Asia/Kolkata')
    geofence_m: Mapped[int]=mapped_column(Integer, default=500)
    centre_code: Mapped[str|None]=mapped_column(String(20), unique=True, nullable=True)
    status: Mapped[str]=mapped_column(String(16), default='pending', nullable=False)
    status_reason: Mapped[str|None]=mapped_column(Text, nullable=True)
    reviewed_by: Mapped[str|None]=mapped_column(String(24), ForeignKey('users.id', ondelete='SET NULL'), nullable=True)
    reviewed_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    registration_number: Mapped[str|None]=mapped_column(String(80), nullable=True)
    registration_doc_url: Mapped[str|None]=mapped_column(Text, nullable=True)
    smtp_host: Mapped[str|None]=mapped_column(String(255), nullable=True)
    smtp_port: Mapped[int]=mapped_column(Integer, default=587)
    smtp_secure: Mapped[bool]=mapped_column(Boolean, default=False)
    smtp_user: Mapped[str|None]=mapped_column(String(254), nullable=True)
    smtp_password_encrypted: Mapped[str|None]=mapped_column(Text, nullable=True)
    google_email: Mapped[str|None]=mapped_column(String(254), nullable=True)
    google_refresh_token_encrypted: Mapped[str|None]=mapped_column(Text, nullable=True)
    google_connected_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)

class TherapistProfile(Base):
    __tablename__="therapist_profiles"
    user_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    dob: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    gender: Mapped[str|None]=mapped_column(String(20), nullable=True)
    qualification: Mapped[str]=mapped_column(String(255), default="")
    certifications: Mapped[list]=mapped_column(JSONType, default=list)
    years_experience: Mapped[int]=mapped_column(Integer, default=0)
    workplace_type: Mapped[str]=mapped_column(String(32), default="clinic")
    organization_name: Mapped[str|None]=mapped_column(String(255), nullable=True)
    license_number: Mapped[str|None]=mapped_column(String(128), nullable=True)
    age_groups: Mapped[list]=mapped_column(JSONType, default=list)
    conditions_handled: Mapped[list]=mapped_column(JSONType, default=list)
    therapy_methods: Mapped[list]=mapped_column(JSONType, default=list)
    session_modes: Mapped[list]=mapped_column(JSONType, default=list)
    session_duration: Mapped[int]=mapped_column(Integer, default=45)
    degree_certificate_url: Mapped[str|None]=mapped_column(Text, nullable=True)
    identity_proof_url: Mapped[str|None]=mapped_column(Text, nullable=True)
    identity_proof_type: Mapped[str|None]=mapped_column(String(32), nullable=True)
    mail_smtp_email: Mapped[str|None]=mapped_column(String(254), nullable=True)
    mail_password_encrypted: Mapped[str|None]=mapped_column(Text, nullable=True)
    mail_provider: Mapped[str|None]=mapped_column(String(20), nullable=True)
    available_slots: Mapped[list]=mapped_column(JSONType, default=list)
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)

class ParentProfile(Base):
    __tablename__="parent_profiles"
    user_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)

class Child(Base, IdTsMixin):
    __tablename__="children"
    name: Mapped[str]=mapped_column(String(120))
    nickname: Mapped[str|None]=mapped_column(String(120), nullable=True)
    dob: Mapped[datetime]=mapped_column(DateTime(timezone=True))
    birth_date: Mapped[date|None]=mapped_column(Date,nullable=True)
    intake_schema_versions: Mapped[dict]=mapped_column(JSONType,default=dict,server_default='{}')
    gender: Mapped[str]=mapped_column(String(16))
    photo_url: Mapped[str|None]=mapped_column(Text, nullable=True)
    diagnosis: Mapped[list]=mapped_column(JSONType, default=list)
    severity: Mapped[str|None]=mapped_column(String(20), nullable=True)
    primary_concerns: Mapped[list]=mapped_column(JSONType, default=list)
    therapy_targets: Mapped[list]=mapped_column(JSONType, default=list)
    parent_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"), index=True)
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"), index=True)
    medical: Mapped[dict]=mapped_column(JSONType, default=dict)
    emergency_contact: Mapped[dict]=mapped_column(JSONType, default=dict)
    documents: Mapped[list]=mapped_column(JSONType, default=list)
    home_context: Mapped[dict]=mapped_column(JSONType, default=dict)
    goals_context: Mapped[dict]=mapped_column(JSONType, default=dict)
    parent_email: Mapped[str|None]=mapped_column(String(254), nullable=True)
    consent_record: Mapped[dict]=mapped_column(JSONType, default=dict)
    functional_baseline: Mapped[dict]=mapped_column(JSONType, default=dict)
    nutrition_profile: Mapped[dict]=mapped_column(JSONType, default=dict)
    previous_therapy: Mapped[dict]=mapped_column(JSONType, default=dict)
    deleted_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True, index=True)
    deleted_by: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="SET NULL"), nullable=True)

class ChildTherapist(Base, IdTsMixin):
    __tablename__="child_therapists"
    __table_args__=(UniqueConstraint("child_id","therapist_id","therapy_type",name="uq_child_therapist_type"),)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    therapist_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    therapy_type: Mapped[str]=mapped_column(String(40))
    schedule: Mapped[list]=mapped_column(JSONType, default=list)

class Session(Base, IdTsMixin):
    __tablename__="sessions"
    __table_args__=(Index("ix_sessions_follow_up_queue","center_id","follow_up_status","follow_up_owner","follow_up_due"),)
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    therapist_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"), index=True)
    scheduled_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), index=True)
    end_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), index=True)
    type: Mapped[str]=mapped_column(String(40))
    mode: Mapped[str]=mapped_column(String(16), default="offline")
    duration_min: Mapped[int]=mapped_column(Integer, default=45)
    status: Mapped[str]=mapped_column(String(20), default="scheduled", index=True)
    meeting_link: Mapped[str|None]=mapped_column(Text, nullable=True)
    calendar_event_id: Mapped[str|None]=mapped_column(String(255), nullable=True)
    calendar_provider: Mapped[str|None]=mapped_column(String(32), nullable=True)
    calendar_synced_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    calendar_sync_status: Mapped[str]=mapped_column(String(32),nullable=False,default="disabled",server_default="disabled")
    calendar_version: Mapped[int]=mapped_column(Integer,nullable=False,default=0,server_default="0")
    offline_location: Mapped[str|None]=mapped_column(Text, nullable=True)
    notes: Mapped[dict]=mapped_column(JSONType, default=dict)
    notes_published: Mapped[bool]=mapped_column(Boolean, default=True, server_default='true')
    outcome_reason: Mapped[str|None]=mapped_column(Text, nullable=True)
    follow_up_owner: Mapped[str|None]=mapped_column(String(24), nullable=True)
    follow_up_due: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    follow_up_status: Mapped[str]=mapped_column(String(20), default='none', server_default='none')
    follow_up_resolution: Mapped[str|None]=mapped_column(Text, nullable=True)

class SessionFeedback(Base, IdTsMixin):
    __tablename__='session_feedback'
    __table_args__=(UniqueConstraint('session_id','parent_id',name='uq_session_feedback_parent'), CheckConstraint('rating >= 1 AND rating <= 5',name='ck_feedback_rating'))
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey('users.id'), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey('children.id'), index=True)
    session_id: Mapped[str]=mapped_column(String(24), ForeignKey('sessions.id'), index=True)
    parent_id: Mapped[str]=mapped_column(String(24), ForeignKey('users.id'))
    therapist_id: Mapped[str]=mapped_column(String(24), ForeignKey('users.id'))
    rating: Mapped[int]=mapped_column(Integer)
    comment: Mapped[str]=mapped_column(Text, default='')
    history: Mapped[list]=mapped_column(JSONType, default=list)
    reply: Mapped[str|None]=mapped_column(Text, nullable=True)
    replied_by: Mapped[str|None]=mapped_column(String(24), nullable=True)

class SessionChangeRequest(Base, IdTsMixin):
    __tablename__='session_change_requests'
    __table_args__=(Index('uq_session_change_pending','session_id','parent_id',unique=True,sqlite_where=text("status='pending'"),postgresql_where=text("status='pending'")),)
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey('users.id'), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey('children.id'), index=True)
    session_id: Mapped[str]=mapped_column(String(24), ForeignKey('sessions.id'), index=True)
    parent_id: Mapped[str]=mapped_column(String(24), ForeignKey('users.id'))
    kind: Mapped[str]=mapped_column(String(20))
    reason: Mapped[str]=mapped_column(Text)
    requested_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    status: Mapped[str]=mapped_column(String(20), default='pending', index=True)
    resolution: Mapped[str|None]=mapped_column(Text, nullable=True)
    resolved_by: Mapped[str|None]=mapped_column(String(24), nullable=True)

class SessionNoteDraft(Base, IdTsMixin):
    __tablename__='session_note_drafts'
    __table_args__=(UniqueConstraint('session_id','actor_id',name='uq_session_note_draft'),)
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey('users.id'))
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey('children.id'))
    session_id: Mapped[str]=mapped_column(String(24), ForeignKey('sessions.id'))
    actor_id: Mapped[str]=mapped_column(String(24), ForeignKey('users.id'))
    content_encrypted: Mapped[str]=mapped_column(Text)

class AiLease(Base):
    __tablename__='ai_leases'
    slot: Mapped[int]=mapped_column(Integer, primary_key=True)
    owner: Mapped[str]=mapped_column(String(64))
    expires_at: Mapped[datetime]=mapped_column(DateTime(timezone=True))

class SessionTiming(Base, IdTsMixin):
    __tablename__="session_timings"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    therapist_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    day: Mapped[int]=mapped_column(Integer)
    from_time: Mapped[str]=mapped_column(String(5))
    to_time: Mapped[str]=mapped_column(String(5))
    mode: Mapped[str]=mapped_column(String(16))
    capacity: Mapped[int]=mapped_column(Integer, default=1)

class Assessment(Base, IdTsMixin):
    __tablename__="assessments"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    type: Mapped[str]=mapped_column(String(20), default="initial")
    date: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow)
    assessed_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    is_complete: Mapped[bool]=mapped_column(Boolean, default=False)
    domain_data: Mapped[dict]=mapped_column(JSONType, default=dict)
    domain_scores: Mapped[dict]=mapped_column(JSONType, default=dict)
    overall_score_pct: Mapped[float]=mapped_column(Float, default=0)
    developmental_quotient: Mapped[float]=mapped_column(Float, default=0)
    risk_level: Mapped[str]=mapped_column(String(16), default="amber")
    general_notes: Mapped[str]=mapped_column(Text, default="")
    previous: Mapped[dict|None]=mapped_column(JSONType, nullable=True)

class AiDraft(Base, IdTsMixin):
    __tablename__="ai_drafts"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    generated_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    type: Mapped[str]=mapped_column(String(50), index=True)
    status: Mapped[str]=mapped_column(String(16), default="pending", index=True)
    content: Mapped[str]=mapped_column(Text, default="")
    structured_content: Mapped[dict|None]=mapped_column(JSONType, nullable=True)
    model_used: Mapped[str|None]=mapped_column(String(100), nullable=True)
    prompt_hash: Mapped[str|None]=mapped_column(String(128), nullable=True)
    approved_by: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="SET NULL"), nullable=True)
    approved_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)

class AiCall(Base, IdTsMixin):
    __tablename__="ai_calls"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    called_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    child_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("children.id", ondelete="SET NULL"), nullable=True)
    endpoint: Mapped[str]=mapped_column(String(120))
    model: Mapped[str]=mapped_column(String(100))
    input_tokens: Mapped[int]=mapped_column(Integer, default=0)
    output_tokens: Mapped[int]=mapped_column(Integer, default=0)
    latency_ms: Mapped[int]=mapped_column(Integer, default=0)
    prompt_id: Mapped[str|None]=mapped_column(String(128), nullable=True)
    redacted_request: Mapped[dict]=mapped_column(JSONType, default=dict)
    response_summary: Mapped[str]=mapped_column(Text, default="")
    cost_usd: Mapped[float]=mapped_column(Float, default=0)

class HomePlan(Base, IdTsMixin):
    __tablename__="home_plans"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    therapist_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    title: Mapped[str]=mapped_column(String(200))
    description: Mapped[str]=mapped_column(Text, default="")
    general_guidelines: Mapped[list]=mapped_column(JSONType, default=list)
    dos: Mapped[list]=mapped_column(JSONType, default=list)
    donts: Mapped[list]=mapped_column(JSONType, default=list)
    caregiver_instructions: Mapped[dict]=mapped_column(JSONType, default=dict)
    safety: Mapped[list]=mapped_column(JSONType, default=list)
    notes: Mapped[str]=mapped_column(Text, default="")
    start_date: Mapped[datetime]=mapped_column(DateTime(timezone=True))
    end_date: Mapped[datetime]=mapped_column(DateTime(timezone=True))
    tasks: Mapped[list]=mapped_column(JSONType, default=list)
    ai_draft_diff: Mapped[dict|None]=mapped_column(JSONType, nullable=True)
    is_active: Mapped[bool]=mapped_column(Boolean, default=True, index=True)
    retired_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    draft_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("ai_drafts.id", ondelete="SET NULL"), nullable=True)

class HomeTaskLog(Base, IdTsMixin):
    __tablename__="home_task_logs"
    __table_args__=(UniqueConstraint('home_plan_id','task_id','child_id','log_date',name='uq_home_task_day'),)
    log_date: Mapped[date]=mapped_column(Date, default=lambda:datetime.now(timezone.utc).date())
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    home_plan_id: Mapped[str]=mapped_column(String(24), ForeignKey("home_plans.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    task_id: Mapped[str]=mapped_column(String(80), index=True)
    logged_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    status: Mapped[str]=mapped_column(String(20), default="completed")
    notes: Mapped[str|None]=mapped_column(Text, nullable=True)
    evidence_url: Mapped[str|None]=mapped_column(Text, nullable=True)
    logged_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow)

class DietPlan(Base, IdTsMixin):
    __tablename__="diet_plans"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    therapist_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    title: Mapped[str]=mapped_column(String(200))
    description: Mapped[str]=mapped_column(Text, default="")
    start_date: Mapped[datetime]=mapped_column(DateTime(timezone=True))
    end_date: Mapped[datetime]=mapped_column(DateTime(timezone=True))
    general_guidelines: Mapped[list]=mapped_column(JSONType, default=list)
    meals: Mapped[list]=mapped_column(JSONType, default=list)
    dos: Mapped[list]=mapped_column(JSONType, default=list)
    donts: Mapped[list]=mapped_column(JSONType, default=list)
    caregiver_instructions: Mapped[dict]=mapped_column(JSONType, default=dict)
    safety: Mapped[list]=mapped_column(JSONType, default=list)
    notes: Mapped[str]=mapped_column(Text, default="")
    is_active: Mapped[bool]=mapped_column(Boolean, default=True, index=True)
    retired_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)
    draft_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("ai_drafts.id", ondelete="SET NULL"), nullable=True)

class MealLog(Base, IdTsMixin):
    __tablename__="meal_logs"
    __table_args__=(UniqueConstraint('diet_plan_id','meal_id','child_id','log_date',name='uq_meal_day'),)
    log_date: Mapped[date]=mapped_column(Date, default=lambda:datetime.now(timezone.utc).date())
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    diet_plan_id: Mapped[str]=mapped_column(String(24), ForeignKey("diet_plans.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    meal_id: Mapped[str]=mapped_column(String(80), index=True)
    logged_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    status: Mapped[str]=mapped_column(String(20), default="completed")
    notes: Mapped[str|None]=mapped_column(Text, nullable=True)
    logged_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), default=utcnow)

class Verification(Base, IdTsMixin):
    __tablename__="verifications"
    __table_args__=(UniqueConstraint("log_id","log_type",name="uq_verification_log"),)
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    log_id: Mapped[str]=mapped_column(String(24), index=True)
    log_type: Mapped[str]=mapped_column(String(20))
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    verified_by: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="SET NULL"), nullable=True)
    status: Mapped[str]=mapped_column(String(20), default="pending", index=True)
    remarks: Mapped[str|None]=mapped_column(Text, nullable=True)
    verified_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)

class Alert(Base, IdTsMixin):
    __tablename__="alerts"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    raised_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    type: Mapped[str]=mapped_column(String(40)); description: Mapped[str]=mapped_column(Text)
    severity: Mapped[str]=mapped_column(String(16)); priority: Mapped[str]=mapped_column(String(16), default="normal")
    category: Mapped[str]=mapped_column(String(40), default="other"); source: Mapped[str]=mapped_column(String(40)); status: Mapped[str]=mapped_column(String(20), default="open", index=True)
    resolved_by: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="SET NULL"), nullable=True)
    resolution_note: Mapped[str|None]=mapped_column(Text, nullable=True); linked_video_id: Mapped[str|None]=mapped_column(String(24), nullable=True)
    weekly_tracking_date: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True); acknowledged_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True); resolved_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)

class Concern(Base, IdTsMixin):
    __tablename__="concerns"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)
    created_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT")); created_by_role: Mapped[str]=mapped_column(String(40))
    category: Mapped[str]=mapped_column(String(40)); description: Mapped[str]=mapped_column(Text); status: Mapped[str]=mapped_column(String(20), default="open", index=True)
    resolved_by: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="SET NULL"), nullable=True); resolution: Mapped[str|None]=mapped_column(Text, nullable=True); resolved_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)

class Goal(Base, IdTsMixin):
    version: Mapped[int]=mapped_column(Integer, default=1, server_default="1", nullable=False)
    __mapper_args__={"version_id_col": version}
    __tablename__="goals"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True); created_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    title: Mapped[str]=mapped_column(String(200)); description: Mapped[str|None]=mapped_column(Text, nullable=True); priority: Mapped[int]=mapped_column(Integer, default=0); status: Mapped[str]=mapped_column(String(20), default="proposed", index=True)
    accepted_by: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="SET NULL"), nullable=True); accepted_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True); target_date: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)

class Review(Base, IdTsMixin):
    version: Mapped[int]=mapped_column(Integer, default=1, server_default="1", nullable=False)
    __mapper_args__={"version_id_col": version}
    __tablename__="reviews"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True); review_type: Mapped[str]=mapped_column(String(20)); created_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"))
    period_start: Mapped[datetime]=mapped_column(DateTime(timezone=True)); period_end: Mapped[datetime]=mapped_column(DateTime(timezone=True)); text_observations: Mapped[str]=mapped_column(Text); admin_notes: Mapped[str|None]=mapped_column(Text, nullable=True); video_ids: Mapped[list]=mapped_column(JSONType, default=list); assessment_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("assessments.id", ondelete="SET NULL"), nullable=True); status: Mapped[str]=mapped_column(String(20), default="draft")

class Video(Base, IdTsMixin):
    __tablename__="videos"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); child_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("children.id", ondelete="SET NULL"), nullable=True, index=True); uploaded_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT")); uploaded_by_role: Mapped[str]=mapped_column(String(40)); title: Mapped[str]=mapped_column(String(200)); description: Mapped[str|None]=mapped_column(Text, nullable=True); category: Mapped[str]=mapped_column(String(40), default="education"); url: Mapped[str]=mapped_column(Text); thumbnail_url: Mapped[str|None]=mapped_column(Text, nullable=True); storage_key: Mapped[str]=mapped_column(Text); linked_alert_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("alerts.id", ondelete="SET NULL"), nullable=True); linked_concern_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("concerns.id", ondelete="SET NULL"), nullable=True); linked_review_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("reviews.id", ondelete="SET NULL"), nullable=True); visibility: Mapped[str]=mapped_column(String(24), default="internal")

class VideoAssignment(Base, IdTsMixin):
    __tablename__="video_assignments"; __table_args__=(UniqueConstraint("video_id","child_id",name="uq_video_child"),)
    video_id: Mapped[str]=mapped_column(String(24), ForeignKey("videos.id", ondelete="CASCADE"), index=True); child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True)

class DietRequest(Base, IdTsMixin):
    __tablename__="diet_requests"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True); requested_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT")); requested_by_role: Mapped[str]=mapped_column(String(40)); assigned_dietician_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="SET NULL"), nullable=True); reason: Mapped[str]=mapped_column(Text); status: Mapped[str]=mapped_column(String(24), default="requested", index=True); notes: Mapped[str|None]=mapped_column(Text, nullable=True)

class Attendance(Base, IdTsMixin):
    __tablename__="attendance"
    __table_args__=(UniqueConstraint("session_id", name="uq_attendance_session"),)
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); child_id: Mapped[str]=mapped_column(String(24), ForeignKey("children.id", ondelete="CASCADE"), index=True); session_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("sessions.id", ondelete="SET NULL"), nullable=True, index=True); date: Mapped[datetime]=mapped_column(DateTime(timezone=True), index=True); status: Mapped[str]=mapped_column(String(16)); marked_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT")); source: Mapped[str]=mapped_column(String(24), default="geo"); location: Mapped[dict]=mapped_column(JSONType, default=dict); notes: Mapped[str|None]=mapped_column(Text, nullable=True)

class Notification(Base, IdTsMixin):
    __tablename__="notifications"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); user_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); type: Mapped[str]=mapped_column(String(40)); title: Mapped[str]=mapped_column(String(200)); body: Mapped[str]=mapped_column(Text); read: Mapped[bool]=mapped_column(Boolean, default=False, index=True); data: Mapped[dict]=mapped_column(JSONType, default=dict)

class Payment(Base, IdTsMixin):
    __tablename__="payments"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); parent_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT"), index=True); child_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("children.id", ondelete="SET NULL"), nullable=True); session_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("sessions.id", ondelete="SET NULL"), nullable=True); type: Mapped[str]=mapped_column(String(32)); amount_paise: Mapped[int]=mapped_column(Integer); currency: Mapped[str]=mapped_column(String(8), default="INR"); status: Mapped[str]=mapped_column(String(20), default="pending", index=True); razorpay_order_id: Mapped[str|None]=mapped_column(String(120), nullable=True); razorpay_payment_id: Mapped[str|None]=mapped_column(String(120), nullable=True); notes: Mapped[str|None]=mapped_column(Text, nullable=True); paid_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True)

class SystemSetting(Base, IdTsMixin):
    __tablename__="system_settings"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); key: Mapped[str]=mapped_column(String(120)); value: Mapped[dict]=mapped_column(JSONType); updated_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT")); __table_args__=(UniqueConstraint("center_id","key",name="uq_setting_center_key"),)

class FormDraft(Base, IdTsMixin):
    __tablename__='form_drafts'
    __table_args__=(UniqueConstraint('actor_id','draft_key',name='uq_form_draft_actor_key'),)
    actor_id: Mapped[str]=mapped_column(String(24),ForeignKey('users.id',ondelete='CASCADE'),index=True)
    center_id: Mapped[str]=mapped_column(String(24),ForeignKey('users.id',ondelete='CASCADE'),index=True)
    actor_role: Mapped[str]=mapped_column(String(40))
    draft_key: Mapped[str]=mapped_column(String(120))
    content_encrypted: Mapped[str]=mapped_column(Text)

class CalendarConnection(Base, IdTsMixin):
    __tablename__='calendar_connections'
    center_id: Mapped[str]=mapped_column(String(24),ForeignKey('users.id',ondelete='RESTRICT'),index=True)
    subject: Mapped[str]=mapped_column(String(255))
    email: Mapped[str|None]=mapped_column(String(254),nullable=True)
    calendar_id: Mapped[str]=mapped_column(String(255),default='primary')
    token_encrypted: Mapped[str|None]=mapped_column(Text,nullable=True)
    state: Mapped[str]=mapped_column(String(32),default='active')
    sync_offline: Mapped[bool]=mapped_column(Boolean,default=False)
    last_success_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True),nullable=True)
    error_code: Mapped[str|None]=mapped_column(String(80),nullable=True)

class CalendarBinding(Base, IdTsMixin):
    __tablename__='calendar_bindings'
    __table_args__=(UniqueConstraint('session_id','connection_id',name='uq_calendar_session_connection'),)
    center_id: Mapped[str]=mapped_column(String(24),ForeignKey('users.id',ondelete='RESTRICT'),index=True)
    session_id: Mapped[str]=mapped_column(String(24),ForeignKey('sessions.id',ondelete='RESTRICT'),index=True)
    connection_id: Mapped[str]=mapped_column(String(24),ForeignKey('calendar_connections.id',ondelete='RESTRICT'),index=True)
    event_id: Mapped[str]=mapped_column(String(255))
    state: Mapped[str]=mapped_column(String(32),default='pending')
    meet_state: Mapped[str]=mapped_column(String(32),default='not_needed')
    applied_version: Mapped[int]=mapped_column(Integer,default=-1)
    etag: Mapped[str|None]=mapped_column(String(255),nullable=True)
    last_success_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True),nullable=True)
    error_code: Mapped[str|None]=mapped_column(String(80),nullable=True)

class ChatThread(Base, IdTsMixin):
    __tablename__="chat_threads"
    center_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); parent_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); child_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("children.id", ondelete="SET NULL"), nullable=True); title: Mapped[str|None]=mapped_column(String(200), nullable=True); is_active: Mapped[bool]=mapped_column(Boolean, default=True)

class ChatMessage(Base, IdTsMixin):
    metadata_encrypted: Mapped[str|None]=mapped_column(Text, nullable=True)
    __tablename__="chat_messages"
    thread_id: Mapped[str]=mapped_column(String(24), ForeignKey("chat_threads.id", ondelete="CASCADE"), index=True); role: Mapped[str]=mapped_column(String(16)); content: Mapped[str]=mapped_column(Text); input_tokens: Mapped[int]=mapped_column(Integer, default=0); output_tokens: Mapped[int]=mapped_column(Integer, default=0)

class KnowledgeDocument(Base, IdTsMixin):
    __tablename__="knowledge_documents"
    center_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), nullable=True, index=True); uploaded_by: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="RESTRICT")); title: Mapped[str]=mapped_column(String(255)); source: Mapped[str|None]=mapped_column(Text, nullable=True); mime_type: Mapped[str|None]=mapped_column(String(120), nullable=True); metadata_json: Mapped[dict]=mapped_column(JSONType, default=dict); visibility: Mapped[str]=mapped_column(String(24), default="center")

class KnowledgeChunk(Base, IdTsMixin):
    __tablename__="knowledge_chunks"
    document_id: Mapped[str]=mapped_column(String(24), ForeignKey("knowledge_documents.id", ondelete="CASCADE"), index=True); center_id: Mapped[str|None]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), nullable=True, index=True); chunk_index: Mapped[int]=mapped_column(Integer); content: Mapped[str]=mapped_column(Text); embedding_json: Mapped[list]=mapped_column(JSONType, default=list); metadata_json: Mapped[dict]=mapped_column(JSONType, default=dict)
    __table_args__=(UniqueConstraint("document_id","chunk_index",name="uq_doc_chunk"),)

class RefreshSession(Base, IdTsMixin):
    __tablename__="refresh_sessions"
    user_id: Mapped[str]=mapped_column(String(24), ForeignKey("users.id", ondelete="CASCADE"), index=True); token_hash: Mapped[str]=mapped_column(String(64), unique=True, index=True); expires_at: Mapped[datetime]=mapped_column(DateTime(timezone=True), index=True); revoked_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True), nullable=True); replaced_by: Mapped[str|None]=mapped_column(String(24), nullable=True); user_agent: Mapped[str|None]=mapped_column(Text, nullable=True); ip_address: Mapped[str|None]=mapped_column(String(64), nullable=True)

Index("ix_sessions_therapist_window", Session.therapist_id, Session.scheduled_at, Session.end_at)
Index("ix_sessions_child_window", Session.child_id, Session.scheduled_at, Session.end_at)
Index("uq_payments_provider_order",Payment.razorpay_order_id,unique=True)
Index("uq_payments_provider_payment",Payment.razorpay_payment_id,unique=True)
Index("uq_home_plan_one_active", HomePlan.child_id, unique=True, postgresql_where=HomePlan.is_active.is_(True), sqlite_where=HomePlan.is_active.is_(True))
Index("uq_diet_plan_one_active", DietPlan.child_id, unique=True, postgresql_where=DietPlan.is_active.is_(True), sqlite_where=DietPlan.is_active.is_(True))
Index("uq_chat_thread_one_active", ChatThread.center_id, ChatThread.parent_id, ChatThread.child_id, unique=True,
    postgresql_where=ChatThread.is_active.is_(True), sqlite_where=ChatThread.is_active.is_(True))


class Operation(Base):
    __tablename__="operations"
    id: Mapped[str]=mapped_column(String(64),primary_key=True)
    actor_id: Mapped[str]=mapped_column(String(24),nullable=False,index=True)
    fingerprint: Mapped[str]=mapped_column(String(64),nullable=False)
    owner: Mapped[str]=mapped_column(String(32),nullable=False)
    status: Mapped[str]=mapped_column(String(16),nullable=False,default="processing")
    response_encrypted: Mapped[str|None]=mapped_column(Text,nullable=True)
    status_code: Mapped[int|None]=mapped_column(Integer,nullable=True)
    lease_until: Mapped[datetime]=mapped_column(DateTime(timezone=True),nullable=False)
    expires_at: Mapped[datetime]=mapped_column(DateTime(timezone=True),nullable=False,index=True)


class Job(Base, IdTsMixin):
    __tablename__="jobs"
    kind: Mapped[str]=mapped_column(String(32),nullable=False,index=True)
    dedupe_key: Mapped[str]=mapped_column(String(160),nullable=False,unique=True)
    payload_encrypted: Mapped[str]=mapped_column(Text,nullable=False)
    status: Mapped[str]=mapped_column(String(16),nullable=False,default="pending",index=True)
    attempts: Mapped[int]=mapped_column(Integer,nullable=False,default=0)
    available_at: Mapped[datetime]=mapped_column(DateTime(timezone=True),nullable=False,default=utcnow,index=True)
    lease_until: Mapped[datetime|None]=mapped_column(DateTime(timezone=True),nullable=True)
    owner: Mapped[str|None]=mapped_column(String(32),nullable=True)
    error_code: Mapped[str|None]=mapped_column(String(80),nullable=True)


class ConsentEvent(Base):
    __tablename__='consent_events'
    id: Mapped[str]=mapped_column(String(24),primary_key=True,default=new_id)
    center_id: Mapped[str]=mapped_column(String(24),ForeignKey('users.id',ondelete='RESTRICT'),index=True)
    child_id: Mapped[str]=mapped_column(String(24),ForeignKey('children.id',ondelete='RESTRICT'),index=True)
    recorded_by: Mapped[str|None]=mapped_column(String(24),ForeignKey('users.id',ondelete='RESTRICT'),nullable=True)
    guardian_id: Mapped[str]=mapped_column(String(24),ForeignKey('users.id',ondelete='RESTRICT'))
    purpose: Mapped[str]=mapped_column(String(40))
    decision: Mapped[str]=mapped_column(String(16))
    authority: Mapped[str]=mapped_column(String(40),default='centre_recorded')
    policy_version: Mapped[str]=mapped_column(String(40),default='backend-v1')
    providers: Mapped[list]=mapped_column(JSONType,default=list)
    effective_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True),nullable=True)
    recorded_at: Mapped[datetime]=mapped_column(DateTime(timezone=True),default=utcnow)
    record_hash: Mapped[str]=mapped_column(String(64))


class MediaAsset(Base,IdTsMixin):
    __tablename__='media_assets'
    url: Mapped[str]=mapped_column(String(255),unique=True)
    storage_backend: Mapped[str]=mapped_column(String(24))
    content_type: Mapped[str]=mapped_column(String(120))
    size_bytes: Mapped[int]=mapped_column(Integer)
    sha256: Mapped[str]=mapped_column(String(64))
    owner_id: Mapped[str|None]=mapped_column(String(24),ForeignKey('users.id',ondelete='RESTRICT'),nullable=True)
    center_id: Mapped[str|None]=mapped_column(String(24),ForeignKey('users.id',ondelete='RESTRICT'),nullable=True,index=True)
    child_id: Mapped[str|None]=mapped_column(String(24),ForeignKey('children.id',ondelete='RESTRICT'),nullable=True,index=True)
    state: Mapped[str]=mapped_column(String(24),default='unlinked',index=True)
    scan_state: Mapped[str]=mapped_column(String(24),default='not_scanned')
    deleted_at: Mapped[datetime|None]=mapped_column(DateTime(timezone=True),nullable=True)


class AiGenerationRun(Base,IdTsMixin):
    __tablename__='ai_generation_runs'
    center_id: Mapped[str]=mapped_column(String(24),ForeignKey('users.id',ondelete='RESTRICT'),index=True)
    child_id: Mapped[str]=mapped_column(String(24),ForeignKey('children.id',ondelete='RESTRICT'),index=True)
    actor_id: Mapped[str]=mapped_column(String(24),ForeignKey('users.id',ondelete='RESTRICT'))
    purpose: Mapped[str]=mapped_column(String(80))
    provider: Mapped[str]=mapped_column(String(24))
    model: Mapped[str]=mapped_column(String(120))
    contract_version: Mapped[str]=mapped_column(String(40),default='care-context-v1')
    status: Mapped[str]=mapped_column(String(32),default='started',index=True)
    manifest: Mapped[dict]=mapped_column(JSONType)
    prompt_hash: Mapped[str]=mapped_column(String(64))
    output_hash: Mapped[str|None]=mapped_column(String(64),nullable=True)
    draft_id: Mapped[str|None]=mapped_column(String(24),ForeignKey('ai_drafts.id',ondelete='RESTRICT'),nullable=True)
    error_code: Mapped[str|None]=mapped_column(String(80),nullable=True)


class ConsentDocument(Base, IdTsMixin):
    __tablename__ = 'consent_documents'
    version: Mapped[str] = mapped_column(String(32), index=True)
    category: Mapped[str] = mapped_column(String(40), index=True)
    title: Mapped[str] = mapped_column(String(160))
    summary: Mapped[str] = mapped_column(Text)
    body: Mapped[str] = mapped_column(Text)
    is_required: Mapped[bool] = mapped_column(Boolean, default=False)
    effective_date: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    center_id: Mapped[str|None] = mapped_column(String(24), ForeignKey('users.id', ondelete='SET NULL'), nullable=True, index=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)


class ChildConsent(Base, IdTsMixin):
    __tablename__ = 'child_consents'
    __table_args__ = (UniqueConstraint('child_id', 'category', name='uq_child_consent_category'),)
    center_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='RESTRICT'), index=True)
    child_id: Mapped[str] = mapped_column(String(24), ForeignKey('children.id', ondelete='RESTRICT'), index=True)
    guardian_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='RESTRICT'), index=True)
    category: Mapped[str] = mapped_column(String(40), index=True)
    status: Mapped[str] = mapped_column(String(20), default='pending', index=True)
    purpose: Mapped[str] = mapped_column(String(120))
    policy_version: Mapped[str] = mapped_column(String(32), default='v1.0')
    granted_at: Mapped[datetime|None] = mapped_column(DateTime(timezone=True), nullable=True)
    effective_at: Mapped[datetime|None] = mapped_column(DateTime(timezone=True), nullable=True)
    withdrawn_at: Mapped[datetime|None] = mapped_column(DateTime(timezone=True), nullable=True)
    revocation_reason: Mapped[str|None] = mapped_column(Text, nullable=True)
    method: Mapped[str] = mapped_column(String(40), default='digital_app_auth')
    evidence_meta: Mapped[dict] = mapped_column(JSONType, default=dict)


class GuardianVerification(Base, IdTsMixin):
    __tablename__ = 'guardian_verifications'
    __table_args__ = (UniqueConstraint('child_id', 'guardian_id', name='uq_child_guardian_verification'),)
    center_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='RESTRICT'), index=True)
    child_id: Mapped[str] = mapped_column(String(24), ForeignKey('children.id', ondelete='RESTRICT'), index=True)
    guardian_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='RESTRICT'), index=True)
    relationship: Mapped[str] = mapped_column(String(40), default='parent')
    verification_status: Mapped[str] = mapped_column(String(20), default='verified', index=True)
    verified_by: Mapped[str|None] = mapped_column(String(24), ForeignKey('users.id', ondelete='SET NULL'), nullable=True)
    verified_at: Mapped[datetime|None] = mapped_column(DateTime(timezone=True), nullable=True)
    dispute_reason: Mapped[str|None] = mapped_column(Text, nullable=True)
    notes: Mapped[str|None] = mapped_column(Text, nullable=True)
    document_url: Mapped[str|None] = mapped_column(Text, nullable=True)


class NotificationPreference(Base, IdTsMixin):
    __tablename__ = 'notification_preferences'
    __table_args__ = (UniqueConstraint('user_id', name='uq_user_notification_preference'),)
    user_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), index=True)
    center_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), index=True)
    appointment_reminders: Mapped[bool] = mapped_column(Boolean, default=True)
    home_activity_reminders: Mapped[bool] = mapped_column(Boolean, default=True)
    documentation_reminders: Mapped[bool] = mapped_column(Boolean, default=True)
    clinical_review_reminders: Mapped[bool] = mapped_column(Boolean, default=True)
    diet_reminders: Mapped[bool] = mapped_column(Boolean, default=True)
    in_app_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    push_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    email_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    quiet_hours_enabled: Mapped[bool] = mapped_column(Boolean, default=False)
    quiet_hours_start: Mapped[str] = mapped_column(String(5), default='22:00')
    quiet_hours_end: Mapped[str] = mapped_column(String(5), default='07:00')
    timezone: Mapped[str] = mapped_column(String(50), default='Asia/Kolkata')


class DevicePushToken(Base, IdTsMixin):
    __tablename__ = 'device_push_tokens'
    __table_args__ = (UniqueConstraint('token', name='uq_device_push_token'),)
    user_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), index=True)
    token: Mapped[str] = mapped_column(String(255))
    platform: Mapped[str] = mapped_column(String(20), default='android')
    device_name: Mapped[str|None] = mapped_column(String(100), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    last_used_at: Mapped[datetime|None] = mapped_column(DateTime(timezone=True), nullable=True)


class SmartReminder(Base, IdTsMixin):
    __tablename__ = 'smart_reminders'
    __table_args__ = (UniqueConstraint('dedupe_key', name='uq_smart_reminder_dedupe'),)
    center_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), index=True)
    recipient_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), index=True)
    entity_type: Mapped[str] = mapped_column(String(50), index=True)
    entity_id: Mapped[str] = mapped_column(String(24), index=True)
    child_id: Mapped[str|None] = mapped_column(String(24), ForeignKey('children.id', ondelete='SET NULL'), nullable=True, index=True)
    category: Mapped[str] = mapped_column(String(40), index=True)
    title: Mapped[str] = mapped_column(String(200))
    body: Mapped[str] = mapped_column(Text)
    scheduled_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    recipient_timezone: Mapped[str] = mapped_column(String(50), default='UTC')
    channel: Mapped[str] = mapped_column(String(20), default='in_app')
    status: Mapped[str] = mapped_column(String(20), default='scheduled', index=True)
    delivery_confirmed_at: Mapped[datetime|None] = mapped_column(DateTime(timezone=True), nullable=True)
    failure_reason: Mapped[str|None] = mapped_column(Text, nullable=True)
    retry_count: Mapped[int] = mapped_column(Integer, default=0)
    dedupe_key: Mapped[str] = mapped_column(String(160), index=True)
    metadata_json: Mapped[dict] = mapped_column(JSONType, default=dict)


class EscalationPolicy(Base, IdTsMixin):
    __tablename__ = 'escalation_policies'
    __table_args__ = (UniqueConstraint('center_id', 'policy_type', name='uq_center_escalation_policy'),)
    center_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), index=True)
    policy_type: Mapped[str] = mapped_column(String(50), index=True)
    target_role: Mapped[str] = mapped_column(String(40))
    escalate_to_role: Mapped[str] = mapped_column(String(40))
    threshold_hours: Mapped[int] = mapped_column(Integer, default=24)
    business_hours_only: Mapped[bool] = mapped_column(Boolean, default=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)


class EscalationEvent(Base, IdTsMixin):
    __tablename__ = 'escalation_events'
    center_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), index=True)
    policy_id: Mapped[str|None] = mapped_column(String(24), ForeignKey('escalation_policies.id', ondelete='SET NULL'), nullable=True, index=True)
    entity_type: Mapped[str] = mapped_column(String(50), index=True)
    entity_id: Mapped[str] = mapped_column(String(24), index=True)
    from_user_id: Mapped[str|None] = mapped_column(String(24), ForeignKey('users.id', ondelete='SET NULL'), nullable=True, index=True)
    escalated_to_user_id: Mapped[str] = mapped_column(String(24), ForeignKey('users.id', ondelete='CASCADE'), index=True)
    reason: Mapped[str] = mapped_column(Text)
    status: Mapped[str] = mapped_column(String(20), default='active', index=True)
    acknowledged_at: Mapped[datetime|None] = mapped_column(DateTime(timezone=True), nullable=True)
    acknowledged_by: Mapped[str|None] = mapped_column(String(24), ForeignKey('users.id', ondelete='SET NULL'), nullable=True)
    resolution_notes: Mapped[str|None] = mapped_column(Text, nullable=True)


