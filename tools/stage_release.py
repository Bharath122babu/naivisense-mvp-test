"""Authenticate a CI release manifest and extract bounded source without private state."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
from zipfile import ZipFile
from release_manifest import check_archive


def stage(bundle,commit,destination,*,profile='production'):
    if not re.fullmatch('[0-9a-f]{40}',commit):raise ValueError('A complete source commit is required')
    bundle=Path(bundle);destination=Path(destination)
    manifest=json.loads((bundle/'release-manifest.json').read_text())
    if manifest.get('commit')!=commit or manifest.get('profile')!=profile:raise ValueError('Release commit/profile does not match the requested deployment')
    expected={'NaiviSense-source.zip','NaiviSense.apk'}
    files=manifest.get('files',[])
    if len(files)!=2 or {f.get('name') for f in files}!=expected:raise ValueError('Unexpected release inventory')
    for item in files:
        path=bundle/item['name']
        if path.is_symlink() or path.stat().st_size!=item['bytes']:raise ValueError('Release file size/type mismatch')
        with path.open('rb') as source:checksum=hashlib.file_digest(source,'sha256').hexdigest()
        if checksum!=item['sha256']:raise ValueError('Release checksum mismatch')
        check_archive(path,source=item['name'].endswith('.zip'))
    if destination.exists():raise ValueError('Release extraction never overwrites an existing directory')
    with ZipFile(bundle/'NaiviSense-source.zip') as archive:
        entries=archive.infolist()
        if len(entries)>20000 or sum(e.file_size for e in entries)>2*1024**3:raise ValueError('Source expansion exceeds its bound')
        for entry in entries:
            if stat.S_ISLNK(entry.external_attr>>16):raise ValueError('Source archives cannot contain symlinks')
        required={'Dockerfile.production','docker-compose.production.yml','tools/promote_production.py','backend/requirements.lock'}
        if not required.issubset(archive.namelist()):raise ValueError('Release is missing deployment inputs')
        destination.mkdir(mode=0o700,parents=True)
        archive.extractall(destination)
    return {'commit':commit,'profile':profile,'source_verified':True}


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--bundle',required=True);parser.add_argument('--commit',required=True);parser.add_argument('--destination',required=True)
    args=parser.parse_args()
    try:print(json.dumps(stage(args.bundle,args.commit,args.destination)))
    except (ValueError,OSError,KeyError):print('Release verification failed; no deployment is authorized');raise SystemExit(1)
