"""Create a backup on a mounted off-host destination and verify an isolated restore."""
import argparse
import json
import os
from datetime import datetime,timezone
from pathlib import Path
from backup_restore import backup_key,create_backup,restore_drill,compose,_run,verify_bundle


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--env-file',required=True)
    parser.add_argument('--backup-root',required=True)
    args=parser.parse_args()
    root=Path(args.backup_root).resolve()
    if not root.is_dir() or not os.path.ismount(root):
        raise ValueError('Backup root must be a mounted off-host destination; verify the mount with your operator')
    stamp=datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S')
    key=backup_key();output=root/stamp
    create_backup(args.env_file,output,key)
    project='naivisense-'+stamp+'-restore-test'
    result=restore_drill(args.env_file,output,project,key)
    manifest,_=verify_bundle(output,key)
    result.update(verified_at=datetime.now(timezone.utc).isoformat(),backup_created_at=manifest['created_at'])
    (output/'restore-verified.json').write_text(json.dumps(result))
    # Only the fresh test project created by this invocation is removed.
    _run(compose(args.env_file,project)+['down','--volumes'])
    print('Encrypted backup and isolated restore verified')


if __name__=='__main__':
    try:main()
    except Exception:
        print('Nightly backup failed; no successful restore receipt was recorded')
        raise SystemExit(1)
