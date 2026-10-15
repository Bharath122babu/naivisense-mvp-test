#!/usr/bin/env python3
"""Package source and the compiled web app without local credentials or state."""
from __future__ import annotations

from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile
import argparse
import hashlib
import json
import os

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT.parent / "NaiviSense-source.zip"
ROOT_FILES = {
    ".env.example", ".gitignore", "AUDIT_REPORT.md", "README.md", "CLAUDE.md",
    "RAG_DIET_PLAN_KNOWLEDGE_BASE.md", "RAG_HOME_PLAN_KNOWLEDGE_BASE.md",
    "docker-compose.yml", "naivisense_assessment_journey.svg",
    "start_local.bat", "start_local.sh", "start_tunnel.bat", "start_tunnel.sh",
    "start_prebuilt_local.bat", "start_prebuilt_tunnel.bat",
    "Dockerfile.production", "docker-compose.production.yml", ".dockerignore",
}
SOURCE_DIRS = {"backend", "docs", "naivisense", "tasks", "tools", "deploy", ".github"}
SKIP_DIRS = {
    ".git", ".local", ".venv-local", ".venv", "venv", "__pycache__",
    ".pytest_cache", ".mypy_cache", ".ruff_cache", ".dart_tool",
    ".gradle", ".symlinks", "Pods", "uploads", "logs", "backups",
    "node_modules", ".plugin_symlinks", "ephemeral", ".vercel", ".team-test",
    ".claude", "dist", "credentials",
}


def included(path: Path) -> bool:
    rel = path.relative_to(ROOT)
    parts = rel.parts
    if len(parts) == 1:
        return parts[0] in ROOT_FILES
    if parts[0] not in SOURCE_DIRS or any(part in SKIP_DIRS for part in parts):
        return False
    # Flutter regenerates Apple build settings with machine-specific paths.
    if parts[:2] in {("naivisense", "ios"), ("naivisense", "macos")}:
        if "ephemeral" in parts or parts[2:] in {
            ("Flutter", "Generated.xcconfig"),
            ("Flutter", "flutter_export_environment.sh"),
        }:
            return False
    if any(part.startswith(".flutter-plugins") for part in parts):
        return False
    if parts[0] == "naivisense" and "build" in parts:
        if not (len(parts) > 3 and parts[1:3] == ("build", "web")):
            return False
    if path.name in {".env.example", ".env.production.example"}:
        return True
    if path.name.startswith((".env", "client_secret_")) or path.suffix.lower() in {".apk", ".zip", ".db", ".sqlite", ".sqlite3", ".log", ".pyc", ".pyo", ".pem", ".key", ".enc", ".jks", ".keystore", ".p12", ".pfx"} or path.name.endswith(("-wal", "-shm", "-journal")):
        return False
    if path.name in {"local.properties", "key.properties", ".packages", ".DS_Store"}:
        return False
    return True


def input_fingerprint(root=ROOT):
    frontend=Path(root)/'naivisense'
    files=[]
    for folder in ('lib','assets','web'):
        files.extend(p for p in (frontend/folder).rglob('*') if p.is_file())
    files.extend(frontend/name for name in ('pubspec.yaml','pubspec.lock'))
    digest=hashlib.sha256()
    # Path ordering is case-insensitive on Windows and case-sensitive on Linux.
    # Use the same relative POSIX spelling on both build hosts.
    for path in sorted(files, key=lambda path: path.relative_to(frontend).as_posix()):
        digest.update(path.relative_to(frontend).as_posix().encode()+b'\0')
        digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def verify_build(root=ROOT):
    web=Path(root)/'naivisense'/'build'/'web'
    try:
        receipt=json.loads((web/'.build-receipt.json').read_text())
        with (web/'main.dart.js').open('rb') as source:
            compiled=hashlib.file_digest(source,'sha256').hexdigest()
        if receipt['inputs']!=input_fingerprint(root) or receipt['compiled']!=compiled:
            raise ValueError('Build does not match source')
    except (OSError,ValueError,KeyError):
        raise SystemExit('Web build is missing or stale. Run python tools/build_web.py before packaging.')


def source_files(root=ROOT):
    """Prune toolchains and local state before walking the source tree."""
    root = Path(root)
    for directory, folders, names in os.walk(root, followlinks=False):
        current = Path(directory)
        relative = current.relative_to(root)
        folders[:] = sorted(folder for folder in folders
                            if folder not in SKIP_DIRS
                            and not (current / folder).is_symlink()
                            and (relative.parts or folder in SOURCE_DIRS))
        if relative.parts == ("naivisense", "build"):
            folders[:] = [folder for folder in folders if folder == "web"]
        for name in sorted(names):
            path = current / name
            # included() intentionally uses the real project root.
            if not path.is_symlink() and included(ROOT / path.relative_to(root)):
                yield path


def main(argv=None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=OUTPUT)
    output = parser.parse_args(argv).output.resolve()
    if output.suffix.lower() != '.zip':
        parser.error('The source archive must end in .zip')
    web_index = ROOT / "naivisense" / "build" / "web" / "index.html"
    if not web_index.is_file():
        raise SystemExit("Build Flutter Web before packaging: naivisense/build/web/index.html is missing")
    verify_build()
    files = sorted(source_files())
    output.parent.mkdir(parents=True, exist_ok=True)
    pending=output.with_suffix('.zip.pending')
    with ZipFile(pending, "w", compression=ZIP_DEFLATED, compresslevel=6) as archive:
        for path in files:
            archive.write(path, Path('NaiviSense-final') / path.relative_to(ROOT))
    pending.replace(output)
    with output.open('rb') as source:checksum=hashlib.file_digest(source,'sha256').hexdigest()
    for sidecar in (output.with_suffix('.sha256'),Path(str(output)+'.sha256')):
        sidecar.write_text(f'{checksum}  {output.name}\n')
    print(f"Packaged {len(files)} files: {output} ({output.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
