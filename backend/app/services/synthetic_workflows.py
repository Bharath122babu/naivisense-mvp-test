"""Add repeatable workflow examples to an explicitly marked synthetic centre.

This does not create users, change passwords, replace care records, move bookings,
grant AI consent, contact providers, or manufacture scanned media/AI responses.
The caller owns the transaction and any live-database backup.
"""
from collections import Counter
from datetime import datetime, timedelta, timezone
import hashlib

from .. import models
from ..config import get_settings
from .center_time import aware

PREFIX = 'Synthetic demo: '
STAFF = {'center_head', 'therapist', 'lead_therapist'}


def _id(*parts):
    return hashlib.sha256(('sdg-workflows-v1:' + ':'.join(parts)).encode()).hexdigest()[:24]


def _guard(db, center_id):
    if get_settings().production_like:
        raise ValueError('Synthetic workflow filling is disabled in production/staging')
    head = db.get(models.User, center_id)
    manifest = db.query(models.SystemSetting).filter_by(center_id=center_id, key='sdg_manifest').first()
    children = db.query(models.Child).filter_by(center_id=center_id, deleted_at=None).order_by(models.Child.id).all()
    if not head or head.role != 'center_head' or head.deleted_at is not None:
        raise ValueError('An active synthetic centre head is required')
    if not manifest or (manifest.value or {}).get('synthetic') is not True or not children:
        raise ValueError('An explicit SDG manifest is required; ordinary databases are never filled')
    for child in children:
        parent = db.get(models.User, child.parent_id)
        if (child.consent_record or {}).get('synthetic_data') is not True:
            raise ValueError('Every selected child must be marked synthetic before any writes')
        if not parent or parent.role != 'parent' or parent.center_id != center_id or parent.deleted_at:
            raise ValueError('Synthetic child/parent relationships must be valid')
    return head, children


def workflow_counts(db, center_id):
    return {cls.__tablename__: db.query(cls).filter_by(center_id=center_id).count()
            for cls in (models.Child, models.Session, models.Assessment, models.HomePlan,
                        models.DietPlan, models.Goal, models.Alert, models.Concern, models.Payment,
                        models.SessionFeedback, models.SessionChangeRequest, models.Review,
                        models.DietRequest, models.Notification)}


