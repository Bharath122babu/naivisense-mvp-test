"""Versioned refinement of the marked fictional cohort to current care contracts.

Regular accounts and IDs survive. Provenance belongs in the SDG manifest and AI
context, rather than repeated placeholder prose in every visible record.
"""
from collections import Counter
from datetime import datetime, time, timedelta, timezone
import hashlib
import json
import random
from zoneinfo import ZoneInfo

from .. import models
from ..routers.children import _validate_care_context
from ..routers.plans import _validate_home, _validate_diet
from ..schema_version import CURRENT_REVISION
from .center_time import aware
from .plan_schedule import occurrence_start, scheduled_on
from .synthetic_workflows import _guard, _id, workflow_counts

ZONE = ZoneInfo('Asia/Kolkata')
VERSION = 2
DOMAINS = {
    'attention_score': ['attention'],
    'communication_score': ['social_communication', 'receptive_language', 'expressive_language'],
    'motor_score': ['fine_motor', 'gross_motor'],
    'behavior_score': ['emotional_regulation', 'behavioral'],
}
ACTIVITIES = {
    'speech': ['Picture choices during play', 'Requesting a preferred item', 'Shared story and turn taking'],
    'ot': ['Supported dressing routine', 'Grasp and release play', 'Two-step tabletop task'],
    'sensory_integration': ['Predictable movement break', 'Choice of quiet play materials', 'Transition with a visual cue'],
    'special_ed': ['Short matching activity', 'Supported reading practice', 'Number sorting with familiar objects'],
    'special_education': ['Short matching activity', 'Supported reading practice', 'Number sorting with familiar objects'],
    'aba': ['Choice making within play', 'Practice asking for a break', 'Visual routine and turn taking'],
    'behavior': ['Choice making within play', 'Practice asking for a break', 'Visual routine and turn taking'],
    'physical': ['Supported reach during play', 'Supported position changes', 'Caregiver handling practice'],
    'physiotherapy': ['Supported reach during play', 'Supported position changes', 'Caregiver handling practice'],
}
FEEDBACK = {
    1: ['We left without clear instructions for home practice.', 'There was too little time to discuss our questions.'],
    2: ['The activity was difficult to fit into our home routine.', 'We needed more explanation before trying the activity.'],
    3: ['Some instructions helped, but we would like a shorter practice routine.', 'The session was useful; please clarify what to focus on this week.'],
    4: ['The demonstration helped us understand the practice routine.', 'We could try the short activity at home and knew when to take a break.'],
    5: ['Our questions were answered and the next steps were clear.', 'The session felt well paced and the home instructions were easy to follow.'],
}


def _seed(value):
    return int(hashlib.sha256(value.encode()).hexdigest()[:12], 16)


def _fictional_log(log):
    return str(log.notes or '').startswith(('Synthetic caregiver completion', 'Synthetic meal completion'))


def _remove_log(db, log, kind):
    for verification in db.query(models.Verification).filter_by(log_id=log.id, log_type=kind):
        db.delete(verification)
    db.delete(log)


