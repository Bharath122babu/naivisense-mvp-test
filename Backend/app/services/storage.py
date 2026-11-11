from __future__ import annotations

import secrets
import hashlib
from pathlib import Path
from fastapi import UploadFile
from ..config import get_settings
from ..errors import AppError

settings=get_settings()
SAFE_VIDEO={"video/mp4":".mp4","video/webm":".webm","video/quicktime":".mov","video/x-msvideo":".avi"}
SAFE_DOC={"application/pdf":".pdf","image/jpeg":".jpg","image/png":".png","image/webp":".webp"}


def _signature_matches(content_type: str, head: bytes) -> bool:
    if content_type in {"video/mp4","video/quicktime"}:
        return len(head) >= 12 and head[4:8] == b"ftyp"
    if content_type == "video/webm":
        return head.startswith(b"\x1a\x45\xdf\xa3")
    if content_type == "application/pdf":
        return head.startswith(b"%PDF-")
    if content_type == "image/jpeg":
        return head.startswith(b"\xff\xd8\xff")
    if content_type == "image/png":
        return head.startswith(b"\x89PNG\r\n\x1a\n")
    if content_type == "image/webp":
        return len(head)>=16 and head[:4]==b'RIFF' and head[8:12]==b'WEBP' and head[12:16] in {b'VP8 ',b'VP8L',b'VP8X'}
    if content_type == "video/x-msvideo":
        return len(head)>=12 and head[:4]==b'RIFF' and head[8:12]==b'AVI '
    return False


async def save_upload(file:UploadFile, *, category:str, allowed:dict[str,str], max_bytes:int|None=None)->tuple[str,str]:
    # Compatibility for async callers; database and filesystem work belongs
    # in a worker, including the durable orphan reservation before the write.
    from starlette.concurrency import run_in_threadpool
    return await run_in_threadpool(save_upload_sync,file,category=category,allowed=allowed,max_bytes=max_bytes)


def save_upload_sync(file:UploadFile, *, category:str, allowed:dict[str,str], max_bytes:int|None=None)->tuple[str,str]:
    if file.content_type not in allowed:
        raise AppError(415,"UNSUPPORTED_MEDIA_TYPE","File type is not allowed")
    limit=max_bytes or settings.upload_max_bytes
    folder=Path(settings.upload_dir)/category
    folder.mkdir(parents=True,exist_ok=True)
    key=f"{secrets.token_hex(16)}{allowed[file.content_type]}"
    path=folder/key
    # A cleanup intent is durable before writing bytes. If the process dies
    # before its business transaction commits, the orphan is reclaimed later.
    from ..db import SessionLocal
    from .jobs import enqueue
    from .. import models
    from datetime import datetime, timedelta, timezone
    with SessionLocal() as cleanup_db:
        cleanup_key='orphan:'+key
        enqueue(cleanup_db,'file_orphan',{'path':str(path.resolve()),'url':f'/api/v1/media/{category}/{key}'},cleanup_key)
        cleanup_db.query(models.Job).filter_by(dedupe_key=cleanup_key).update({'available_at':datetime.now(timezone.utc)+timedelta(hours=1)})
        cleanup_db.commit()
    size=0;checksum=hashlib.sha256()
    head=b""
    try:
        from .media_cache import writing
        with writing(path,min(limit,file.size or limit)) as touch:
            with path.open("wb") as out:
                while True:
                    chunk=file.file.read(1024*1024)
                    if not chunk: break
                    if len(head)<32: head=(head+chunk)[:32]
                    size+=len(chunk)
                    if size>limit:
                        raise AppError(413,"FILE_TOO_LARGE",f"File exceeds {limit} bytes")
                    out.write(chunk)
                    checksum.update(chunk)
                touch()
            if size==0 or not _signature_matches(file.content_type or "",head):
                raise AppError(415,"INVALID_FILE_SIGNATURE","Uploaded file content does not match its declared type")
            from .media_scan import scan
            scan_state=scan(path)
            from . import blob_storage
            if blob_storage.enabled():
                blob_storage.upload(path, category, file.content_type)
        with SessionLocal() as asset_db:
            asset_db.add(models.MediaAsset(url=f'/api/v1/media/{category}/{key}',
                storage_backend=settings.media_storage_backend,content_type=file.content_type,
                size_bytes=size,sha256=checksum.hexdigest(),state='unlinked',scan_state=scan_state))
            asset_db.commit()
    except Exception:
        path.unlink(missing_ok=True)
        raise
    return str(path.resolve()), f"/api/v1/media/{category}/{key}"


def commit_upload(db,path,payload):
    from ..operations import commit_result
    try:
        db.flush()
        return commit_result(db,payload())
    except Exception:
        db.rollback()
        # The durable orphan job remains if immediate cleanup itself fails.
        try:delete_media_file(Path(path))
        except (OSError,AppError):pass
        raise


def enqueue_replaced_media(db,url):
    if not url or not url.startswith('/api/v1/media/'):return
    from .jobs import enqueue
    parts=url.split('/')
    if len(parts)!=6:return
    try:path=media_path(parts[-2],parts[-1])
    except AppError:return
    # Recheck references before deletion, even for replaced legacy media.
    enqueue(db,'file_orphan',{'path':str(path),'url':url},'replaced:'+parts[-1])


def media_path(category:str,key:str)->Path:
    """Validate the cache path without fetching bytes before authorization."""
    if category not in {"videos","documents","photos","evidence"} or not 1<=len(key)<=255 or any(ord(c)<32 or ord(c)==127 for c in key) or key=='.' or "/" in key or '\\' in key or ".." in key:
        raise AppError(404,"NOT_FOUND","Media not found")
    p=(Path(settings.upload_dir)/category/key).resolve()
    root=Path(settings.upload_dir).resolve()
    if root not in p.parents:
        raise AppError(404,"NOT_FOUND","Media not found")
    return p


def resolve_media(category:str,key:str)->Path:
    p=media_path(category,key)
    from . import blob_storage
    if not p.is_file() and blob_storage.enabled():
        from .media_cache import pinned
        with pinned(category,key) as cached:return cached
    if not p.is_file():
        raise AppError(404,'NOT_FOUND','Media not found')
    return p


def delete_media_file(path:Path):
    root=Path(settings.upload_dir).resolve()
    path=path.resolve()
    if root not in path.parents or len(path.relative_to(root).parts)!=2:
        raise AppError(400,'INVALID_STORAGE_PATH','File cleanup target is invalid')
    category,key=path.relative_to(root).parts
    from . import blob_storage
    if blob_storage.enabled():
        blob_storage.delete(category,key)
    from .media_cache import _lock
    with _lock(root,str(path.resolve())):
        path.unlink(missing_ok=True)
    from ..db import SessionLocal
    from .. import models
    from datetime import datetime,timezone
    with SessionLocal() as db:
        asset=db.query(models.MediaAsset).filter_by(url=f'/api/v1/media/{category}/{key}').first()
        if asset:asset.state='deleted';asset.deleted_at=datetime.now(timezone.utc);db.commit()
