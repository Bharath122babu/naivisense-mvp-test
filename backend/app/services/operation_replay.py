"""Read-only authorization of committed operation results; never rerun commands."""
from datetime import datetime, timezone
import hashlib
from urllib.parse import parse_qs, urlsplit

from .. import models
from ..errors import AppError
from ..serializers import iso
from ..tenancy import center_id_for, ensure_same_center_user, get_child


def _deny():
    raise AppError(403, 'OPERATION_RESULT_RESTRICTED',
                   'This saved result is no longer accessible. Refresh the record; do not resubmit the action.')


def _target(path, payload):
    """Resolve only reviewed contracts from trusted, committed server results."""
    endpoint = path.removeprefix('/api/v1/')
    base = endpoint.split('/')[0]
    mapping = {
        'children': (models.Child, {'center_head'}),
        'payments': (models.Payment, {'center_head', 'parent'}),
        'videos': (models.Video, {'parent', 'therapist', 'clinical_psychologist', 'center_head'}),
        'sessions': (models.Session, {'therapist', 'center_head'}),
        'alerts': (models.Alert, {'parent', 'therapist', 'clinical_psychologist'}),
        'concerns': (models.Concern, {'parent', 'therapist', 'clinical_psychologist'}),
        'goals': (models.Goal, {'therapist', 'center_head', 'lead_therapist'}),
        'reviews': (models.Review, {'therapist', 'center_head', 'lead_therapist'}),
        'diet-requests': (models.DietRequest, {'therapist', 'center_head'}),
        'notifications': (models.Notification, {'center_head'}),
        'assessments': (models.Assessment, {'therapist'}),
        'home-plans': (models.HomePlan, {'therapist'}),
        'diet-plans': (models.DietPlan, {'therapist', 'dietician'}),
    }
    value = payload
    if base == 'chatbot' and endpoint.endswith('/messages'):
        cls, roles = models.ChatMessage, {'parent','center_head','therapist','lead_therapist','dietician','clinical_psychologist'}
    elif base == 'users':
        roles = {'platform_admin'} if endpoint == 'users/center-heads' else {'center_head'}
        if endpoint == 'users/me/photo':
            roles = {'platform_admin', 'center_head', 'parent', 'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'}
        value = payload.get('user', payload)
        cls = models.User
    elif endpoint.endswith('/feedback'):
        cls, roles = models.SessionFeedback, {'parent'}
    elif endpoint.endswith('/change-requests'):
        cls, roles = models.SessionChangeRequest, {'parent'}
    elif endpoint.endswith('/ai-draft'):
        cls = models.AiDraft
        roles = {'therapist', 'lead_therapist'} if base == 'home-plans' else {'therapist', 'dietician'}
    elif base == 'ai':
        from ..routers.ai_rag import GENS
        name = endpoint.split('/')[-1]
        roles = {'therapist'} if name == 'plan' else GENS.get(name, (None, None, None, set()))[3]
        cls = models.AiDraft
    else:
        cls, roles = mapping.get(base, (None, set()))
    ident = value.get('_id') or value.get('id') if isinstance(value, dict) else None
    if cls is None or not ident or not roles:
        _deny()
    return cls, ident, roles


def descriptor(db, actor, path, payload):
    cls, ident, roles = _target(path, payload)
    if actor.role not in roles:
        _deny()
    row = db.get(cls, ident)
    if row is None:
        _deny()
    result = {'version': 1, 'path': path, 'actor_role': actor.role,
              'resource': cls.__tablename__, 'id': ident,
              'updated_at': iso(getattr(row, 'updated_at', None))}
    link = payload.get('invite_url')
    if link:
        raw = parse_qs(urlsplit(link).fragment.partition('?')[2]).get('token', [None])[0]
        if not raw:
            _deny()
        result['invitation_hash'] = hashlib.sha256(raw.encode()).hexdigest()
    return result


def authorize(db, actor, path, payload, saved=None):
    cls, ident, roles = _target(path, payload)
    if actor.role not in roles:
        _deny()
    # Legacy invitation-bearing rows do not contain a grant snapshot. Do not
    # disclose credentials through a default-allow compatibility path.
    if saved is None and payload.get('invite_url'):
        _deny()
    row = db.get(cls, ident)
    if row is None or getattr(row, 'deleted_at', None) is not None:
        _deny()
    if saved is not None and (saved.get('version') != 1 or saved.get('path') != path
            or saved.get('actor_role') != actor.role or saved.get('resource') != cls.__tablename__
            or saved.get('id') != ident or saved.get('updated_at') != iso(getattr(row, 'updated_at', None))):
        _deny()
    if cls is models.ChatMessage:
        from ..routers.ai_rag import _thread
        _thread(db,actor,row.thread_id)
        return
    if cls is models.User:
        if path == '/api/v1/users/me/photo':
            if row.id != actor.id:
                _deny()
        elif path == '/api/v1/users/center-heads':
            if row.role != 'center_head':
                _deny()
        else:
            ensure_same_center_user(db, actor, row.id)
    else:
        if row.center_id != center_id_for(actor):
            _deny()
        if cls is models.Child:
            get_child(db, actor, row.id)
        elif getattr(row, 'child_id', None):
            get_child(db, actor, row.child_id)
        if cls is models.Session and actor.role == 'therapist' and row.therapist_id != actor.id:
            _deny()
        if cls in {models.SessionFeedback, models.SessionChangeRequest, models.Payment}:
            ensure_same_center_user(db, actor, row.parent_id, {'parent'})
            if actor.role == 'parent' and row.parent_id != actor.id:
                _deny()
        if cls is models.Notification:
            ensure_same_center_user(db, actor, row.user_id)
        if cls is models.Video and actor.role == 'parent' and row.uploaded_by != actor.id and row.visibility != 'parent_visible':
            _deny()
    if saved and saved.get('invitation_hash'):
        token = db.query(models.Invitation).filter_by(token_hash=saved['invitation_hash'], user_id=row.id).first()
        if not token or token.used_at is not None:
            _deny()
        expires = token.expires_at.replace(tzinfo=timezone.utc) if token.expires_at.tzinfo is None else token.expires_at
        if expires <= datetime.now(timezone.utc) or row.password_hash != '!invite':
            _deny()
