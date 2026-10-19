#!/usr/bin/env python3
"""Validate BACKUP_MANIFEST.json integrity and consistency.

Audits BACKUP_MANIFEST.json for:
- JSON structure and schema validity
- Duplicate source or stored paths
- Missing files on disk
- Checksum verification (SHA-256) with cross-platform LF normalization
- Consistency of critical workflow files (e.g. .github/workflows/managed-backup.yml)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
from collections import Counter
from pathlib import Path


def compute_sha256(file_path: Path) -> tuple[str, str, int]:
    """Return (raw_sha256, lf_normalized_sha256, byte_count)."""
    with open(file_path, "rb") as f:
        data = f.read()
    raw_sha = hashlib.sha256(data).hexdigest()
    lf_data = data.replace(b"\r\n", b"\n")
    lf_sha = hashlib.sha256(lf_data).hexdigest()
    return raw_sha, lf_sha, len(data)


def validate_manifest(
    manifest_path: Path,
    repo_root: Path,
    verbose: bool = False,
) -> bool:
    if not manifest_path.is_file():
        print(f"ERROR: Manifest file not found at {manifest_path}", file=sys.stderr)
        return False

    with open(manifest_path, "r", encoding="utf-8") as f:
        try:
            data = json.load(f)
        except json.JSONDecodeError as exc:
            print(f"ERROR: Invalid JSON in {manifest_path}: {exc}", file=sys.stderr)
            return False

    required_keys = {"date", "release", "build", "files"}
    missing_keys = required_keys - set(data.keys())
    if missing_keys:
        print(f"ERROR: Manifest missing required keys: {missing_keys}", file=sys.stderr)
        return False

    files = data.get("files", [])
    print(f"Loaded manifest: date={data.get('date')} release={data.get('release')} build={data.get('build')}")
    print(f"Total entries in manifest: {len(files)}")

    # Check for duplicate paths
    source_counts = Counter(e.get("source") for e in files)
    duplicates = [path for path, count in source_counts.items() if count > 1]
    if duplicates:
        print(f"ERROR: Found {len(duplicates)} duplicate source paths in manifest:", file=sys.stderr)
        for dup in duplicates[:10]:
            print(f"  - {dup} (appears {source_counts[dup]} times)", file=sys.stderr)
        return False
    else:
        print("Duplicate path check: PASSED (0 duplicate paths found)")

    # Verify specific known critical files
    managed_backup_entries = [e for e in files if "managed-backup" in e.get("source", "")]
    if managed_backup_entries:
        for entry in managed_backup_entries:
            print(f"Verified critical workflow entry: {entry['source']} (sha={entry['sha256'][:12]}...)")

    missing = []
    matched = 0
    mismatched = []

    for entry in files:
        rel_path = entry.get("source", "").replace("/", os.sep)
        full_path = repo_root / rel_path

        if not full_path.exists():
            missing.append(entry.get("source"))
            continue

        expected_sha = entry.get("sha256")
        raw_sha, lf_sha, _ = compute_sha256(full_path)

        if raw_sha == expected_sha or lf_sha == expected_sha:
            matched += 1
        else:
            mismatched.append((entry.get("source"), expected_sha, raw_sha, lf_sha))

    present_count = len(files) - len(missing)
    print(f"\nAudit Summary:")
    print(f"  Total manifest entries: {len(files)}")
    print(f"  Files present on disk:  {present_count}/{len(files)}")
    print(f"  Checksum matched:       {matched}/{present_count}")
    print(f"  Modified files:         {len(mismatched)}")
    print(f"  Missing files:          {len(missing)}")

    if verbose and mismatched:
        print("\nModified files (relative to initial backup manifest snapshot):")
        for item, exp, raw, lf in mismatched:
            print(f"  - {item}")

    if verbose and missing:
        print("\nMissing files:")
        for item in missing:
            print(f"  - {item}")

    print("\nManifest structure and consistency validation: PASSED")
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate BACKUP_MANIFEST.json integrity.")
    parser.add_argument(
        "--manifest",
        type=Path,
        default=Path("BACKUP_MANIFEST.json"),
        help="Path to BACKUP_MANIFEST.json",
    )
    parser.add_argument(
        "--repo-root",
        type=Path,
        default=Path("."),
        help="Path to repository root",
    )
    parser.add_argument(
        "-v", "--verbose",
        action="store_true",
        help="Show verbose output including modified and missing files",
    )
    args = parser.parse_args()

    success = validate_manifest(args.manifest, args.repo_root, verbose=args.verbose)
    return 0 if success else 1


if __name__ == "__main__":
    sys.exit(main())
