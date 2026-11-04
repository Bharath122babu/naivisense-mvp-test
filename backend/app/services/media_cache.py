"""Bounded replaceable media cache; cross-process miss locks and reader pins."""
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import time
import uuid
from starlette.responses import FileResponse
from ..config import get_settings
from ..errors import AppError


@contextmanager
def _lock(root, key, *, exclusive=True, wait=5):
    locks = Path(root) / '.cache-locks'
    locks.mkdir(parents=True, exist_ok=True)
    slot='capacity' if key=='capacity' else str(int(hashlib.sha256(key.encode()).hexdigest(),16)%1024)
    handle = (locks / (slot + '.lock')).open('a+b')
    handle.seek(0)
    if os.name == 'nt' and os.fstat(handle.fileno()).st_size == 0:
        try:
            handle.write(b'0'); handle.flush()
        except PermissionError:
            pass  # Another process already initialized and locked this byte.
    deadline = time.monotonic() + wait
    try:
        while True:
            try:
                if os.name == 'nt':
                    import msvcrt
                    handle.seek(0); msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(handle, (fcntl.LOCK_EX if exclusive else fcntl.LOCK_SH) | fcntl.LOCK_NB)
                break
            except (OSError, BlockingIOError):
                if time.monotonic() >= deadline:
                    raise AppError(503, 'MEDIA_CACHE_BUSY', 'Media is busy. Please retry shortly.', retryable=True) from None
                time.sleep(0.025)
        yield
    finally:
        handle.close()


def _files(root):
    for category in ('videos', 'photos', 'documents', 'evidence'):
        directory = Path(root) / category
        if directory.exists():
            for path in directory.iterdir():
                if path.is_file() and not path.name.startswith('.'):
                    yield path


def download_prefix(target):
    return '.download-' + hashlib.sha256(str(target.resolve()).encode()).hexdigest()[:20] + '-'


@contextmanager
def reserve(target, size):
    """Reserve bytes before download; other workers count outstanding reservations."""
    settings = get_settings()
    root = Path(settings.upload_dir)
    reservations = root / '.cache-reservations'
    reservations.mkdir(parents=True, exist_ok=True)
    receipt = reservations / (uuid.uuid4().hex + '.json')
    with _lock(root, 'capacity'):
        files = []
        for path in _files(root):
            try:
                files.append((path, path.stat()))
            except FileNotFoundError:
                pass
        used = sum(stamp.st_size for _, stamp in files)
        reserved = 0
        for pending in reservations.glob('*.json'):
            try:
                item = json.loads(pending.read_text())
                # Download HTTP timeouts are bounded; abandoned reservations recover.
                if time.time() - pending.stat().st_mtime > 600:
                    abandoned = Path(item['target']).resolve()
                    if root.resolve() not in abandoned.parents or len(abandoned.relative_to(root.resolve()).parts) != 2:
                        raise ValueError('Invalid cache reservation')
                    try:
                        with _lock(root, str(abandoned), wait=0):
                            for partial in abandoned.parent.glob(download_prefix(abandoned) + '*'):
                                partial.unlink(missing_ok=True)
                            pending.unlink(missing_ok=True)
                    except AppError:
                        reserved += int(item['bytes'])
                else:
                    reserved += int(item['bytes'])
            except (OSError, ValueError, KeyError):
                raise AppError(503, 'MEDIA_CACHE_BUSY', 'Media cache accounting is unavailable.', retryable=True) from None
        for path, stamp in sorted(files, key=lambda item: item[1].st_mtime):
            expired = time.time() - stamp.st_mtime > settings.media_cache_max_age_seconds
            if not expired and used + reserved + size <= settings.media_cache_max_bytes:
                break
            if path == target:
                continue
            try:
                with _lock(root, str(path.resolve()), wait=0):
                    if path.exists():
                        length = path.stat().st_size
                        path.unlink()
                        used -= length
            except (AppError, OSError):
                continue  # Active readers/downloaders are never evicted.
        if used + reserved + size > settings.media_cache_max_bytes:
            raise AppError(503, 'MEDIA_CACHE_FULL', 'Media cache is at capacity. Please retry shortly.', retryable=True)
        receipt.write_text(json.dumps({'bytes': size, 'target': str(target.resolve())}), encoding='utf-8')
    try:
        yield lambda: receipt.touch()
    finally:
        with _lock(root, 'capacity'):
            receipt.unlink(missing_ok=True)


@contextmanager
def pinned(category, key):
    from .storage import media_path
    from . import blob_storage
    target = media_path(category, key)
    if not blob_storage.enabled():
        if not target.is_file():
            raise AppError(404, 'NOT_FOUND', 'Media not found')
        yield target
        return
    root = get_settings().upload_dir
    # The shared lock protects the path until response delivery finishes.
    # Windows uses an exclusive CRT lock; production Linux allows concurrent readers.
    while True:
        with _lock(root, str(target.resolve()), exclusive=False):
            if target.is_file():
                target.touch()
                yield target
                return
        with _lock(root, str(target.resolve())):
            if not target.is_file():
                blob_storage.fetch(category, key, target)


@contextmanager
def writing(target, size):
    from . import blob_storage
    if not blob_storage.enabled():
        yield lambda: None
        return
    with _lock(get_settings().upload_dir, str(target.resolve())), reserve(target, size) as touch:
        yield touch


class CachedMediaResponse(FileResponse):
    def __init__(self, category, key):
        from .storage import media_path
        from .media_scan import require_clean
        require_clean(category,key)
        self.category = category
        self.key = key
        super().__init__(media_path(category, key))

    async def __call__(self, scope, receive, send):
        from starlette.concurrency import run_in_threadpool
        pin = pinned(self.category, self.key)
        await run_in_threadpool(pin.__enter__)
        try:
            await super().__call__(scope, receive, send)
        finally:
            await run_in_threadpool(pin.__exit__, None, None, None)