def fill_synthetic_workflows(db, center_id, *, as_of=None):
    head, children = _guard(db, center_id)  # Validate the whole cohort before writing.
    now = aware(as_of or datetime.now(timezone.utc))
    before = workflow_counts(db, center_id)
    created = Counter()
    db.info['actor_id'] = head.id

    def add(cls, seed_key, **values):
        ident = _id(cls.__tablename__, center_id, seed_key)
        if db.get(cls, ident) is not None:
            return None
        row = cls(id=ident, center_id=center_id, **values)
        db.add(row)
        created[cls.__tablename__] += 1
        return row

    def notice(user_id, key, title, data, at, *, read=False):
        add(models.Notification, user_id + ':' + key, user_id=user_id,
            type='session_feedback' if key.startswith('feedback') else
                 'session_change' if key.startswith('change') else
                 'session_follow_up' if key.startswith('follow') else
                 'review_published' if key.startswith('review') else 'diet_request',
            title=PREFIX + title, body='Open the linked item to rehearse this synthetic workflow.',
            data={**data, 'synthetic': True, 'key': 'sdg:' + key}, read=read,
            created_at=at, updated_at=at)

    dietician = db.query(models.User).filter_by(center_id=center_id, role='dietician', deleted_at=None).order_by(models.User.id).first()
    for child_index, child in enumerate(children):
        completed = db.query(models.Session).filter_by(center_id=center_id, child_id=child.id, status='completed').filter(
            models.Session.end_at <= now).order_by(models.Session.scheduled_at.desc(), models.Session.id).all()
        # Leave at least two sessions per child unreviewed for the parent's To review flow.
        for index, session in enumerate(completed[:min(8, max(0, len(completed) - 2))]):
            existing = db.query(models.SessionFeedback).filter_by(session_id=session.id, parent_id=child.parent_id).first()
            if existing:
                continue
            submitted = min(now, max(aware(session.end_at), now - timedelta(days=index * 2 + 1, hours=child_index % 5)))
            rating = [5, 4, 3, 5, 2, 4, 1, 5][(index + child_index) % 8]
            answered = index % 3 == 0
            feedback = add(models.SessionFeedback, session.id + ':' + child.parent_id,
                child_id=child.id, session_id=session.id, parent_id=child.parent_id,
                therapist_id=session.therapist_id, rating=rating,
                comment=PREFIX + [
                    'The practice instructions were clear and easy to try at home.',
                    'We would like a shorter activity and a chance to discuss the next steps.',
                    'The session was useful; please explain how to fit practice into our routine.',
                ][index % 3], history=[],
                reply=PREFIX + 'Thank you. We will discuss the practice routine at the next session.' if answered else None,
                replied_by=head.id if answered else None, created_at=submitted,
                updated_at=min(now, submitted + timedelta(hours=2)) if answered else submitted)
            if feedback:
                data = {'child_id': child.id, 'session_id': session.id}
                for user_id in {head.id, session.therapist_id}:
                    notice(user_id, 'feedback:' + feedback.id, 'new session feedback', data, submitted)
                if answered:
                    notice(child.parent_id, 'feedback-reply:' + feedback.id, 'your feedback has a reply', data, feedback.updated_at)

        future = db.query(models.Session).filter_by(center_id=center_id, child_id=child.id, status='scheduled').filter(
            models.Session.scheduled_at > now).order_by(models.Session.scheduled_at, models.Session.id).limit(3).all()
        for index, session in enumerate(future):
            if db.query(models.SessionChangeRequest).filter_by(session_id=session.id, parent_id=child.parent_id, status='pending').first():
                continue
            pending = index < 2
            kind = 'reschedule' if index == 1 else 'cancel'
            row = add(models.SessionChangeRequest, child.id + ':future:' + str(index),
                child_id=child.id, session_id=session.id, parent_id=child.parent_id, kind=kind,
                reason=PREFIX + ('Please consider the same time next week.' if kind == 'reschedule' else 'Our family has a conflicting commitment.'),
                requested_at=aware(session.scheduled_at) + timedelta(days=7) if kind == 'reschedule' else None,
                status='pending' if pending else 'declined',
                resolution=None if pending else PREFIX + 'Alternative dates need discussion; the original booking remains unchanged.',
                resolved_by=None if pending else head.id,
                created_at=now - timedelta(days=1, minutes=child_index * 3 + index), updated_at=now)
            if row:
                data = {'child_id': child.id, 'session_id': session.id}
                notice(head.id, 'change:' + row.id, 'session change requested', data, now)
                if not pending:
                    notice(child.parent_id, 'change-decision:' + row.id, 'session change declined', data, now)

        cancelled = db.query(models.Session).filter_by(center_id=center_id, child_id=child.id, status='cancelled').order_by(
            models.Session.scheduled_at.desc(), models.Session.id).first()
        if cancelled:
            # Historical acceptance points to an ALREADY cancelled booking; never cancels a live booking.
            accepted = add(models.SessionChangeRequest, child.id + ':accepted-cancel',
                child_id=child.id, session_id=cancelled.id, parent_id=child.parent_id, kind='cancel',
                reason=PREFIX + 'Historical family cancellation example.', requested_at=None, status='accepted',
                resolution=PREFIX + 'Cancellation agreed; this historical booking is cancelled.', resolved_by=head.id,
                created_at=aware(cancelled.scheduled_at) - timedelta(days=2),
                updated_at=aware(cancelled.scheduled_at) - timedelta(days=1))
            if accepted:
                notice(child.parent_id, 'change-decision:' + accepted.id, 'historical cancellation accepted',
                       {'child_id': child.id, 'session_id': cancelled.id}, now, read=True)

        for index, session in enumerate(completed[:3]):
            if session.follow_up_status != 'none':
                continue  # Preserve every existing/manual follow-up, including resolved ones.
            owner = db.get(models.User, session.therapist_id)
            owner_id = owner.id if owner and owner.role in STAFF else head.id
            session.follow_up_owner = owner_id
            session.follow_up_due = now + timedelta(days=index - 1, hours=child_index % 4)
            session.follow_up_status = 'resolved' if index == 2 else 'open'
            session.follow_up_resolution = PREFIX + 'Practice instructions discussed with the caregiver.' if index == 2 else None
            session.updated_at = now
            created['session_follow_ups'] += 1
            notice(owner_id, 'follow:' + session.id, 'session follow-up',
                   {'child_id': child.id, 'session_id': session.id}, now, read=index == 2)

        assessment = db.query(models.Assessment).filter_by(center_id=center_id, child_id=child.id, is_complete=True).order_by(
            models.Assessment.date.desc(), models.Assessment.id).first()
        authors = [db.get(models.User, s.therapist_id) for s in completed]
        author = next((user for user in authors if user and user.role in STAFF
                       and user.center_id == center_id and user.deleted_at is None), head)
        for index, (kind, status, days) in enumerate([('monthly', 'published', 28), ('weekly', 'published', 7), ('weekly', 'draft', 7)]):
            review = add(models.Review, child.id + ':' + str(index), child_id=child.id, review_type=kind,
                created_by=author.id, period_start=now - timedelta(days=days), period_end=now - timedelta(days=index + 1, hours=1),
                text_observations=PREFIX + 'Simulated care-team review of the synthetic assessments and practice records. Practice length and caregiver questions will be discussed; this is not a measured clinical finding.',
                admin_notes=PREFIX + 'Internal rehearsal note; not for the parent projection.', video_ids=[],
                assessment_id=assessment.id if assessment else None, status=status,
                created_at=now - timedelta(days=index + 1), updated_at=now - timedelta(hours=index + 1))
            if review and status == 'published':
                notice(child.parent_id, 'review:' + review.id, 'a progress review is available',
                       {'child_id': child.id, 'review_id': review.id}, now)
        if dietician:
            status = ['requested', 'accepted', 'in_progress', 'completed', 'declined'][child_index % 5]
            request = add(models.DietRequest, child.id, child_id=child.id, requested_by=head.id,
                requested_by_role=head.role, assigned_dietician_id=None if status == 'requested' else dietician.id,
                reason=PREFIX + 'Discuss the existing meal routine and caregiver questions.', status=status,
                notes=PREFIX + 'Nutrition coordination example; existing published care plans remain unchanged.',
                created_at=now - timedelta(days=2), updated_at=now - timedelta(hours=1))
            if request:
                notice(dietician.id, 'diet:' + request.id, 'nutrition request',
                       {'child_id': child.id, 'diet_request_id': request.id}, now)
    db.flush()
    add(models.SystemSetting, 'manifest', key='sdg_workflows_manifest',
        value={'synthetic': True, 'version': 1, 'as_of': now.isoformat(),
               'purpose': 'Linked, fictional reviews/feedback/change/follow-up/nutrition scenarios; no real clinical findings.'},
        updated_by=head.id, created_at=now, updated_at=now)
    db.flush()
    return {'before': before, 'after': workflow_counts(db, center_id), 'created': dict(created)}
