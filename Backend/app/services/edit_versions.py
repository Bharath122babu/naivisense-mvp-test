"""Compare a supported client's last-read timestamp under the domain row lock."""
from ..config import get_settings
from ..errors import AppError
from ..validation import parse_dt
from .center_time import aware


def require_edit_version(row,provided):
    settings=get_settings()
    if provided is None:
        if not settings.production_like and not settings.require_edit_versions:return
        raise AppError(428,'EDIT_VERSION_REQUIRED','Refresh this record before editing it')
    if isinstance(provided,str) and provided.startswith('"') and provided.endswith('"'):provided=provided[1:-1]
    if parse_dt(provided,'expected_edit_version')!=aware(row.updated_at):
        raise AppError(409,'EDIT_CONFLICT','This record changed after you opened it. Refresh and compare before saving.')
