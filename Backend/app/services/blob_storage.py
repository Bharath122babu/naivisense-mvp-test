"""Private object storage; local files are a replaceable playback cache."""
from contextlib import contextmanager
import hashlib
from pathlib import Path
import tempfile
import threading
import time

import httpx
from ..config import get_settings
from ..errors import AppError

_probe_lock = threading.Lock()
_probe_identity = None
_probe_valid_until = 0.0


def enabled():
    return get_settings().media_storage_backend == 'vercel_blob'


def object_name(category, key):
    if category not in {'videos', 'photos', 'documents', 'evidence'} or not 1<=len(key)<=255 or any(ord(c)<32 or ord(c)==127 for c in key) or key == '.' or '/' in key or '\\' in key or '..' in key:
        raise AppError(404, 'NOT_FOUND', 'Media not found')
    return get_settings().blob_media_prefix + '/' + category + '/' + key


@contextmanager
def client():
    from vercel.api import session
    from vercel.blob import sync as blob
    settings = get_settings()
    options = blob.SyncBlobServiceOptions(
        base_url='https://vercel.com/api/blob',
        credentials_factory=lambda: blob.BlobCredentials(
            token=settings.blob_read_write_token, store_id=settings.blob_store_id))
    try:
        with session(service_options=[options], httpx_client_factory=lambda: httpx.Client(
                timeout=httpx.Timeout(60, connect=10, pool=5), follow_redirects=False)):
            yield blob
    except blob.BlobNotFoundError:
        raise AppError(404, 'NOT_FOUND', 'Media not found') from None
    except (blob.BlobError, httpx.HTTPError):
        # Never expose provider URLs, tokens or upstream exception messages.
        raise AppError(503, 'STORAGE_UNAVAILABLE', 'Media storage is temporarily unavailable. Please try again', retryable=True) from None


def upload(path: Path, category: str, content_type: str):
    name = object_name(category, path.name)
    with client() as blob, path.open('rb') as source:
        result = blob.put_blob(name, source, access='private', content_length=path.stat().st_size,
                               content_type=content_type, add_random_suffix=False)
        if result.pathname != name:
            raise AppError(503, 'STORAGE_UNAVAILABLE', 'Media storage did not confirm the expected object', retryable=True)


def fetch(category, key, target: Path):
    name = object_name(category, key)
    settings = get_settings()
    limit = settings.video_upload_max_bytes if category == 'videos' else settings.upload_max_bytes
    target.parent.mkdir(parents=True, exist_ok=True)
    pending = None
    try:
        with client() as blob, blob.stream_blob(name, access='private') as download:
            expected = download.metadata.size
            if expected is not None and (expected <= 0 or expected > limit):
                raise AppError(503, 'STORAGE_UNAVAILABLE', 'Stored media cannot be retrieved safely', retryable=True)
            from .media_cache import reserve, download_prefix
            with reserve(target,expected or limit) as touch, tempfile.NamedTemporaryFile(dir=target.parent, prefix=download_prefix(target), delete=False) as output:
                pending = Path(output.name)
                size = 0
                for chunk in download:
                    size += len(chunk)
                    if size > limit or expected is not None and size > expected:
                        raise AppError(503, 'STORAGE_UNAVAILABLE', 'Stored media exceeds its configured size limit', retryable=True)
                    output.write(chunk)
                    touch()
                if not size or expected is not None and size != expected:
                    raise AppError(503, 'STORAGE_UNAVAILABLE', 'Stored media download was incomplete', retryable=True)
                output.flush()
                # Close before replace for Windows; reserve remains active.
                output.close()
                pending.replace(target)
                pending = None
    except OSError:
        raise AppError(503, 'STORAGE_UNAVAILABLE', 'Media cache is temporarily unavailable', retryable=True) from None
    finally:
        if pending is not None:
            pending.unlink(missing_ok=True)


def delete(category, key):
    name = object_name(category, key)
    try:
        with client() as blob:
            blob.delete_blob(name)
    except AppError as error:
        if error.status_code != 404:
            raise


def check_ready():
    """Bound probes to protect the free store's request quota."""
    global _probe_identity, _probe_valid_until
    settings = get_settings()
    identity = (settings.blob_store_id, settings.blob_media_prefix,
                hashlib.sha256(settings.blob_read_write_token.encode()).digest())
    with _probe_lock:
        if identity == _probe_identity and time.monotonic() < _probe_valid_until:
            return
        try:
            with client() as blob:
                metadata = blob.head_blob(settings.blob_media_prefix + '/_health')
                from urllib.parse import urlsplit
                if not (urlsplit(metadata.url).hostname or '').endswith('.private.blob.vercel-storage.com'):
                    raise AppError(503, 'STORAGE_UNAVAILABLE', 'Private media storage must be provisioned before activation', retryable=True)
        except AppError:
            _probe_valid_until = 0.0
            raise AppError(503, 'STORAGE_UNAVAILABLE', 'Private media storage is not ready', retryable=True) from None
        _probe_identity = identity
        _probe_valid_until = time.monotonic() + 15 * 60
