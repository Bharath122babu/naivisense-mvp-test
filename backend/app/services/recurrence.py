"""Reserve the next real assignment slot inside the caller's transaction.

No provider requests or commits: bookings, Calendar intent, notices and cache
invalidations either persist together or roll back with the originating write.
"""
from datetime import datetime, time, timedelta, timezone

from .. import models
from ..config import get_settings
from ..errors import AppError
from ..serializers import iso
from ..tenancy import get_child
from .center_time import aware, center_zone

LOOKAHEAD_DAYS = 42
MAX_CANDIDATES = 128


def _starts(assignment, zone, now, duration):
    """Sunday-zero local schedules; skip nonexistent DST wall-clock times."""
    first = now.astimezone(zone).date()
    candidates = set()
    for offset in range(LOOKAHEAD_DAYS + 1):
        try:
            day = first + timedelta(days=offset)
        except OverflowError:
            break
        weekday = (day.weekday() + 1) % 7
        for slot in assignment.schedule or []:
            if not isinstance(slot, dict) or not isinstance(slot.get('days'), list):
                continue
            if weekday not in slot.get('days', []):
                continue
            try:
                local = datetime.combine(day, time.fromisoformat(slot['from_time']), zone)
                finish = datetime.combine(day, time.fromisoformat(slot['to_time']), zone)
                start = local.astimezone(timezone.utc)
                end = start + timedelta(minutes=duration)
                if start <= now or end > finish.astimezone(timezone.utc):
                    continue
                # A spring-forward time can be attached to ZoneInfo but does not
                # exist; never silently move an approved routine by an hour.
                if start.astimezone(zone).replace(tzinfo=None) != local.replace(tzinfo=None):
                    continue
                mode = slot['enrollment_mode']
                if mode not in {'online', 'offline'}:
                    continue
                candidates.add((start, end, mode))
            except (KeyError, TypeError, ValueError, OverflowError):
                # Historical malformed schedules remain visible for correction.
                continue
    return sorted(candidates)[:MAX_CANDIDATES]


def ensure_next_sessions(db, child, actor, *, now=None):
    """Return explicit scheduled/existing/blocked results for each assignment.

    Every booking path locks child before clinician. Sorted clinician locks also
    serialize competing recurrences across children and multiple assignments.
    Existing manually booked future/ongoing sessions satisfy the routine.
    """
    if not get_settings().auto_schedule_recurring_sessions:
        return {'status': 'disabled', 'assignments': []}
    from ..routers.sessions import (
        _availability, _notify_session, _queue_calendar, _queue_session_event,
        _validate_conflict,
    )
    db.flush()
    child = get_child(db, actor, child.id, True)
    now = aware(now or datetime.now(timezone.utc))
    assignments = db.query(models.ChildTherapist).filter_by(child_id=child.id).order_by(
        models.ChildTherapist.therapist_id, models.ChildTherapist.therapy_type).all()
    ids = sorted({a.therapist_id for a in assignments})
    clinicians = {u.id: u for u in db.query(models.User).filter(
        models.User.id.in_(ids)).order_by(models.User.id).with_for_update().populate_existing()}
    profiles = {p.user_id: p for p in db.query(models.TherapistProfile).filter(
        models.TherapistProfile.user_id.in_(ids)).all()}
    centre = db.get(models.CenterProfile, child.center_id)
    zone = center_zone(db, child.center_id)
    results = []
    for assignment in assignments:
        result = {'therapist_id': assignment.therapist_id, 'type': assignment.therapy_type}
        results.append(result)
        clinician = clinicians.get(assignment.therapist_id)
        if (not clinician or clinician.deleted_at is not None or
                clinician.center_id != child.center_id or clinician.role not in {'therapist', 'lead_therapist'} or
                not centre or centre.status != 'active'):
            result.update(status='blocked', code='ASSIGNMENT_UNAVAILABLE')
            continue
        existing = db.query(models.Session).filter_by(
            child_id=child.id, therapist_id=clinician.id,
            type=assignment.therapy_type, status='scheduled').filter(
            models.Session.end_at > now).order_by(models.Session.scheduled_at, models.Session.id).first()
        if existing:
            result.update(status='existing', session_id=existing.id, scheduled_at=iso(existing.scheduled_at))
            continue
        profile = profiles.get(clinician.id)
        duration = profile.session_duration if profile else 45
        if not isinstance(duration, int) or not 15 <= duration <= 240:
            result.update(status='blocked', code='INVALID_SESSION_DURATION')
            continue
        reason = 'NO_AVAILABLE_SLOT'
        for start, end, mode in _starts(assignment, zone, now, duration):
            if mode == 'online' and not centre.google_refresh_token_encrypted:
                reason = 'GOOGLE_NOT_CONNECTED'
                continue
            try:
                _availability(db, actor, clinician.id, start, end, mode=mode)
                _validate_conflict(db, clinician.id, child.id, start, end)
            except AppError as error:
                if error.code not in {'OUTSIDE_AVAILABILITY', 'SESSION_CONFLICT', 'UNSUPPORTED_CAPACITY',
                                      'AVAILABILITY_NOT_CONFIGURED'}:
                    raise
                reason = error.code
                continue
            session = models.Session(center_id=child.center_id, child_id=child.id,
                therapist_id=clinician.id, scheduled_at=start, end_at=end,
                type=assignment.therapy_type, mode=mode, duration_min=duration,
                status='scheduled')
            db.add(session)
            db.flush()
            _queue_calendar(db, session)
            db.flush()
            _queue_session_event(db, session)
            _notify_session(db, session, 'scheduled')
            result.update(status='scheduled', session_id=session.id,
                scheduled_at=iso(start), mode=mode, duration_min=duration)
            break
        else:
            result.update(status='blocked', code=reason,
                message=('Connect the centre Google Calendar before booking this online routine.'
                         if reason == 'GOOGLE_NOT_CONNECTED' else
                         'Configure clinician weekly availability before booking the next routine session.'
                         if reason == 'AVAILABILITY_NOT_CONFIGURED' else
                         'No matching free routine slot was found within 42 days; review the schedule.'))
    return {'status': 'attention_required' if any(r['status'] == 'blocked' for r in results) else 'ready',
            'assignments': results, 'lookahead_days': LOOKAHEAD_DAYS}
