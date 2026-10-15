# NaiviSense source backup before cleanup

Captured on 16 October 2026, before cleanup. Source release 1.0.3-test, Android build 10.

This backup branch contains the application source, matching compiled web release, migrations, tests, deployment configuration and project documentation. It does not change the repository default branch or the running public deployment.

`BACKUP_MANIFEST.json` records the source path, stored path and SHA-256 of every copied file. CI workflow definitions are preserved byte-for-byte in `repository-backup/github-workflows/`; they are inactive in this backup. To restore CI later, review and move them back to `.github/workflows/` with an account authorized to manage workflows.

Runtime credentials, databases, uploaded media, account-password lists, signing keys, APKs and local dependencies are excluded. Obtain credentials through private configuration; do not commit them.
