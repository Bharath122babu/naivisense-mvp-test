# Production release gates — 16 October 2026

Status: **not approved for real clinical records**. A green CI run is not a
production deployment or a physical-device acceptance record.

The owner authorized completing all six gates, with no purchases or paid plans.
Preserve the public synthetic demo while preparing and verifying production.

| Gate | Required evidence | Current state |
| --- | --- | --- |
| Infrastructure | Running PostgreSQL/Redis, durable media volume, HTTPS, restricted runtime role, restart survival | Compose startup/recovery passed CI; public demo still SQLite/sandbox; no production host configured |
| Capacity | 250 distinct authenticated users, two workers, sustained REST/writes/uploads, authenticated sockets, bounded AI, latency/error report | Implementation and isolated execution in progress; provider latency must be distinguished from simulated AI |
| Phone acceptance | Actual Android device and signed production APK; enrollment/approval/session/feedback/media/network-recovery walkthrough | ADB inventory contains no devices; no physical acceptance claimed |
| External services | Verified SMTP sender, received recovery email, real Calendar consent and event lifecycle on final origin | SMTP absent; Google Cloud browser access denied by saved permission policy |
| Operations | Scheduled off-host encrypted backups, restore receipts, delivered alerts, deployed rollback rehearsal | Disposable recovery passes; actual off-host destination/alert receiver/production host absent |
| Security | Independent production secrets and signing identity; synthetic accounts excluded; final access review | Separate production setup to prepare; existing demo credentials remain demo-only |

Do not remove synthetic accounts from the shared demo as a substitute for a
clean, independently provisioned production database. Do not rotate the field
encryption key of an existing database without a verified re-encryption plan.

Verification tools and reports must record their environment, commit, duration,
workload, expected overload responses, measured latency and limits. Localhost
CI evidence does not establish capacity or failover on a different host.

Owner-dependent completion requires a reachable production host with durable
storage, verified SMTP sender, an authorized Google consent session, an off-host
backup destination, an alert receiver and a connected Android test device.
None of those may be replaced by a fabricated acceptance result.
