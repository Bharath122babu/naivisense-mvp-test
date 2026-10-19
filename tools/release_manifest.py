"""Verify the source/APK archives and write shareable SHA-256 release metadata."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
from zipfile import ZipFile


def check_archive(path, *, source=False):
    with ZipFile(path) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)) or archive.testzip() is not None:
            raise ValueError('Corrupt or duplicate archive entries')
        for name in names:
            entry = PurePosixPath(name)
            if entry.is_absolute() or '..' in entry.parts or '\\' in name:
                raise ValueError('Unsafe archive path')
            if not source:
                continue
            blocked = {'.local', '.git', '.vercel', '.team-test', '.venv', '.venv-local', 'node_modules', 'credentials', 'uploads'}
            if (any(part in blocked for part in entry.parts)
                    or entry.name.startswith('client_secret_')
                    or (entry.name.startswith('.env') and entry.name not in {'.env.example', '.env.production.example'})
                    or entry.suffix.lower() in {'.db', '.sqlite', '.sqlite3', '.apk', '.zip', '.jks', '.keystore', '.enc', '.key', '.pem', '.p12', '.pfx'}
                    or entry.name.endswith(('-wal', '-shm', '-journal'))
                    or entry.name in {'local.properties', 'key.properties'}):
                raise ValueError('Private state or nested release file in source archive: ' + name)
        if not source and not {'AndroidManifest.xml', 'classes.dex'}.issubset(names):
            raise ValueError('The APK is missing Android application files')
        return len(names)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--apk', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--commit', default='local-uncommitted')
    parser.add_argument('--profile',choices=['mvp','production'],default='mvp')
    args = parser.parse_args()
    files = []
    for path, source in ((args.source, True), (args.apk, False)):
        entries = check_archive(path, source=source)
        with path.open('rb') as handle:
            checksum = hashlib.file_digest(handle, 'sha256').hexdigest()
        path.with_name(path.name + '.sha256').write_text(f'{checksum}  {path.name}\n')
        files.append({'name': path.name, 'bytes': path.stat().st_size, 'sha256': checksum, 'archive_entries': entries})
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps({'commit': args.commit, 'profile':args.profile,'files': files}, indent=2) + '\n')
    print(json.dumps({'verified': True, 'files': files}))


if __name__ == '__main__':
    main()
