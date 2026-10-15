# NaiviSense source after frontend cleanup

Source release 1.0.3-test, Android build 10, with five unused backend imports removed on 16 October 2026. The complete pre-cleanup source remains on `backup/pre-cleanup-2026-10-16`, commit `d9ee60e2a69597abde792e41bce01389a7e7b342`. The essential `change_events` import is preserved because it registers transaction listeners.

This backup branch contains the application source, matching compiled web release, migrations, tests, deployment configuration and project documentation. It does not change the repository default branch or the running public deployment.

`BACKUP_MANIFEST.json` records the source path, stored path and SHA-256 of every copied file. CI workflow definitions are preserved byte-for-byte in `repository-backup/github-workflows/`; they are inactive in this backup. To restore CI later, review and move them back to `.github/workflows/` with an account authorized to manage workflows.

Runtime credentials, databases, uploaded media, account-password lists, signing keys, APKs and local dependencies are excluded. Obtain credentials through private configuration; do not commit them.

Frontend-first cleanup is documented in `docs/FRONTEND_CLEANUP_2026-10-16.md`. The frontend baseline passed before edits; the updated source retains all 769 tests. This branch contains a freshly compiled matching web build, and does not change the deployed public app or replace its shared APK.
