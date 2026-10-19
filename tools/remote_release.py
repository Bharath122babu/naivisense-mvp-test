"""SSH-side bounded extraction and locked promotion; requires a bootstrapped host."""
import argparse
import hashlib
import json
from pathlib import Path,PurePosixPath
import re
import shutil
import stat
import subprocess
from zipfile import ZipFile


def unpack(source,destination,checksum):
    source=Path(source);destination=Path(destination)
    if not re.fullmatch('[0-9a-f]{64}',checksum) or source.is_symlink():raise ValueError('Invalid source receipt')
    with source.open('rb') as f:actual=hashlib.file_digest(f,'sha256').hexdigest()
    if actual!=checksum:raise ValueError('Transferred source checksum mismatch')
    if destination.exists():
        receipt=destination/'.source-checksum'
        if destination.is_symlink() or not receipt.is_file() or receipt.read_text()!=checksum:raise ValueError('Existing release is not verified; inspect it privately')
        return
    with ZipFile(source) as archive:
        entries=archive.infolist();names=archive.namelist()
        if len(entries)>20000 or len(names)!=len(set(names)) or sum(e.file_size for e in entries)>2*1024**3:raise ValueError('Archive expansion is outside bounds')
        # package_release.py wraps shareable archives in NaiviSense-final/.
        # Normalize only that known wrapper, retaining all path/type checks.
        prefix='NaiviSense-final/' if names and all(name.startswith('NaiviSense-final/') for name in names) else ''
        normalized=[]
        for entry in entries:
            path=PurePosixPath(entry.filename)
            if path.is_absolute() or '..' in path.parts or '\\' in entry.filename or stat.S_ISLNK(entry.external_attr>>16):raise ValueError('Unsafe source archive')
            name=entry.filename[len(prefix):]
            if not name and entry.is_dir():continue
            relative=PurePosixPath(name)
            if not relative.parts:raise ValueError('Unsafe source archive')
            normalized.append((entry,relative))
        paths=[str(path) for _,path in normalized]
        if len(paths)!=len(set(paths)):raise ValueError('Duplicate normalized source paths')
        required={'Dockerfile.production','docker-compose.production.yml','tools/promote_production.py','backend/requirements.lock'}
        if not required.issubset(paths):raise ValueError('Source does not contain the deployment tools')
        destination.mkdir(mode=0o700)
        for entry,relative in normalized:
            target=destination.joinpath(*relative.parts)
            if entry.is_dir():target.mkdir(parents=True,exist_ok=True)
            else:
                target.parent.mkdir(parents=True,exist_ok=True)
                with archive.open(entry) as original,target.open('xb') as output:shutil.copyfileobj(original,output)
    (destination/'.source-checksum').write_text(checksum)


def main():
    import fcntl
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--root',required=True);p.add_argument('--commit',required=True);p.add_argument('--sha256',required=True)
    args=p.parse_args()
    if not re.fullmatch('[0-9a-f]{40}',args.commit):raise ValueError('Invalid source commit')
    root=Path(args.root)
    if not root.is_absolute() or not re.fullmatch(r'/[a-zA-Z0-9_/-]{5,160}',str(root)) or '..' in root.parts:raise ValueError('Invalid deployment root')
    if not root.is_dir() or root.is_symlink():raise ValueError('An owned deployment root must already exist')
    private=root/'private';env=private/'production.env'
    if not private.is_dir() or private.is_symlink() or not env.is_file() or env.is_symlink():raise ValueError('Private production environment is missing')
    with (private/'deployment.lock').open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        releases=root/'releases'
        if releases.is_symlink():raise ValueError('Release directory must not be a symlink')
        releases.mkdir(mode=0o700,exist_ok=True)
        release=releases/args.commit
        unpack(root/'incoming'/(args.commit+'.zip'),release,args.sha256)
        venv=release/'.venv'
        with (private/'deployment-install.log').open('ab') as log:
            for command in ([ 'python3','-m','venv',str(venv)],
                            [str(venv/'bin/python'),'-m','pip','install','-r',str(release/'backend/requirements.lock')]):
                subprocess.run(command,cwd=release,check=True,stdout=log,stderr=log,timeout=600)
        subprocess.run([str(venv/'bin/python'),str(release/'tools/promote_production.py'),
                        '--env-file',str(env),'--commit',args.commit,'--execute'],cwd=release,check=True,timeout=1800)


if __name__=='__main__':
    try:main()
    except Exception:
        print('Remote deployment failed; inspect private host receipts. No database downgrade was attempted.')
        raise SystemExit(1)
