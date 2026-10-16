"""Create a backup on a mounted off-host destination and verify an isolated restore."""
import argparse
import json
import os
import secrets
from datetime import datetime,timezone
from pathlib import Path
from backup_restore import backup_key,create_backup,restore_drill,compose,_run,verify_bundle


def require_network_mount(root,mountinfo=Path('/proc/self/mountinfo')):
    """A local disk mounted at /mnt is not evidence of an off-host backup."""
    root=Path(root).resolve()
    if not root.is_dir() or not os.path.ismount(root):
        raise ValueError('Backup root must be a dedicated network mount')
    network={'nfs','nfs4','cifs','fuse.sshfs','ceph','glusterfs'}
    try:
        for line in mountinfo.read_text().splitlines():
            left,right=line.split(' - ',1)
            mount=left.split()[4].replace('\\040',' ').replace('\\134','\\')
            fields=right.split()
            if Path(mount).resolve()==root and fields[0] in network:
                source=fields[1].lower()
                if source.startswith(('localhost:','127.0.0.1:','[::1]:','//localhost/','//127.0.0.1/')):
                    break
                return root
    except (OSError,ValueError,IndexError):pass
    raise ValueError('Off-host evidence requires a dedicated Linux network filesystem; local disks and loopback mounts are rejected')


def run_verified_backup(env_file,root,key):
    stamp=datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S')+'-'+secrets.token_hex(4)
    output=Path(root)/stamp
    create_backup(env_file,output,key)
    project='naivisense-'+stamp+'-restore-test'
    owned=False
    def reserve():
        nonlocal owned
        owned=True
    try:
        result=restore_drill(env_file,output,project,key,on_target_reserved=reserve)
        manifest,_=verify_bundle(output,key)
        result.update(verified_at=datetime.now(timezone.utc).isoformat(),backup_created_at=manifest['created_at'],backup_id=manifest['backup_id'])
    finally:
        # Never clean an existing target that restore_drill refused to reserve.
        if owned:_run(compose(env_file,project)+['down','--volumes'])
    # A failed restore OR cleanup must never create a successful receipt.
    pending=output/'restore-verified.pending'
    pending.write_text(json.dumps(result))
    pending.replace(output/'restore-verified.json')
    return output


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--env-file',required=True)
    parser.add_argument('--backup-root',required=True)
    args=parser.parse_args()
    root=require_network_mount(args.backup_root)
    run_verified_backup(args.env_file,root,backup_key())
    print('Encrypted backup and isolated restore verified')


if __name__=='__main__':
    try:main()
    except Exception:
        print('Nightly backup failed; no successful restore receipt was recorded')
        raise SystemExit(1)
