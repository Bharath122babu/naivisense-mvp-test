# Production deployment runbook

Use a Linux host with Docker Engine and Compose v2, a domain pointing at the host, reachable ports 80/443, persistent encrypted storage and an SMTP provider with verified sender credentials. This configuration is a candidate until the staging checks below succeed.

## Prepare

1. Build the web app with Flutter 3.47.5:

   ```sh
   cd naivisense
   flutter pub get --enforce-lockfile
   flutter test --no-pub
   flutter build web --release --no-pub --no-web-resources-cdn
   cd ..
   ```

2. Copy `deploy/.env.production.example` to root `.env.production`. Fill every required value. Generate separate 32-byte random hex values for both database passwords, both JWT secrets, OAuth state secret and field-encryption key. Hex database passwords avoid URL escaping mistakes. Keep the file private (`chmod 600 .env.production`), outside source control and backups that are not encrypted. Do not paste credentials into chat.
3. Set `PUBLIC_DOMAIN` to the bare hostname, `ACME_EMAIL` to the certificate contact and recovery SMTP settings to the verified provider. Keep optional AI/Google settings empty until their staging checks are complete.
4. Read `ACCOUNT_ACCESS_FIXES_2026-10-05.md`. PostgreSQL migration checks through `0006_centre_approval` must pass on disposable data before a real upgrade. Review existing data before migration: duplicate non-null payment provider identifiers prevent the new unique indices; legacy center-head accounts need ownership review. Preserve a verified database/upload backup before upgrading an existing installation.
5. Validate, build and start the deployment with failure-stage logging (Python 3.11 or newer on the host; the wrapper uses only the standard library):

   ```sh
   python tools/deploy_production.py --env-file .env.production
   docker compose --env-file .env.production -f docker-compose.production.yml ps
   ```

The migration service uses the database owner. It creates/restricts the runtime role and then exits. The API starts after migration success and Redis health. PostgreSQL, Redis and the API have no published host ports; Caddy terminates HTTPS and proxies requests. The API defaults to two workers with the shared Redis manager; `API_WORKERS` configures Uvicorn and requires the shared Redis Socket.IO manager when greater than one. Redis transports events; persisted jobs and rate counters live in PostgreSQL. The Flutter client uses WebSocket transport. Verify delivery across two workers before increasing the production worker count.

## Verify staging

```sh
docker compose --env-file .env.production -f docker-compose.production.yml exec api python scripts/check_postgres.py
curl --fail https://YOUR_DOMAIN/ready
```

Replace `YOUR_DOMAIN` with the configured domain. Readiness must report the revision in `backend/app/schema_version.py` (`CURRENT_REVISION`), rather than a historical hard-coded value. Verify certificates in a normal browser, production cookie flags and no tokens in JavaScript storage. Confirm public signup, delivery/resend/verification, login, recovery, logout, expiry, refresh and role isolation with synthetic accounts. Check the browser console and API logs without copying passwords/tokens.

Run the backend suite, route/schema audit and valid API journeys against a separate staging data set. Existing `tools/verify_v1_live.py` is localhost-only and intentionally uses synthetic local demo accounts. It is not a production data migration or an external integration test.

## Backups and operations

- Backend failure files live in the persistent `runtime_logs` volume at `/app/logs`. Every process restart creates `LOG-DATETIME.txt`; rotation keeps at most 20 files of 2 MiB and seven days. The host deployment wrapper writes its stage failures to `.local/logs`. Inspect a bounded service tail with `docker compose --env-file .env.production -f docker-compose.production.yml logs --tail 100 api migrate`; container logging rotates at 5 MB with three files per service. Frontend diagnostics stay in the browser console. See `LOGGING_2026-10-02.md` for custom codes, privacy and verification limits.
- Back up PostgreSQL in custom `pg_dump` format and the complete uploads volume at a consistent point. Encrypt backups with the operator's managed key and store off-host; set an explicit retention schedule. Never store unencrypted health-data backups beside the public app.
- Restore the database and upload archive to an isolated instance using the same field-encryption key, apply current migrations, then verify a synthetic child, a protected video and role restrictions. Record the tested recovery time. A successful backup command alone is not a restore test.
- Alert on failed backups/restores, email delivery, audit writes, 5xx/429, disk/memory and database health. Set log retention and restrict operator access. Test the alert destination.
- Inspect saved delivery failures with `docker compose --env-file .env.production -f docker-compose.production.yml exec api python scripts/manage_jobs.py`. After repairing the provider, retry a specific failure using `--retry JOB_ID`. Jobs use leased, at-least-once delivery with five attempts. Email can be duplicated if a worker crashes after sending but before acknowledgment; calendar inserts use deterministic event IDs. Online bookings report pending/failed sync, rather than inventing a meeting link.
- Create endpoints accept an actor-scoped `Idempotency-Key`. The updated Flutter client preserves it for uncertain retries for 23 hours; the server stores encrypted results for 24 hours. Lists accept `offset` and `limit` (1–200), with `X-Next-Offset` for continuation. Existing client repositories follow continuations; explicit page requests fetch one page.
- Pin deployed container image digests after staging build/scanning. Keep previous release images and schema-compatible rollback instructions. Do not run migration downgrades on live data without a reviewed restore/rollback plan.
- External integrations need valid credentials and staging journeys. Payment records are manual accounting entries; a center-head mark-paid action is not proof of provider settlement.
- Android requires its own signed build and device checks. Configure its API/socket URL to your HTTPS origin, rather than localhost.

Local commands `start_prebuilt_local.bat` / `python tools/run_local.py --no-build` remain available for development. Quick tunnels are public development previews and do not constitute the production deployment above.
