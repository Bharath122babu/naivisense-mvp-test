"""Roll back only the API image, after checking unchanged database compatibility.

Never downgrades a database, deletes a volume, changes credentials or pulls an
unreviewed image. The operator supplies a locally retained immutable image ID.
If the replacement fails readiness, restart the image that was serving before.
"""
import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path

from backup_restore import compose


def run(command):
    result=subprocess.run(command,capture_output=True,timeout=240)
    if result.returncode:raise RuntimeError('Rollback command failed; inspect bounded service logs privately')
    return result.stdout.decode().strip()


def rollback(env_file,project,image,revision,execute=run):
    if not re.fullmatch(r'sha256:[0-9a-f]{64}',image):
        raise ValueError('Rollback requires a retained local immutable sha256 image ID')
    if not re.fullmatch(r'[a-z0-9_]{1,32}',revision):raise ValueError('Invalid schema revision')
    base=compose(env_file,project)
    container=execute(base+['ps','--status','running','--quiet','api'])
    if not re.fullmatch(r'[0-9a-f]{12,64}',container):raise RuntimeError('Exactly one running API container is required')
    current=execute(['docker','inspect','--format','{{.Image}}',container])
    if not re.fullmatch(r'sha256:[0-9a-f]{64}',current):raise RuntimeError('Current image could not be retained safely')
    # Check the image already exists, then inspect its own required schema with
    # no network, credentials, database connection or mounted application data.
    execute(['docker','image','inspect',image])
    required=execute(['docker','run','--rm','--network','none','--entrypoint','python',image,'-c',
                      'from app.schema_version import CURRENT_REVISION; print(CURRENT_REVISION)'])
    if required!=revision:raise ValueError('Previous image requires a different database schema; restore planning is required')
    media_backend=execute(base+['exec','-T','api','python','-c',
        'from app.config import get_settings; print(getattr(get_settings(),"media_storage_backend","local"))'])
    if media_backend not in {'local','vercel_blob'}:
        raise ValueError('Current media storage backend is not recognized; review rollback compatibility')
    if media_backend=='vercel_blob':
        supported=execute(['docker','run','--rm','--network','none','--entrypoint','python',image,'-c',
            'import app.config as config; print("supported" if "vercel_blob" in getattr(config,"SUPPORTED_MEDIA_BACKENDS",{"local"}) else "unsupported")'])
        if supported!='supported':
            raise ValueError('Previous image cannot read the active private media store; rollback refused')
    actual=execute(base+['exec','-T','api','python','-c',
                        'from app.db import engine; from sqlalchemy import text; '
                        'c=engine.connect(); print(c.execute(text("SELECT version_num FROM alembic_version")).scalar_one()); c.close()'])
    if actual!=revision:raise ValueError('Live schema differs from the reviewed rollback revision')
    with tempfile.TemporaryDirectory(prefix='naivisense-rollback-') as folder:
        override=Path(folder)/'api-image.json'
        selected=base+['-f',str(override)]
        def apply(target):
            override.write_text(json.dumps({'services':{'api':{'image':target}}}))
            execute(selected+['up','-d','--no-deps','--wait','--wait-timeout','180','api'])
            response=execute(selected+['exec','-T','api','python','-c',
                'import json,urllib.request; print(urllib.request.urlopen("http://127.0.0.1:8000/ready",timeout=10).read().decode())'])
            data=json.loads(response)
            if data.get('status')!='ready' or data.get('revision')!=revision:raise RuntimeError('Replacement image failed readiness')
        try:apply(image)
        except Exception:
            try:apply(current)
            except Exception:raise RuntimeError('Rollback and automatic image recovery failed; operator intervention required') from None
            raise RuntimeError('Requested image failed readiness; the original serving image was restored') from None
    return {'status':'ready','image':image,'previous_image':current,'revision':revision,'database_changed':False,'media_storage_backend':media_backend}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--env-file',required=True)
    parser.add_argument('--project',default='naivisense-production')
    parser.add_argument('--image',required=True)
    parser.add_argument('--revision',required=True)
    parser.add_argument('--execute',action='store_true',help='Acknowledge the API restart')
    args=parser.parse_args()
    if not args.execute:parser.error('Rollback requires --execute after reviewing the image and schema')
    try:print(json.dumps(rollback(args.env_file,args.project,args.image,args.revision)))
    except Exception as error:
        # All error messages from the helper are fixed; provider stdout/stderr is suppressed.
        print(str(error) if isinstance(error,(RuntimeError,ValueError)) else 'Rollback failed; inspect service health privately')
        raise SystemExit(1)


if __name__=='__main__':main()
