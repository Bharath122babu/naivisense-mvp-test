"""Small, private operational logs; no request bodies or exception values."""
from __future__ import annotations
from collections import OrderedDict
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
import json
import logging
import os
from pathlib import Path
import re
import sys
import threading
import time
import traceback

_gate = threading.Lock()
_recent: OrderedDict[tuple, tuple[float, int]] = OrderedDict()
_configured_pid = None
_FILE_PATTERN = re.compile(r'LOG-\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}-\d{6}UTC\.txt')


def _label(value, limit=80):
    return re.sub(r'[^A-Za-z0-9_{}./:+-]', '_', str(value))[:limit]


def failure_details(error):
    """Locations/types are useful; values, source lines and SQL are private."""
    result = {'exception_type': type(error).__name__}
    code = getattr(error, 'code', None)
    if isinstance(code, str) and re.fullmatch(r'[A-Z0-9_]{1,80}', code):
        result['failure_code'] = code
    result['frames'] = [
        {'file': Path(frame.filename).name, 'line': frame.lineno,
         'function': _label(frame.name)}
        for frame in traceback.extract_tb(error.__traceback__)[-8:]
    ]
    cause = getattr(error, 'orig', None) or error.__cause__
    if cause:
        result['cause_type'] = type(cause).__name__
        sqlstate = getattr(cause, 'sqlstate', None)
        if isinstance(sqlstate, str) and re.fullmatch(r'[A-Z0-9]{5}', sqlstate):
            result['sqlstate'] = sqlstate
    return result


class SafeFormatter(logging.Formatter):
    def format(self, record):
        # Never call getMessage/formatException on third-party exceptions.
        data = {
            'time': datetime.fromtimestamp(record.created, timezone.utc).isoformat(),
            'level': record.levelname, 'pid': os.getpid(),
            'code': getattr(record, 'event_code', 'SERVER_RUNTIME_FAILURE'),
            'component': _label(record.name),
        }
        fields = getattr(record, 'safe_fields', None)
        if fields:
            data.update(fields)
        elif record.exc_info and record.exc_info[1]:
            data.update(failure_details(record.exc_info[1]))
        return json.dumps(data, ensure_ascii=True, separators=(',', ':'))


class EssentialFilter(logging.Filter):
    def filter(self, record):
        if record.name.startswith('uvicorn.access'):
            return False
        if hasattr(record, 'event_code'):
            return True
        # Keep server/runtime failures, not routine library chatter.
        if record.levelno < logging.ERROR:
            return False
        if not hasattr(record, '_keeper_admitted'):
            record._keeper_admitted = _admit(('runtime', record.name), 60)[0]
        return record._keeper_admitted


def _admit(key, seconds):
    now = time.monotonic()
    with _gate:
        previous = _recent.pop(key, None)
        if previous and now - previous[0] < seconds:
            _recent[key] = (previous[0], previous[1] + 1)
            return False, 0
        skipped = previous[1] if previous else 0
        _recent[key] = (now, 0)
        while len(_recent) > 128:
            _recent.popitem(last=False)
        return True, skipped


class LogKeeper(logging.Handler):
    """One file per process start, with bounded shared-directory retention.

    Files are opened only for an individual write, under an OS directory lock.
    Other workers can safely trim old files without open-file deletion races.
    A full file starts another timestamped segment; no in-memory log queue.
    """
    def __init__(self, directory, max_bytes=2*1024*1024, max_files=20, max_days=7):
        super().__init__()
        self.directory = Path(directory).resolve()
        self.directory.mkdir(parents=True, exist_ok=True)
        self.max_bytes, self.max_files, self.max_days = max_bytes, max_files, max_days
        with self._disk_lock():
            self.path = self._new_path()

    def _new_path(self):
        instant = datetime.now(timezone.utc)
        while True:
            stamp = instant.strftime('%Y-%m-%d_%H-%M-%S-%fUTC')
            path = self.directory / f'LOG-{stamp}.txt'
            try:
                # Reserve the name even when the OS clock repeats a timestamp.
                with path.open('xb'):
                    pass
                if os.name != 'nt':
                    path.chmod(0o600)
                return path
            except FileExistsError:
                instant += timedelta(microseconds=1)

    @contextmanager
    def _disk_lock(self):
        with (self.directory / '.keeper.lock').open('a+b') as lock:
            lock.seek(0, 2)
            if lock.tell() == 0:
                lock.write(b'0'); lock.flush()
            lock.seek(0)
            if os.name == 'nt':
                import msvcrt
                msvcrt.locking(lock.fileno(), msvcrt.LK_LOCK, 1)
            else:
                import fcntl
                fcntl.flock(lock.fileno(), fcntl.LOCK_EX)
            try:
                yield
            finally:
                lock.seek(0)
                if os.name == 'nt':
                    msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
                else:
                    fcntl.flock(lock.fileno(), fcntl.LOCK_UN)

    def emit(self, record):
        try:
            encoded = (self.format(record) + '\n').encode('utf-8')
            if len(encoded) > self.max_bytes:
                return
            with self._disk_lock():
                if self.path.exists() and self.path.stat().st_size + len(encoded) > self.max_bytes:
                    self.path = self._new_path()
                with self.path.open('ab') as stream:
                    stream.write(encoded)
                if os.name != 'nt':
                    self.path.chmod(0o600)
                candidates = sorted(
                    (p for p in self.directory.glob('LOG-*.txt')
                     if _FILE_PATTERN.fullmatch(p.name) and not p.is_symlink()),
                    key=lambda p: p.stat().st_mtime,
                )
                cutoff = time.time() - self.max_days*86400
                for p in list(candidates):
                    if p != self.path and p.stat().st_mtime < cutoff:
                        p.unlink(); candidates.remove(p)
                excess = max(0, len(candidates) - self.max_files)
                others = [p for p in candidates if p != self.path]
                for p in others[:excess]:
                    p.unlink()
        except OSError:
            # Logging must not crash an API request; console output still works.
            sys.stderr.write('{"code":"LOG_STORAGE_FAILED","component":"log_keeper"}\n')


