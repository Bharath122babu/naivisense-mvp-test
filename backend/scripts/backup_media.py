"""Stream media archives; restore only to an empty volume without unsafe paths."""
import argparse
import os
import sys
import tarfile
from pathlib import Path,PurePosixPath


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
    if args.action=='export':export_media(root,sys.stdout.buffer)
    else:print('Restored media files:',restore_media(root,sys.stdin.buffer))
