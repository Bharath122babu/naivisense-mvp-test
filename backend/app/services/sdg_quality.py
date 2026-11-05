"""Cross-record acceptance checks for the current fictional cohort."""
from collections import Counter
from datetime import datetime, timezone
import hashlib
import json

from sqlalchemy import text, func

from .. import models
from ..db import Base
from .center_time import aware
from .plan_schedule import occurrence_start, scheduled_on
from .synthetic_workflows import _guard


def schema_fingerprint():
    shape = [(table.name, [(column.name, str(column.type), column.nullable) for column in table.columns])
             for table in Base.metadata.sorted_tables]
    return hashlib.sha256(json.dumps(shape, sort_keys=True).encode()).hexdigest()


def verify_sdg_quality(db, center_id, *, as_of=None):
    _, children = _guard(db, center_id)
    now = aware(as_of or datetime.now(timezone.utc))
    problems = []
    checked = Counter()
    def check(ok, name):
        checked[name] += 1
        if not ok:
            problems.append(name)
    ids = {c.id for c in children}
    manifest = db.query(models.SystemSetting).filter_by(center_id=center_id,key='sdg_manifest').one()
    check((manifest.value or {}).get('model_shape_sha256') == schema_fingerprint(), 'current_schema_shape')
    for child in children:
        check(child.birth_date is not None and child.birth_date <= now.date(), 'typed_birth_date')
        check(bool(child.functional_baseline) and bool(child.emergency_contact) and bool(child.goals_context), 'current_intake')
        check(db.query(models.HomePlan).filter_by(child_id=child.id, is_active=True).count() == 1, 'one_active_home_plan')
    for profile in db.query(models.TherapistProfile).filter_by(center_id=center_id):
        check(bool(profile.conditions_handled), 'clinician_specialties')
    sessions = db.query(models.Session).filter_by(center_id=center_id).order_by(models.Session.scheduled_at, models.Session.id).all()
    clinician_end = {}; child_end = {}
    for session in sessions:
        start, end = aware(session.scheduled_at), aware(session.end_at)
        check(session.child_id in ids and end > start and (end-start).total_seconds() == session.duration_min*60, 'session_relationship_duration')
        check(aware(session.created_at) <= min(now, start), 'session_creation_time')
        for cache, ident in [(clinician_end, session.therapist_id), (child_end, session.child_id)]:
            check(ident not in cache or start >= cache[ident], 'no_booking_overlap')
            cache[ident] = end
        attendance = db.query(models.Attendance).filter_by(session_id=session.id).first()
        if session.status == 'cancelled':
            check(attendance is None, 'cancelled_without_attendance')
        if session.status == 'no_show':
            check(attendance is not None and attendance.status == 'absent', 'missed_attendance')
        if session.status == 'completed':
            check(end <= now and bool(session.notes), 'completed_session_history')
            for key in ('attention_score','communication_score','motor_score','behavior_score'):
                value = (session.notes or {}).get(key)
                check(value is None or isinstance(value, (int,float)) and 0 <= value <= 10, 'nullable_session_score')
    for row in db.query(models.SessionFeedback).filter_by(center_id=center_id):
        session = db.get(models.Session, row.session_id); child = db.get(models.Child, row.child_id)
        check(session is not None and session.child_id == row.child_id and session.status == 'completed'
              and row.therapist_id == session.therapist_id and child is not None and row.parent_id == child.parent_id, 'feedback_relationship')
        check(1 <= row.rating <= 5 and aware(row.created_at) >= aware(session.end_at) and aware(row.created_at) <= now, 'feedback_time_rating')
        check(not str(row.comment).startswith('Synthetic demo:'), 'natural_feedback_text')
    for row in db.query(models.SessionChangeRequest).filter_by(center_id=center_id):
        session = db.get(models.Session, row.session_id)
        check(session is not None and session.child_id == row.child_id and db.get(models.Child,row.child_id).parent_id == row.parent_id, 'change_relationship')
        if row.status == 'accepted' and row.kind == 'cancel':
            check(session.status == 'cancelled', 'accepted_cancellation')
        if row.status == 'pending' and row.kind == 'reschedule':
            from ..routers.sessions import _availability, _validate_conflict
            from ..errors import AppError
            from datetime import timedelta
            end = aware(row.requested_at) + timedelta(minutes=session.duration_min)
            try:
                _availability(db, db.get(models.User,center_id), session.therapist_id, aware(row.requested_at), end, mode=session.mode)
                _validate_conflict(db, session.therapist_id, session.child_id, aware(row.requested_at), end, exclude=session.id)
                check(True, 'reschedule_availability')
            except AppError:
                check(False, 'reschedule_availability')
    for review in db.query(models.Review).filter_by(center_id=center_id):
        check(aware(review.period_start) <= aware(review.period_end) <= aware(review.created_at) <= now, 'review_chronology')
        if review.assessment_id:
            assessment = db.get(models.Assessment,review.assessment_id)
            check(assessment is not None and assessment.child_id == review.child_id and aware(assessment.date) <= aware(review.period_end), 'review_assessment_time')
    for cls, link, item_key, plan_cls, kind in [(models.HomeTaskLog,'home_plan_id','task_id',models.HomePlan,'home'),
                                               (models.MealLog,'diet_plan_id','meal_id',models.DietPlan,'diet')]:
        occurrences = set()
        for log in db.query(cls).filter_by(center_id=center_id):
            plan = db.get(plan_cls,getattr(log,link))
            items = plan.tasks if kind == 'home' else plan.meals
            item = next((item for item in items if item[item_key] == getattr(log,item_key)),None)
            check(plan.child_id == log.child_id and item is not None and db.get(models.Child,log.child_id).parent_id == log.logged_by, 'care_log_relationship')
            check(aware(log.logged_at) <= now and aware(plan.start_date).date() <= log.log_date <= aware(plan.end_date).date(), 'care_log_time')
            if item and item.get('frequency') == 'weekly':
                key = (plan.id,getattr(log,item_key),occurrence_start(item,log.log_date))
                check(scheduled_on(item,log.log_date),'weekly_completion_scheduled')
                check(key not in occurrences,'one_weekly_completion'); occurrences.add(key)
        for verification in db.query(models.Verification).filter_by(center_id=center_id,log_type=kind):
            log = db.get(cls,verification.log_id)
            check(log is not None and log.child_id == verification.child_id, 'verification_relationship')
            check((verification.status == 'pending' and verification.verified_by is None and verification.verified_at is None)
                  or (verification.status in {'approved','rejected'} and verification.verified_by is not None
                      and verification.verified_at is not None and aware(log.logged_at) <= aware(verification.verified_at) <= now), 'verification_chronology')
    if db.bind.dialect.name == 'sqlite':
        check(not db.execute(text('pragma foreign_key_check')).all(), 'foreign_keys')
    counts = {}
    for table in Base.metadata.sorted_tables:
        query = table.select().with_only_columns(func.count()).select_from(table)
        if 'center_id' in table.c:
            query = query.where(table.c.center_id == center_id)
        counts[table.name] = db.execute(query).scalar_one()
    if problems:
        raise ValueError('SDG quality checks failed: ' + str(dict(Counter(problems))))
    return {'passed':True,'checks':dict(checked),'table_counts':counts,
        'intentional_empty_workflows':{
            'ai_calls/chat/generation': 'Real provider calls only; no manufactured assistant replies or trace receipts.',
            'knowledge/media': 'Real ingestion, review and scanning required; no fabricated published references or clean media.',
            'security/invitations/recovery': 'Created only by real authentication/onboarding operations.',
            'external_payments/calendar/mail': 'No fabricated gateway IDs, meetings, transactions or delivery receipts.'}}