def refine_sdg(db, center_id, *, as_of=None):
    head, children = _guard(db, center_id)
    manifest = db.query(models.SystemSetting).filter_by(center_id=center_id, key='sdg_manifest').one()
    now = aware(as_of or datetime.now(timezone.utc))
    db.info['actor_id'] = head.id
    feedback_changes = _vary_feedback(db, center_id, manifest)
    if (manifest.value or {}).get('refinement_version') == VERSION:
        db.flush()
        return {'already_refined': not bool(feedback_changes), 'changed':{'feedback_examples_varied':feedback_changes} if feedback_changes else {}, 'counts': workflow_counts(db, center_id)}
    db.info['actor_id'] = head.id
    changed = Counter()
    changed['feedback_examples_varied'] = feedback_changes
    owner = db.get(models.User, hashlib.sha256('naivisense-sdg-v1:synthetic_platform_owner'.encode()).hexdigest()[:24])
    if owner and owner.name in {'Admin', 'Synthetic Demo Owner'}:
        owner.name = 'Arjun Rao'
    child_ids = {c.id for c in children}
    # Validate relationships before changing any records; never borrow another centre's data.
    for session in db.query(models.Session).filter_by(center_id=center_id):
        actor = db.get(models.User, session.therapist_id)
        if session.child_id not in child_ids or not actor or actor.center_id != center_id:
            raise ValueError('SDG session relationships require reconciliation before refinement')
    for profile in db.query(models.TherapistProfile).filter_by(center_id=center_id):
        assigned = db.query(models.Child).join(models.ChildTherapist, models.ChildTherapist.child_id == models.Child.id).filter(
            models.ChildTherapist.therapist_id == profile.user_id, models.Child.center_id == center_id).all()
        if not assigned:
            assigned = children  # Specialists supervise the current centre cohort.
        profile.conditions_handled = sorted({d for c in assigned for d in c.diagnosis})
        profile.age_groups = ['Early childhood', 'School age']
        profile.organization_name = db.get(models.CenterProfile, center_id).center_name
        profile.workplace_type = 'clinic'
        changed['clinician_profiles'] += 1

    for child_index, child in enumerate(children):
        rng = random.Random(_seed(child.id + ':refinement-v2'))
        parent = db.get(models.User, child.parent_id)
        if child.birth_date is None:
            birth = aware(child.dob).astimezone(ZONE).date() - timedelta(days=25 + _seed(child.id) % 240)
            child.birth_date = birth
            child.dob = datetime.combine(birth, time(), ZONE).astimezone(timezone.utc)
        child.emergency_contact = {'name': parent.name, 'phone': parent.phone, 'relationship': 'Parent'}
        child.home_context = {**(child.home_context or {}), 'primary_caregiver': parent.name,
            'screen_time_hours': [0.5, 1.0, 1.5][child_index % 3],
            'play_type': ['guided', 'alone', 'group'][child_index % 3],
            'parent_involvement': 'high' if child_index % 3 else 'medium'}
        child.medical = {**(child.medical or {}), 'birth_history': 'normal',
            'milestones_delay': True, 'hearing_issues': False, 'vision_issues': False,
            'current_medications': (child.medical or {}).get('medications', [])}
        child.functional_baseline = {
            'communication_level': 'phrases' if child_index % 3 else 'single_words',
            'attention_span_mins': 5 + child_index % 6,
            'social_interaction': 'parallel' if child_index % 2 else 'interactive',
            'motor_skills': 'low' if 'cerebral palsy' in child.diagnosis else 'medium',
            'behavior_pattern': 'mixed' if child_index % 3 else 'calm',
        }
        child.previous_therapy = {'had_therapy': child_index % 3 != 0,
            'types': list(child.therapy_targets[:2]) if child_index % 3 else [],
            'duration_months': [0, 4, 8][child_index % 3],
            'progress_noted': 'Family can describe the current practice routine.' if child_index % 3 else 'First coordinated care programme.'}
        goals = db.query(models.Goal).filter_by(child_id=child.id).order_by(models.Goal.created_at, models.Goal.id).all()
        child.goals_context = {'priorities': [g.title for g in goals[:3]], 'timeline_months': 3}
        child.intake_schema_versions = {key: 1 for key in ('medical', 'emergency_contact', 'home_context',
            'functional_baseline', 'previous_therapy', 'goals', 'nutrition_profile', 'consent_record')}
        _validate_care_context({key: getattr(child, 'goals_context' if key == 'goals' else key)
                               for key in child.intake_schema_versions})
        child.updated_at = now
        changed['child_intakes'] += 1
        for index, goal in enumerate(goals):
            if goal.status in {'active', 'accepted', 'pending'} and aware(goal.target_date) < now:
                goal.target_date = now + timedelta(days=21 + index * 7)
                goal.updated_at = now

        assessments = db.query(models.Assessment).filter_by(child_id=child.id).order_by(models.Assessment.date).all()
        sessions = db.query(models.Session).filter_by(child_id=child.id).order_by(models.Session.scheduled_at).all()
        for index, session in enumerate(sessions):
            session.created_at = min(aware(session.scheduled_at) - timedelta(days=2), now - timedelta(days=2))
            session.updated_at = min(now, max(aware(session.created_at), aware(session.end_at)))
            attendance = db.query(models.Attendance).filter_by(session_id=session.id).first()
            if session.status == 'cancelled' and attendance and attendance.status == 'absent':
                cancellation = db.query(models.SessionChangeRequest).filter_by(session_id=session.id, status='accepted', kind='cancel').first()
                if cancellation:
                    db.delete(attendance)  # A cancellation is not a missed attendance.
                else:
                    session.status = 'no_show'
                    session.outcome_reason = 'Family did not attend; the care team will confirm the next appointment.'
                    attendance.marked_by = session.therapist_id
                changed['attendance_outcomes'] += 1
            if session.status != 'completed' or not (session.notes or {}).get('synthetic_generated'):
                continue
            eligible = [a for a in assessments if aware(a.date) <= aware(session.scheduled_at)]
            assessment = eligible[-1] if eligible else None
            values = dict(session.notes)
            for field, domains in DOMAINS.items():
                measured = [assessment.domain_scores[d] for d in domains
                            if assessment and assessment.domain_scores.get(d) is not None]
                values[field] = max(0, min(10, round(sum(measured) / len(measured) / 10 + rng.choice([-1, 0, 0, 1])))) if measured else None
            activities = ACTIVITIES.get(session.type, ['Shared play with choices', 'A short supported routine', 'Caregiver practice and questions'])
            chosen = activities[index % len(activities)]
            values.update(activities=[chosen, activities[(index + 1) % len(activities)]],
                what_worked=['A clear choice before starting', 'A demonstration followed by time to respond', 'A short break between activities'][index % 3],
                what_didnt_work=['Long instructions needed to be shortened', 'The second activity was paused when attention reduced', 'Changing materials too quickly interrupted participation'][index % 3],
                homework=f'Try {chosen.lower()} in one familiar routine; keep practice brief and stop if uncomfortable.',
                notes=f'{child.nickname or child.name.split()[0]} took part in {chosen.lower()}. The caregiver practised the same routine and discussed how to use it at home.',
                score_provenance='fictional_scenario', synthetic_generated=True,
                synthetic_unassessed_domains=[field for field in DOMAINS if values[field] is None])
            values.pop('synthetic_proxy_domains', None)
            session.notes = values
            session.notes_published = index % 7 != 0
            changed['session_notes'] += 1

        previous_plan = db.query(models.HomePlan).filter_by(child_id=child.id, is_active=True).one()
        tasks = []
        for index, task in enumerate(previous_plan.tasks[:3]):
            tasks.append({**task, 'duration_min': 4 + index, 'target_count': 1,
                'frequency': 'weekly' if index == 2 else 'daily',
                'days_of_week': ['sat'] if index == 2 else [],
                'goals': [goals[min(index, len(goals)-1)].title] if goals else [],
                'benefits': ['Practice the agreed care-team goal within a familiar routine.']})
        start = datetime.combine(now.astimezone(ZONE).date() - timedelta(days=7), time(), ZONE).astimezone(timezone.utc)
        # Current contracts forbid editing instructions already linked to logs.
        # Replace the active plan and retain its original instructions in history.
        previous_plan.is_active = False
        previous_plan.retired_at = start
        previous_plan.end_date = start - timedelta(microseconds=1)
        db.flush()
        active = models.HomePlan(id=hashlib.sha256((child.id + ':home-v2').encode()).hexdigest()[:24],
            center_id=center_id, child_id=child.id, therapist_id=previous_plan.therapist_id,
            title='Home practice: a manageable routine',
            description=f'A short home routine for {child.nickname or child.name.split()[0]}, agreed with the caregiver.',
            tasks=tasks, start_date=start, end_date=now+timedelta(days=28), is_active=True,
            general_guidelines=previous_plan.general_guidelines, dos=previous_plan.dos, donts=previous_plan.donts,
            caregiver_instructions=previous_plan.caregiver_instructions, safety=previous_plan.safety,
            notes='Choose a comfortable time. Record completion and ask the care team if the routine needs adapting.',
            created_at=start, updated_at=start)
        db.add(active); db.flush()
        _new_home_logs(db, child, active, now, rng)
        changed['replacement_home_plans'] += 1
        plans = db.query(models.HomePlan).filter_by(child_id=child.id).all()
        for plan in plans:
            if not plan.is_active and plan.retired_at is None:
                plan.retired_at = min(aware(plan.end_date), active.start_date)
            _validate_home({**{key: getattr(plan, key) for key in ('title','description','general_guidelines','dos','donts',
                'caregiver_instructions','safety','notes','tasks')}, 'start_date': aware(plan.start_date).isoformat(),
                'end_date': aware(plan.end_date).isoformat()}, child.id)
            _refine_logs(db, child, plan, 'home', now, changed)
        for plan in db.query(models.DietPlan).filter_by(child_id=child.id):
            if plan.is_active:
                plan.end_date = now + timedelta(days=28)
            _validate_diet({**{key: getattr(plan, key) for key in ('title','description','general_guidelines','dos','donts',
                'caregiver_instructions','safety','notes','meals')}, 'start_date': aware(plan.start_date).isoformat(),
                'end_date': aware(plan.end_date).isoformat()})
            _refine_logs(db, child, plan, 'diet', now, changed)

        for review in db.query(models.Review).filter_by(child_id=child.id):
            if not review.text_observations.startswith('Synthetic demo: '):
                continue
            eligible = [a for a in assessments if aware(a.date) <= aware(review.period_end)]
            review.assessment_id = eligible[-1].id if eligible else None
            period_sessions = [s for s in sessions if s.status == 'completed' and aware(review.period_start) <= aware(s.scheduled_at) <= aware(review.period_end)]
            review.text_observations = f'{child.nickname or child.name.split()[0]} attended {len(period_sessions)} recorded sessions during this review period. The care team discussed the current goals, home routine and caregiver questions. Continue the agreed plan and review the next steps at the scheduled appointment.'
            review.admin_notes = 'Internal review: confirm the next assessment date and discuss any unfinished follow-ups.'
        for request in db.query(models.DietRequest).filter_by(child_id=child.id):
            if request.reason.startswith('Synthetic demo: '):
                request.reason = f'Please review {child.nickname or child.name.split()[0]}’s meal routine and the caregiver’s questions about the existing plan.'
                request.notes = {'requested':'Awaiting dietician review.', 'accepted':'Review accepted; caregiver questions collected.',
                    'in_progress':'Reviewing the recorded meal routine with the caregiver.', 'completed':'Caregiver questions discussed; continue the agreed plan.',
                    'declined':'A new nutrition review is not required at present; discuss changes with the care team.'}[request.status]

    proposed = []
    for row in db.query(models.SessionChangeRequest).filter_by(center_id=center_id).order_by(models.SessionChangeRequest.id):
        if row.status == 'pending' and row.kind == 'reschedule' and row.reason.startswith('Synthetic demo: '):
            session = db.get(models.Session, row.session_id)
            row.requested_at = _available_time(db, head, session, now, proposed)
            row.reason = 'Please consider the suggested time. We can keep the original booking until a change is agreed.'
            proposed.append((session.therapist_id, session.child_id, row.requested_at,
                             row.requested_at + timedelta(minutes=session.duration_min)))
            changed['conflict_free_change_requests'] += 1
        for field in ('reason', 'resolution'):
            value = getattr(row, field)
            if value and value.startswith('Synthetic demo: '):
                setattr(row, field, value.removeprefix('Synthetic demo: '))
    for row in db.query(models.Session).filter_by(center_id=center_id):
        if row.follow_up_resolution and row.follow_up_resolution.startswith('Synthetic demo: '):
            row.follow_up_resolution = row.follow_up_resolution.removeprefix('Synthetic demo: ')
    # Keep the inbox useful: old read notifications remain history; current items
    # are reachable without hundreds of indistinguishable unread placeholders.
    for row in db.query(models.Notification).filter_by(center_id=center_id):
        if (row.data or {}).get('synthetic') is True:
            row.title = row.title.removeprefix('Synthetic demo: ').capitalize()
            row.body = 'Open the linked record to see the details and any next action.'
            row.read = row.read or aware(row.created_at) < now - timedelta(days=7)
    from ..security import encrypt_secret
    for actor in db.query(models.User).filter(models.User.center_id == center_id, models.User.role.in_(['therapist','lead_therapist'])):
        session = db.query(models.Session).filter_by(therapist_id=actor.id, status='scheduled').filter(models.Session.scheduled_at > now).order_by(models.Session.scheduled_at).first()
        if session and not db.query(models.SessionNoteDraft).filter_by(session_id=session.id, actor_id=actor.id).first():
            child = db.get(models.Child, session.child_id)
            payload = {'notes':f'Preparation: discuss {child.nickname or child.name.split()[0]}’s home routine and caregiver questions before choosing the session activities.',
                       'attention_score':None,'communication_score':None,'motor_score':None,'behavior_score':None}
            db.add(models.SessionNoteDraft(center_id=center_id, child_id=child.id, session_id=session.id, actor_id=actor.id,
                content_encrypted=encrypt_secret(json.dumps(payload)), created_at=now, updated_at=now))
            changed['private_preparation_drafts'] += 1
    db.flush()
    from .sdg_quality import schema_fingerprint
    manifest.value = {**manifest.value, 'refinement_version': VERSION, 'schema_revision': CURRENT_REVISION,
        'model_shape_sha256':schema_fingerprint(),
        'refined_at': now.isoformat(), 'birth_dates': 'Fictional dates, distributed within the supplied age ranges.',
        'session_scores': 'Fictional variation using only prior assessed domains; unassessed domains remain null.',
        'provenance': 'All cohort identities and care records are fictional. No real clinical measurements, provider outputs, consent approvals or external transactions are asserted.',
        'care_log_window_days': 28, 'active_home_tasks': 3,
        'external_services': 'No fabricated AI replies, provider calls, payment gateway IDs or scanned media.'}
    manifest.updated_at = now
    db.flush()
    return {'already_refined': False, 'changed': dict(changed), 'counts': workflow_counts(db, center_id)}


