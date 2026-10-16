# Production operations setup and acceptance

These files prepare operations; they do not create hosting, storage, SMTP,
Google consent or an alert account. Preserve the public synthetic demo. Use a
separate database/volume and production signing/encryption keys for real care.

## Required environment

Use a reachable Linux host with Docker/Compose, persistent encrypted disk,
HTTPS domain, verified SMTP sender, and enough measured resources. There is
currently no such host configured. No paid service or purchase is authorized.

`tools/prepare_production_windows.ps1` creates seven independent secrets and a
production Android PKCS12 key under `.local/production`, with access restricted
to the Windows owner and SYSTEM. It refuses to overwrite existing keys. The
generated `environment.env` still needs real domain/provider values; it is not
a deployable completed configuration. Never copy test data or test credentials
into production. Keep an independently encrypted, recoverable copy of the
signing key and encryption keys with the operator before launch.

The signing properties can stay outside source control:

```sh
python tools/build_android.py --api-url https://YOUR_DOMAIN/api/v1 --key-properties /PRIVATE/PATH/key.properties
```

The builder rejects optimized test signing. Configure the final Android OAuth
package/certificate and backend callback before provider acceptance. Do not
change the encryption key of an existing database without re-encryption.

## Backup and monitoring installation

1. Mount independent network backup storage at `/mnt/naivisense-backups`.
   The backup tool requires a dedicated Linux NFS/CIFS/SSHFS/Ceph/Gluster mount;
   a local disk or loopback mount is rejected. The operator must also verify
   that the network destination is an independently recoverable host. Configure server-side retention,
   restricted access and transport encryption appropriate to the chosen mount.
2. Keep `BACKUP_ENCRYPTION_KEY`, `NAIVISENSE_READY_URL` and
   `OPERATOR_ALERT_WEBHOOK` in root-readable `/etc/naivisense-operations.env`.
   Keep application configuration in protected `.env.production`.
3. Place the app at `/opt/naivisense`, create `.venv-ops` with the locked backend
   dependencies, and install `deploy/naivisense-{backup,monitor}.{service,timer}`
   into systemd. Run both services manually and inspect their exit results before
   enabling their timers. No timers were installed on this Windows machine.
4. The backup timer runs at 02:30 UTC daily. Backups briefly stop API writes to
   keep database/media consistent. The tool encrypts and authenticates database,
   media and field-key metadata, restores into a fresh isolated Docker project,
   checks recovery, cleans only its reserved project, then records success.
   A failed restore/cleanup does not produce a successful receipt.
5. The monitor checks readiness and backup freshness every minute. Production
   invocation requires an HTTPS alert receiver. Delivery failures and stale
   backups are unhealthy; failed webhook deliveries retry rather than being
   marked delivered. Prove the actual receiver gets an outage and recovery alert.

CI's restore drill uses disposable data. It is not an off-host backup of the
live server, evidence that timers are enabled, or proof an operator got an alert.

## API image rollback

Retain the previous reviewed image locally by immutable `sha256:` ID and record
its expected migration revision. Run:

```sh
python tools/rollback_production.py --env-file .env.production --image sha256:YOUR_RETAINED_IMAGE_ID --revision EXPECTED_SCHEMA --execute
```

The tool requires a running API, verifies the previous image's schema with no
network/data mounts, checks the live schema, and switches only the API image.
It never migrates/downgrades the database or deletes persistent volumes. If the
requested image fails readiness, it attempts to recover the original image.
The CI drill exercises same-image switching mechanics and encrypted recovery;
the actual prior production release must be rehearsed on production-like
staging before recording the deployment rollback gate as passed.

## Capacity evidence

Manually dispatch `.github/workflows/production-verification.yml` for 600 or
1800 seconds. It uses a fresh loopback-only PostgreSQL database, separate Redis
database, 250 distinct users, five centres, 50 clinicians/200 parents, two API
workers, 5 MiB synthetic media transfers and authenticated Socket.IO events.
AI uses a delayed local provider to test real shared quotas/leases without
provider charges or external patient data. Actual Gemini latency, external
networking, phone playback, worker delivery and hosting failover remain
separate acceptance checks. Thresholds require no unexpected failures, every
socket connected and correctly scoped, readiness after the run, bounded AI
leases and read/write p95 at most two seconds. Keep failed probe reports too.

The first 600-second run (`38916471564`) failed with 916 timeouts and lost
connections despite healthy final readiness. A focused regression reproduced
a completed request retaining its database connection during a separate audit
write. Database dependencies now use FastAPI function scope so the route returns
its connection before middleware audit work. Upload handlers run synchronous
database/file work in the worker pool, and session pages batch display-name
queries. The focused regressions pass; sustained-run artifacts, rather than
this implementation note, determine whether the workload gate passes.
