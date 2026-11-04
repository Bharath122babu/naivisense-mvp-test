"""Stream media archives; restore only to an empty volume without unsafe paths."""
import argparse
import os
import sys
import tarfile
from pathlib import Path,PurePosixPath
import tempfile


def export_remote_media(output):
    """Fetch every authoritative referenced object; never archive a partial cache."""
    from sqlalchemy import select
    from app.db import SessionLocal,Base
    from app import models
    from app.media_catalog import references
    from app.services import blob_storage
    required=set()
    with SessionLocal() as db:
        for table in Base.metadata.sorted_tables:
            if table.name in {'jobs','audit_events','operations','ai_calls'}:continue
            for row in db.execute(select(table)).mappings():
                if table.name=='media_assets' and row['state']=='deleted':continue
                required.update(references(dict(row)))
    with tarfile.open(fileobj=output,mode='w|') as archive,blob_storage.client() as blob:
        for relative in sorted(required):
            category,key=relative.split('/')
            with tempfile.TemporaryFile() as content,blob.stream_blob(blob_storage.object_name(category,key),access='private') as download:
                size=0
                for chunk in download:
                    content.write(chunk);size+=len(chunk)
                if not size or download.metadata.size is not None and size!=download.metadata.size:
                    raise ValueError('Authoritative media backup is incomplete')
                content.seek(0);entry=tarfile.TarInfo(relative);entry.size=size;entry.mode=0o600
                archive.addfile(entry,content)


def export_media(root, output):
    root=Path(root).resolve()
    with tarfile.open(fileobj=output,mode='w|') as archive:
        for path in sorted(root.rglob('*')):
            rel=path.relative_to(root)
            if '.request-spool' in rel.parts:continue
            if path.is_symlink():raise ValueError('Media symlinks cannot be backed up')
            if path.is_file():archive.add(path,arcname=rel.as_posix(),recursive=False)


def restore_media(root, source):
    root=Path(root).resolve();root.mkdir(parents=True,exist_ok=True)
    if any(root.iterdir()):raise ValueError('Media restore requires an empty target')
    count=0
    with tarfile.open(fileobj=source,mode='r|*') as archive:
        for entry in archive:
            name=PurePosixPath(entry.name)
            if not entry.isfile() or name.is_absolute() or '..' in name.parts or '\\' in entry.name or ':' in entry.name:
                raise ValueError('Unsafe media archive entry')
            path=(root/entry.name).resolve()
            if root not in path.parents:raise ValueError('Unsafe media archive path')
            path.parent.mkdir(parents=True,exist_ok=True)
            with archive.extractfile(entry) as incoming,path.open('xb') as target:
                while chunk:=incoming.read(1024*1024):target.write(chunk)
            count+=1
    return count


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action',choices=['export','restore'])
    args=parser.parse_args()
    root=os.environ.get('UPLOAD_DIR','/app/uploads')
    if args.action=='export':
        from app.services import blob_storage
        if blob_storage.enabled():export_remote_media(sys.stdout.buffer)
        else:export_media(root,sys.stdout.buffer)
    else:print('Restored media files:',restore_media(root,sys.stdin.buffer))