def configure_logging():
    global _configured_pid
    if _configured_pid == os.getpid():
        return
    formatter, essential = SafeFormatter(), EssentialFilter()
    console = logging.StreamHandler(sys.stderr)
    console.setFormatter(formatter); console.addFilter(essential)
    directory = os.environ.get('LOG_DIR') or str(Path(__file__).resolve().parents[1] / 'logs')
    try:
        keeper = LogKeeper(directory)
    except OSError:
        sys.stderr.write('{"code":"LOG_STORAGE_FAILED","component":"startup"}\n')
        raise RuntimeError('Server log directory is not writable') from None
    keeper.setFormatter(formatter); keeper.addFilter(essential)
    for name in ('naivisense', 'uvicorn', 'uvicorn.error', 'asyncio', 'sqlalchemy.pool'):
        logger = logging.getLogger(name)
        logger.handlers = [console, keeper]
        logger.setLevel(logging.INFO)
        logger.propagate = name == 'naivisense'  # pytest/operators may capture safe events.
    logging.getLogger('uvicorn.access').disabled = True
    _configured_pid = os.getpid()
    log_event('PROCESS_STARTED',component='log_keeper',dedupe=False)


def log_event(code, *, error=None, request=None, component='server', status=None,
              job_kind=None, attempt=None, stage=None, exit_code=None, reason=None, dedupe=True):
    fields = {'summary': {
        'INTERNAL_ERROR': 'Unexpected server failure; inspect the frame locations.',
        'DATABASE_UNAVAILABLE': 'Database connection or capacity is unavailable.',
        'UPSTREAM_TIMEOUT': 'A connected service exceeded its timeout.',
        'UPSTREAM_UNAVAILABLE': 'A connected service could not be reached.',
        'SERVER_STARTED': 'Server initialization completed.',
        'PROCESS_STARTED': 'Process started; operational logging initialized.',
        'SERVER_STOPPED': 'Server shutdown completed.',
        'SERVER_STARTUP_FAILED': 'Server configuration or initialization failed.',
        'SERVER_SHUTDOWN_FAILED': 'Server cleanup failed.',
        'AUDIT_WRITE_FAILED': 'Security audit storage failed.',
        'JOB_FAILED': 'Delivery exhausted retries; inspect the saved job and provider.',
        'JOB_WORKER_FAILED': 'Background worker could not process its next job.',
        'MIGRATION_FAILED': 'Database migration or role setup failed.',
        'MIGRATIONS_COMPLETE': 'Migration and database role setup completed.',
        'DEPLOY_STARTED': 'Deployment started.',
        'DEPLOY_COMPLETE': 'Deployment and health wait completed.',
        'DEPLOY_FAILED': 'Deployment stage failed; inspect service logs.',
    }.get(code, 'Server operation failed; use the code and request ID to investigate.')}
    if error is not None:
        fields.update(failure_details(error))
    if request is not None:
        route = getattr(request.scope.get('route'), 'path', '<unmatched>')
        fields.update(method=request.method, route=route,
                      request_id=_label(getattr(request.state, 'request_id', 'unknown'), 64))
    if status is not None: fields['status'] = int(status)
    if job_kind is not None: fields['job_kind'] = _label(job_kind, 24)
    if attempt is not None: fields['attempt'] = int(attempt)
    if stage is not None: fields['stage'] = _label(stage, 40)
    if exit_code is not None: fields['exit_code'] = int(exit_code)
    if reason in {'docker_unavailable','missing_configuration','unhealthy_service','image_or_build_failure',
                  'permission_denied','invalid_compose','command_failed','timed_out'}:
        fields['reason'] = reason
    key = (code, component, fields.get('route'), fields.get('exception_type'), job_kind, stage)
    if dedupe:
        admitted, skipped = _admit(key, 60)
        if not admitted: return
        if skipped: fields['repeated_failures_suppressed'] = skipped
    level = logging.INFO if code in {'PROCESS_STARTED','SERVER_STARTED','SERVER_STOPPED','MIGRATIONS_COMPLETE','DEPLOY_STARTED','DEPLOY_COMPLETE'} else logging.ERROR
    logging.getLogger('naivisense.' + component).log(
        level, code, extra={'event_code': _label(code), 'safe_fields': fields})