def _refine_logs(db, child, plan, kind, now, changed):
    cls, link, item_key, items = (models.HomeTaskLog, 'home_plan_id', 'task_id', plan.tasks) if kind == 'home' else (models.MealLog, 'diet_plan_id', 'meal_id', plan.meals)
    lookup = {str(item[item_key]): item for item in items}
    seen_occurrences = set()
    for log in db.query(cls).filter(getattr(cls, link) == plan.id).order_by(cls.log_date, cls.id).all():
        if not _fictional_log(log):
            continue  # Preserve manually submitted records.
        item = lookup.get(getattr(log, item_key))
        stale = log.log_date < now.astimezone(ZONE).date() - timedelta(days=27) or log.log_date > aware(plan.end_date).astimezone(ZONE).date()
        occurrence = (getattr(log, item_key), occurrence_start(item, log.log_date)) if item else None
        if not item or stale or occurrence in seen_occurrences or not scheduled_on(item, log.log_date):
            _remove_log(db, log, kind)
            changed['repetitive_logs_removed'] += 1
            continue
        hour = {'morning':8, 'afternoon':16, 'evening':19}.get(item.get('time_of_day'), 19)
        logged = datetime.combine(log.log_date, time(hour), ZONE).astimezone(timezone.utc)
        if logged > now:
            _remove_log(db, log, kind)
            changed['future_logs_removed'] += 1
            continue
        seen_occurrences.add(occurrence)
        log.logged_at = logged
        log.created_at = logged
        log.notes = ['We tried the agreed routine with a short break.', 'Completed with caregiver support.',
                     'A shorter practice worked better today.'][_seed(log.id) % 3] if kind == 'home' else ['Followed the planned meal routine.', 'Accepted part of the planned meal; recorded for discussion.', 'Meal completed with the usual caregiver support.'][_seed(log.id) % 3]
        verification = db.query(models.Verification).filter_by(log_id=log.id, log_type=kind).first()
        if verification:
            if logged > now - timedelta(days=2):
                verification.status = 'pending'; verification.verified_by = None; verification.verified_at = None
            elif verification.status != 'pending':
                verification.verified_at = min(now, logged + timedelta(days=1))
            else:
                verification.verified_at = None; verification.verified_by = None
            verification.remarks = {'approved':'Completion record reviewed.', 'rejected':'Please clarify what was completed before this can be verified.', 'pending':'Awaiting care-team review.'}[verification.status]
            verification.created_at = logged
            verification.updated_at = verification.verified_at or logged
            log.updated_at = verification.updated_at
        changed['care_logs_refined'] += 1


