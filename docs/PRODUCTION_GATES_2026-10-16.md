# Production release gates — 16 October 2026

Status: **not approved for real clinical records**. A green CI run is not a
production deployment or a physical-device acceptance record.

The owner authorized completing all six gates, with no purchases or paid plans.
Preserve the public synthetic demo while preparing and verifying production.

| Gate | Required evidence | Current state |
| --- | --- | --- |
| Infrastructure | Running PostgreSQL/Redis, durable media volume, HTTPS, restricted runtime role, restart survival | Compose startup/recovery passed CI; public demo still SQLite/sandbox; no production host configured |
| Capacity | 250 distinct authenticated users, two workers, sustained REST/writes/uploads, authenticated sockets, bounded AI, latency/error report | 606-second CI workload passed: 250 sockets retained, zero unexpected failures, read/write p95 59.4/79.1 ms; AI provider simulated; live host acceptance still separate |
| Phone acceptance | Actual Android device and signed production APK; enrollment/approval/session/feedback/media/network-recovery walkthrough | ADB inventory contains no devices; no physical acceptance claimed |
| External services | Verified SMTP sender, received recovery email, real Calendar consent and event lifecycle on final origin | SMTP absent; Google Cloud browser access denied by saved permission policy |
| Operations | Scheduled off-host encrypted backups, restore receipts, delivered alerts, deployed rollback rehearsal | Network-mount validation, fail-closed monitor, isolated restore cleanup and image rollback tooling implemented; actual destination/receiver/host absent |
| Security | Independent production secrets and signing identity; synthetic accounts excluded; final access review | Seven independent production secrets and RSA3072 signing identity generated privately; Gradle signing report passed; provider rotation/off-host key backup/final APK and access review pending |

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

Implementation and installation instructions: [production operations](PRODUCTION_OPERATIONS.md).
Actual phone scenarios: [device acceptance](PHONE_ACCEPTANCE.md).
Measured results and current release status: [verification results, 17 October](PRODUCTION_VERIFICATION_2026-10-17.md).
The new signing SHA-1 is `79:09:2A:4E:AB:DC:88:03:13:68:85:3C:EB:19:A7:74:28:17:3C:3D`.
This public certificate fingerprint is separate from the existing test APK identity.
