# Backup and monitoring setup

Run on the eventual Linux Docker host after staging checks pass. These tools and unit templates are provided in source; no host services have been installed or started in this session.

## Configuration

1. Keep the application checkout at `/opt/naivisense`, with its private `.env.production` and a host Python virtual environment at `.venv-ops`. Install `backend/requirements.lock` into that environment. Build the current image before using the backup helper; it contains `scripts.backup_media`.
2. Mount a private, durable off-host backup destination at `/mnt/naivisense-backups`. Verify the actual remote storage, permissions, encryption, capacity and restore access with your operator. The script checks that this is a mount point; that check alone cannot establish that storage is off-host. Choose retention and an alert destination before enabling timers.
3. Create `/etc/naivisense-operations.env`, mode `600`, containing a separately generated 32-byte hex `BACKUP_ENCRYPTION_KEY`, `NAIVISENSE_READY_URL=https://YOUR_DOMAIN/ready` and `OPERATOR_ALERT_WEBHOOK=https://YOUR_ALERT_ENDPOINT`. The endpoint accepts a JSON POST containing the service name and operational check statuses. Keep the backup key separately recoverable; never commit it or reuse the field-encryption key.
4. Adjust the paths in `deploy/naivisense-*.service` to match the host. Copy the four unit templates into `/etc/systemd/system`, reload systemd and enable the backup/monitor timers only after the manual rehearsal below and an alert-delivery check succeed. The backup timer runs at 02:30 UTC daily and pauses API writes during the export; choose an appropriate maintenance window for users.

## Manual rehearsal

Supply `BACKUP_ENCRYPTION_KEY` through the private process environment. Do not put its value on a command line or in chat.

```sh
.venv-ops/bin/python tools/backup_restore.py backup --env-file .env.production --output /mnt/naivisense-backups/first-drill --maintenance
.venv-ops/bin/python tools/backup_restore.py verify /mnt/naivisense-backups/first-drill
.venv-ops/bin/python tools/backup_restore.py restore-test /mnt/naivisense-backups/first-drill --env-file .env.production --project naivisense-first-restore-test
```

The backup pauses all application workers in the API service, exports PostgreSQL and media, encrypts the field key, authenticates the result and resumes the API even if an export fails. The application must be the sole writer during this window; coordinate any external database writers. Failed exports have no completion manifest and cannot be accepted as backups.

A restore target must end in `-restore-test` and have no existing containers or volumes. The tool authenticates every component before creating or modifying the target. It restores only that new project, checks migrations and application-role restrictions, and starts no API, job worker or public proxy. This prevents restored verification/recovery jobs from sending duplicate user mail. The restore configuration must contain the backed-up field key.

The restored project remains available for inspection after a manual drill. Confirm selected synthetic records, protected-media content and credential decryption, record recovery time, and remove only that explicitly named disposable project when finished. Never apply an unreviewed live restore or migration downgrade.

## Scheduled checks

`tools/nightly_backup.py` creates a dated backup, performs a fresh isolated restore and writes `restore-verified.json` only after success. It then removes its own test project. Preserve failed test projects for diagnosis and clean them up deliberately; inspect storage retention separately. The host must have capacity for the additional temporary PostgreSQL instance and restored media.

`tools/check_operations.py` checks `/ready` and requires a backup with a successful restore receipt within 26 hours. It alerts on changed state, stays quiet when unchanged, and saves the new state only after alert delivery succeeds. Failed delivery retries on the next run. A completed export without a verified restore is insufficient. Monitoring runs independently of the API host process, but a host-wide outage still requires an external uptime monitor.

Readiness reports delivery/storage failures without user details. Repair the relevant service and inspect `backend/scripts/manage_jobs.py`; `--retry JOB_ID` retries one saved failure. Email delivery remains at least once: a crash after SMTP accepted mail but before acknowledgment can cause a duplicate message. Tokens remain single-use and superseded links are suppressed.

Backups and monitoring become operationally verified only after the real host, mount, schedule and alert destination have been tested. The push workflow's synthetic Docker rehearsal is an additional regression check, not evidence that a production destination has been configured.