def _new_home_logs(db, child, plan, now, rng):
    from .sdg_seed import _verification
    start = aware(plan.start_date).astimezone(ZONE).date()
    seen_occurrences = set()
    for offset in range(8):
        day = start + timedelta(days=offset)
        for task in plan.tasks:
            occurrence = (task['task_id'], occurrence_start(task, day))
            if occurrence in seen_occurrences or not scheduled_on(task, day):
                continue
            logged = datetime.combine(day, time({'morning':8,'afternoon':16,'evening':19}[task['time_of_day']]), ZONE).astimezone(timezone.utc)
            if logged > now or rng.random() > .78:
                continue
            seen_occurrences.add(occurrence)
            log = models.HomeTaskLog(id=hashlib.sha256((plan.id+task['task_id']+day.isoformat()).encode()).hexdigest()[:24],
                center_id=child.center_id, home_plan_id=plan.id, child_id=child.id, task_id=task['task_id'],
                log_date=day, logged_by=child.parent_id, status='completed', logged_at=logged,
                notes='Synthetic caregiver completion generated for the revised routine.', created_at=logged, updated_at=logged)
            db.add(log); db.flush()
            _verification(db, log, 'home', plan.therapist_id, now, rng)


def _available_time(db, head, session, now, proposed):
    from ..routers.sessions import _validate_conflict, _availability
    from ..errors import AppError
    availability = db.query(models.SessionTiming).filter_by(therapist_id=session.therapist_id, mode=session.mode).all()
    for offset in range(1, 22):
        day = now.astimezone(ZONE).date() + timedelta(days=offset)
        for slot in availability:
            if slot.day != (day.weekday()+1) % 7:
                continue
            start = datetime.combine(day, time.fromisoformat(slot.from_time), ZONE).astimezone(timezone.utc)
            latest = datetime.combine(day, time.fromisoformat(slot.to_time), ZONE).astimezone(timezone.utc)
            while start + timedelta(minutes=session.duration_min) <= latest:
                end = start + timedelta(minutes=session.duration_min)
                if not any((tid == session.therapist_id or cid == session.child_id) and start < other_end and end > other_start
                           for tid,cid,other_start,other_end in proposed):
                    try:
                        _availability(db,head,session.therapist_id,start,end,mode=session.mode)
                        _validate_conflict(db,session.therapist_id,session.child_id,start,end,exclude=session.id)
                        return start
                    except AppError:
                        pass
                start += timedelta(minutes=15)
    raise ValueError('No valid synthetic rescheduling example fits current availability')


def _vary_feedback(db, center_id, manifest):
    if (manifest.value or {}).get('feedback_variation_version') == 1:
        return 0
    changed = 0
    for row in db.query(models.SessionFeedback).filter_by(center_id=center_id):
        # Only the generator's own stable IDs are owned by this refinement.
        if row.id != _id('session_feedback',center_id,row.session_id+':'+row.parent_id):
            continue
        draw = _seed(row.id + ':experience-v2') % 100
        row.rating = 1 if draw < 4 else 2 if draw < 12 else 3 if draw < 30 else 4 if draw < 70 else 5
        variants = FEEDBACK[row.rating]
        row.comment = variants[_seed(row.id) % len(variants)]
        if row.reply:
            row.reply = 'Thank you for raising this. We will clarify the instructions and agree a manageable routine with you.' if row.rating <= 3 else 'Thank you. We will review the home routine together at the next session.'
            session = db.get(models.Session,row.session_id)
            actor = db.get(models.User,session.therapist_id)
            if actor and actor.role in {'therapist','lead_therapist'}:
                row.replied_by = actor.id
        changed += 1
    manifest.value = {**manifest.value,'feedback_variation_version':1}
    return changed
