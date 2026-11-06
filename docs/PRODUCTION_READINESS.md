# Production readiness

Reviewed on 6 November 2026, Asia/Kolkata.

**Clinic-pilot preparation has advanced; wider launch acceptance remains open.** Managed PostgreSQL, the three previously failing races, encrypted off-host recovery, small-load verification and local dependency-outage drills now pass. Final-host deployment, activating the prepared backup schedule, external-service acceptance and device releases remain open. The user explicitly deferred the 1,000-user workload.

This report covers the final local audit on `feature/centre-navigation-clean-handoff`. Its starting commit is `2feb05338dcd06f7a9cdb9131e9079fd9f38a425`. The user authorized final publication to this feature branch on 6 November after local verification. Source delivery does not close the remaining launch gates. The authoritative backend design remains in the local, Git-ignored `BACKEND_PLAN.md`.

## Final database decision

| Item | Selected contract |
| --- | --- |
| Launch database | PostgreSQL with pgvector |
| Reference deployment | PostgreSQL 17 through the existing production Compose configuration |
| Tested compatibility baseline | PostgreSQL 16, 17 and 18 with Redis in CI |
| Application driver | psycopg 3 through SQLAlchemy |
| Current configured managed target | `naivisense_current` on PostgreSQL 18.6 with pgvector 0.8.6 |
| Required schema | `0013_active_chat_threads`, 50 ORM tables and 768-dimensional reference vectors |
| Runtime credentials | Separate restricted application role |
| Migration credentials | Separate owner/migration connection |
| Schema changes | Reviewed Alembic migrations before startup |
| Remote connections | Certificate and hostname verification with the provider's trusted CA |
| Failure behavior | PostgreSQL errors remain explicit failures. The application has no automatic SQLite failover |
| Local application | Uses the required private PostgreSQL profile through `tools/run_local.py` |
| SQLite preservation | Frozen pre-cutover snapshot and original cohort retained for reviewed recovery |

`REQUIRE_POSTGRES=true` is now explicit in the backend, managed-test and production templates and in the production API container. An explicit PostgreSQL or managed-data requirement is checked in every environment before the application engine is created. The dedicated production migration command also rejects a missing or SQLite database URL before applying schema writes.

Managed connection aliases `postgres://` and `postgresql://` are normalized to the installed psycopg 3 driver by both application startup and Alembic.

The user approved the Vercel team connection. Inspection found PostgreSQL 18.6, pgvector and two older application databases at schema `0008_centre_membership`. The saved connection was an owner credential. The inspected older cohort had 17 accounts and 10 children, all marked synthetic, with the same account and child identities as the local cohort.

A separate `naivisense_current` database was created in that existing project. Current migrations were applied, and a dedicated `naivisense_current_app` login passed the effective privilege guard. Client TLS was verified with certificate and hostname checking. The existing public MVP and its prior database configuration remain separate.

The local app was stopped before a frozen SQLite backup was taken. The existing copy utility passed its preflight, copied all 50 application tables and verified row counts and content hashes for 7,429 rows. Account/child identities, credentials and the field-encryption key were preserved. A required private `.local/database.env` profile now selects PostgreSQL. Its `.local/database.required` marker prevents silent SQLite fallback if the connection file is lost. Private files are ignored by Git and have restricted local file permissions.

The app restarted successfully on PostgreSQL. All 17 accounts signed in. The six clinical/parent role checks loaded authorized children, selected-child details and AI availability. Parent schedules and plans, therapist ratings and the centre feedback summary also loaded successfully. These were application checks using the copied synthetic records.

Startup also refuses to replace missing or corrupt signing/encryption keys when a database or PostgreSQL profile already exists. Preserve `.local/dev_secrets.json` with its original field-encryption key and include that key in the reviewed off-host recovery procedure.

For remote PostgreSQL, `sslmode=verify-full` verifies both the certificate chain and server hostname. The private-network Compose deployment has a different network boundary and must keep database ports private. [PostgreSQL SSL documentation](https://www.postgresql.org/docs/17/libpq-ssl.html)

## Fixes completed in this audit

| Finding | Correction | Verification |
| --- | --- | --- |
| Explicit PostgreSQL requirements were checked only in public-test mode | Enforce database requirements before application engine creation in development, test, testing, staging and production paths | Six regression cases reproduced the bypass before the fix |
| Production migration entry could use the generic SQLite default | Require an explicit PostgreSQL URL before the dedicated production migration command applies schema changes | Missing-URL and SQLite regressions |
| Application and Alembic interpreted managed-provider URL aliases differently | Reuse the same URL normalization for runtime, Alembic and the production migration connection | Three URL-scheme regression cases |
| Runtime database checks covered direct role flags incompletely | Check administrative flags, inherited administrative memberships, schema creation and protected-history privileges at startup, readiness and the PostgreSQL verification command | Local policy/readiness tests and an expanded disposable-PostgreSQL role regression |
| Flexible weekly care items disappeared from later-day centre summaries | Use the same calendar-week completion boundary in parent lookup and centre task/meal summaries, count one weekly occurrence and reset at the next week | Approved, pending, completed, rejected and next-week regressions |
| Current guide described an older schema and implicit child switching | Update the guide and backend register to the current database and explicit child-selection behavior | Documentation checked against source |
| Commit hooks repeated audience reads and outbox writes while clinical locks were held | Read the current audience once per transaction, batch revision upserts and enqueue distinct refresh jobs in bounded batches | Three real managed-PostgreSQL race regressions pass at the unchanged 2,000 ms lock timeout; 130-recipient regression preserves active delivery leases |
| Earlier redesigns left unused helpers and frontend modules | Remove unused OAuth/recovery wrappers, an unused serializer import, the superseded child-header widget and its isolated tests, and the unused task-toggle provider | Source-reference/import graph review, full PostgreSQL/Redis and active Flutter suites |
| Managed recovery receipts were invisible to the backup-age monitor | Include the common status, backup identity and verification/source timestamps after successful restore and cleanup | Current-database restore receipt and monitor checks |
| Managed recovery assumed Blob credentials even when no media existed | Support explicitly configured local referenced media and skip provider access for empty inventories | Local-media, empty-inventory, missing-file and invalid-backend regressions |
| Credential metadata was limited to 16 KB despite containing the media inventory | Use an explicit configurable `BACKUP_MAX_METADATA_BYTES` budget, default 16 MiB | A 1,000-object metadata inventory verifies; configured smaller/invalid budgets fail explicitly |
| The new current database lacked independent recovery proof | Provision a separate read-only backup role, encrypt a consistent snapshot, restore it, publish only approved encrypted components and restore the downloaded private Blob copy | Full table-content comparison, field-key recovery and no restored API/email workers |
| The email retry regression assumed no older pending account mail | Verify priority for every claim until the target account email runs, allowing older account emails first | The previously failing reordered 58-test selection now passes; priority and retry assertions remain enforced |

The role guard uses PostgreSQL privilege and membership inspection, including the effective access available through other roles. [PostgreSQL privilege inspection documentation](https://www.postgresql.org/docs/17/functions-info.html#FUNCTIONS-INFO-ACCESS-TABLE)

## Implemented application foundation

| Component | Completed in source |
| --- | --- |
| Identity and access | Phone/password sessions, refresh rotation, invitations, centre admission, guardian and assignment checks, account revocation and role-specific field projections |
| API reliability | Structured errors and request IDs, bounded requests, idempotent accepted commands, edit-version conflicts, continuation paging and retry handling |
| PostgreSQL | Versioned migrations, indexes and uniqueness, transactions and row locking, separate migration/runtime roles, bounded pools and connection budgets |
| Care workflows | Child records, assessments, goals, published plans and reviews, evidence verification, attendance, sessions, parent feedback and follow-ups |
| Scheduling | Weekly availability, exact therapy assignment, conflict checks, centre-local dates and blocked-recurrence reporting while preserving completed care work |
| AI | Gemini, DeepSeek and MiMo adapters, one explicit generation provider, selected-child context, parent field restrictions, provider-specific consent, separate reference permission and bounded provider work |
| AI safety | Structured drafts, clinician publication, current-access/source revalidation, bounded source context and optional-reference degradation |
| Load controls | HTTP, authentication, upload, socket, database and AI budgets with bounded concurrency |
| Redis and realtime | Shared counters and Socket.IO delivery, current-audience checks, resource revisions and reconnect invalidation |
| Background work | Durable database outbox, worker lanes, leases, bounded retries, failed-job visibility and reasoned operator disposition |
| Private media | Authorization, registered asset metadata, size/type limits, configurable private storage, scanner gates and recovery tooling |
| Recovery | Encrypted database/media/key backup tooling, isolated restore checks, image-switch rollback mechanics and deployment identity checks |
| Frontend | Responsive Flutter web build, Android/iOS source, role guards, account recovery states, child-scoped chat and tested layout/error paths |
| Synthetic cohort | Current-schema relational checks, varied linked care histories, ratings, reviews, requests and follow-ups |

Production AI and reference-processing examples remain disabled until their provider, data-permission and clinical acceptance gates are closed. An unconfigured production scanner disables private uploads. These are explicit capability states in readiness.

Redis failure does not permit unlimited requests. Configured shared-limit and broker failures can reject affected work. PostgreSQL is the durable authority for care records and accepted jobs. Cross-region failover and database promotion require infrastructure configuration and a measured drill.

## Verification and evidence

| Check | Evidence and scope |
| --- | --- |
| Full PostgreSQL/Redis application regression | 629 passed, zero failures/errors/skips, on newly owned disposable PostgreSQL/Redis; source unchanged during the run |
| Additional recovery checks | 43 passed after the publication/metadata-budget additions; includes corrupted downloads, failed restores, wrong source identity and no unrelated-file publication |
| Reordered cleanup/delivery checks | 58 passed, including the former queue-order failure |
| PostgreSQL profile/key regressions | 31 passed, including profile loss, corrupt/lost-key recovery, invalid settings and preservation of non-database settings |
| Fresh managed PostgreSQL checks | The three previously failing concurrency cases now pass at the original 2-second lock timeout in a separate disposable managed database. The managed-role regression also passed |
| Current full Flutter suite | 1,066 passed, zero failures; 23 isolated tests for the unused header were removed with that widget |
| Flutter analysis | Passed `--no-fatal-infos`, zero errors or warnings, 140 informational lint findings |
| Release web build | Passed with a matching source/build receipt. Optional WebAssembly compatibility warnings remain in dependencies |
| Current local runtime | PostgreSQL at schema `0013`. Both `/health` and `/ready` returned 200, with durable delivery reported healthy |
| Actual application smoke | All 17 logins passed, with role-scoped child/care reads, schedules, plans, ratings, feedback and AI-status checks |
| Cutover data proof | 50 tables and 7,429 rows passed the copy utility's content verification before application startup |
| Frontend route audit | 116 detected calls, 104 unique call shapes, 198 mounted backend method/path pairs, zero unmatched calls |
| Schema audit | 50 ORM and migration tables matched, vector dimension 768 |
| Frontend static inventory | 440 Dart files, 24 declared packages, zero inventory problems; conditional web video implementation retained |
| Dart dependency audit | 134 packages checked through OSV, no reported vulnerable packages in this run; no new dependencies added |
| Synthetic relational checks | Passed against the marked local cohort |
| Previous remote CI baseline | Commit `2feb053` passed SQLite, PostgreSQL 16/17/18 with Redis, Flutter, dependency audits, capacity smoke and container/recovery mechanics |
| Previous CI test counts | SQLite had 596 cases with 18 integration skips and no failures. The inspected PostgreSQL 17 artifact had all 596 cases pass without skips |
| Previous CI capacity scope | 50 virtual users for 36 seconds, zero unexpected failures, source unchanged during the run |
| Managed backup evidence | Scheduled backup and restore succeeded on 5 November against older `main` commit `f391fec05f8a14f1fe6f7bfd80302738bee8de23` |
| Current-database recovery | Read-only source backup, isolated PostgreSQL 18 restore and downloaded private off-host restore passed for all 51 public tables, 7,486 rows and the existing field key; no source rows changed by backup |
| Current small-load workload | 50 synthetic users, 2 workers, about 66 seconds elapsed, 538 HTTP attempts, 50 sockets retained, zero unexpected failures; AI was a delayed local simulation |
| Dependency outages | Real disposable Redis/PostgreSQL stop/start and API process restart passed. Redis loss rejected affected requests with 503; PostgreSQL loss returned database 503 and kept liveness available; recovery restored readiness |
| Container/rollback rehearsal | Restricted production startup, image switching, injected-public-health-failure rollback and encrypted database/media/key restore passed on disposable services |
| Workflow validation | Actionlint with ShellCheck passed for all workflows, including the new recovery workflow and the release dependency-outage step |
| Final restarted runtime | `/health` and `/ready` return 200 at schema `0013`; delivery and recent-backup checks pass, web build matches source, and all 17 existing synthetic accounts sign in with authorized directory reads |
| Exact-commit remote CI | Required on the final feature-branch push; inspect the latest commit's Actions results before merging or deploying |

The current 50-user check is local workload evidence. The user deferred the 1,000-user workload. Earlier 250/1,000-user results do not certify this source or the final host. No registered-user/account cap was found in the inspected provisioning and access paths. Request, pool, payload, outbox-batch and provider limits remain deliberate operational protections.

The earlier SQLite-only result was 593 passes and 18 integration skips. The new full PostgreSQL/Redis run replaces that as the current application regression evidence. Later focused recovery tests cover the final backup-tool changes. A managed-role test cleanup that assumed unavailable `DROP OWNED` privileges was corrected by revoking only the test's own grants.

The reproduced laptop-to-cloud failures held locks across 32–52 queries and approximately 3.1–5.0-second transactions. Batching transactional resource notifications reduced representative successful writers to 18–21 queries and approximately 1.8–2.0 seconds. The three race assertions now pass without increasing lock timeouts or removing authorization, deduplication, row locks or durable delivery. Final-host latency and capacity still require acceptance. The previous remote CI applies to its committed baseline; the final feature-branch commit needs its own successful CI run.

## Clinic pilot operations

The final source delivery targets `feature/centre-navigation-clean-handoff` following explicit user authorization. PostgreSQL is the final database. Keep the current synthetic cohort explicitly marked and separate from future real records. Calendar credentials, real child inputs and clinical acceptance are follow-up inputs from the clinic.

The original managed backup job and older databases remain intact. The current database has its own `naivisense_current_backup` read-only login and an independent encryption key. Its encrypted recovery files are in the existing private Blob store under `naivisense/recovery/clinic-pilot/<backup-id>/`. The separate key and scheduler credentials are stored in the private repository's `clinic-pilot-recovery` environment, limited to `main` and the current feature branch. No plaintext backup or private key was committed.

`.github/workflows/clinic-pilot-backup.yml` is included in the feature-branch source delivery. The repository variable `CLINIC_PILOT_BACKUP_ENABLED` is explicitly `false`. The daily 05:00 UTC schedule is inactive until the reviewed workflow is pushed to the default branch and deliberately enabled. Its secondary GitHub artifact retention is seven days. Blob copies are append-only from this tool; automated expiration, a final retention policy, PITR and final-host RPO/RTO are still open. Do not claim scheduled coverage from a successful one-time restore.

The workflow expects media in the configured private Blob prefix. The current cohort has zero referenced media objects. Local referenced-media backup is also implemented for a trusted runner with an explicit `UPLOAD_DIR`. Before real uploads, select and verify the corresponding source and scheduler access; do not silently treat a missing asset as an empty backup. `MANAGED_BACKUP_EXPECTED_DATABASE=naivisense_current` rejects a wrong source. `--publish` requires a matching successful restore before publication, verifies every downloaded component and restores that downloaded copy before writing off-host success.

Reproducible checks from the repository root:

```sh
python tools/verify_hardening.py --mode postgres
python tools/verify_linux_capacity.py --users 50 --duration 60
python tools/verify_dependency_outages.py
# Supply private backup settings through the process environment on a trusted runner.
python tools/managed_backup.py --output PRIVATE_NEW_BUNDLE_DIRECTORY --publish
```

The release workflow now includes the disposable dependency-outage check. This verifies failure and recovery mechanics locally; it does not install final-host monitoring or prove human alert receipt.

Final review inverted the expected-database safety check temporarily. Its regression failed as intended; the original source was restored and all 43 recovery checks passed again. Detailed receipts, source fingerprints and raw test logs remain under ignored local/verification directories. The user subsequently authorized committing and pushing the reviewed source to the feature branch. No public deployment is part of that authorization.

The owned disposable database and its test roles were removed after diagnosis. The active `naivisense_current` database remains available.

The existing capacity verifier requires read and write p95 at or below 2,000 ms, no unexpected failures, connected sockets with correct audience delivery, successful outbox resync, readiness after load and bounded provider leases. Repeat the selected workload on the actual launch topology. The user deferred the 1,000-user test; it is not part of this delivery.

Private local test/build logs remain under `.local/final-audit-*` and `.local/postgres-*`. Remote baseline evidence is attached to the existing repository CI runs. [Source CI baseline](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/42028277955), [managed backup baseline](https://github.com/Bharath122babu/naivisense-mvp-test/actions/runs/41945036380)

## Open production gates

| Gate | What remains | Evidence needed to close it |
| --- | --- | --- |
| Review and release | Final feature-branch publication is authorized; production acceptance remains open | Review the diff and require CI for the exact release commit before merge/deployment |
| PostgreSQL production service acceptance | Managed PostgreSQL connectivity, schema, TLS and runtime privileges are verified for the current synthetic cohort | Accept provider region, capacity, operational ownership, recovery policy and the final production configuration |
| Launch dataset | Current synthetic cohort has been copied and the local app switched successfully | Establish the real-data cohort boundary and production accounts before admitting real records |
| Final host and domain | Repository-level production host/user/root variables and SSH credentials were absent from the inspected repository configuration | Configure the chosen host, HTTPS origin, pinned host keys and release identity. Environment-level or external configuration still needs inspection |
| Database recovery | A consistent current-database dump and off-host retrieval/restore now pass; failover and final-host targets remain unmeasured | Select RPO/RTO, configure provider PITR where required and rehearse failover on the chosen infrastructure |
| New database backup coverage | One-time independent restore passed; read-only credentials and a separate workflow are prepared | Review and merge the workflow to the default branch, deliberately enable its schedule, then verify an actual scheduled run. The schedule remains disabled during feature-branch delivery |
| Backup retention | Legacy artifacts retain two days; the prepared pilot workflow retains seven days and private Blob copies have no automatic deletion | Approve retention and key custody, configure expiration and verify recovery over the required period |
| Redis | Actual launch instance, TLS, persistence and restart behavior are unverified | Verify all workers use the same service and exercise outage/reconnect and shared limits on the final host |
| Media and scanner | Final durable store, scanner and legacy asset scan state are unaccepted | Verify private upload/download/playback, size limits, infected-file rejection and scanner/storage outage behavior |
| Recovery email | A received real password-reset flow on the final domain is unverified | Configure the sender and test receipt, expiry, single use, replay and revoked-account behavior |
| AI | Gemini API terms prohibit clinical practice/medical advice and prohibit sensitive or personal inputs to unpaid services; synthetic technical testing does not establish permitted clinical use | Resolve permitted product/provider/contract and intended scope before real-patient clinical AI. Paying for API access, clinician review and guardian consent do not independently remove the clinical restriction. Then verify data terms, evaluate cases and test quotas/timeouts |
| Secret handling | A provider key was shared in chat, and synthetic credentials are documented | Rotate exposed provider credentials before real-data use, create production accounts and preserve existing field-encryption keys when migrating ciphertext |
| Clinical/privacy operations | Working access/publication rules are implemented. Retention, correction, export/deletion requests and clinical acceptance remain incomplete | Assign accountable reviewers and record the accepted rules and operational procedure |
| Published policies and legal acceptance | No public Terms/Privacy documents or versioned legal-acceptance flow were found. Guardian/AI consent records are a separate technical control | Finalize clinic identity/contact details, policy text and retention/payment decisions; add accessible documents, versioned acceptance, guardian-authority evidence and rights-request handling |
| Monitoring | Source includes readiness, bounded private logs and alert tooling. Final-host alert delivery and ownership are unverified | Verify alert receipt, escalation, failed-job handling, disk/database pressure and recovery notification |
| Load and failure acceptance | Three managed races, the 50-user local workload and disposable dependency-outage drills pass | Repeat relevant checks on the final host with real service configuration. The 1,000-user test is deferred by the user |
| Rollback | CI proved container switching and injected-health-failure rollback using its reviewed test image | Identify the actual prior compatible production image, preserve its configuration and rehearse rollback against schema `0013` |
| Android | Production signing secret names exist, but the feature-branch CI deliberately skipped signing and APK packaging | Build the exact release APK/AAB against the final API, verify the certificate and perform physical install/update and role-flow testing |
| iOS | Source exists. No current signed iOS artifact or macOS/Xcode release evidence was verified | Provision signing, produce the release build and perform physical device and store acceptance checks |
| Responsive web | Automated tests and release builds pass. Final-domain browser acceptance is open | Test sessions/cookies, reloads, permissions, keyboard, downloads, media and account/child switching on deployed mobile and desktop browsers |

A logical dump and its restore rehearsal do not provide point-in-time recovery. PITR needs the provider's continuous backup service or a tested base-backup/WAL-archive setup. [PostgreSQL recovery documentation](https://www.postgresql.org/docs/17/continuous-archiving.html)

## Known feature work requiring a launch-scope decision

| Feature | Current state and supported behavior |
| --- | --- |
| Date-specific leave and extra hours | Expanded exception rules remain unimplemented. Existing weekly availability and conflict checks remain the booking contract |
| Required reason for centre-head scheduling override | Overrides are audited. A mandatory stored reason and the expanded exception policy remain unfinished |
| Authoritative free-slot API | Unimplemented. Manual selections are checked by the booking API |
| Parent and clinician three-tab workspaces | The centre-head shell is implemented. The other role shells remain proposed in the frontend plan |
| Parent AI assessment/session summaries | Upcoming appointments are included. Approved parent-visible historical assessment/session summary projections still need implementation and disclosure tests |
| Parent submitted-feedback history | Pending-feedback and per-session feedback APIs exist. A dedicated paginated own-submitted-feedback collection remains unfinished |
| Background mobile push | In-app inbox and foreground realtime exist. APNs/FCM registration, delivery and revocation are unfinished |
| Self-service retention/export/deletion | Complete workflows across every account and data type remain unfinished |
| Online settlement/refunds | The current finance feature is a manual ledger with review and history. Payment-gateway settlement, webhooks and bank refunds are outside the implemented contract |
| Voice and speech output | Device speech input with transcript review exists. Backend transcription and TTS remain disabled |

Close each selected feature before launch or explicitly leave the relevant capability unavailable and document the supported workflow. These items are separate from the verified bug corrections.

## Cutover and recovery sequence

1. Review the local changes and freeze the launch feature scope and accountable operators.
2. Inspect the actual PostgreSQL target and verify migration, runtime, backup and connection identities.
3. Choose the launch dataset. Keep synthetic and real-data cohorts separated and explicitly identified.
4. If importing an existing database, stop writers, take a consistent frozen snapshot and preserve its field-encryption key. Use `tools/migrate_sqlite_to_postgres.py` against an empty, already-migrated, explicitly named PostgreSQL target. Run its default preflight before `--execute`.
5. Apply Alembic through the migration owner and provision the restricted runtime role through `scripts/migrate_production.py`. Check schema, pgvector, privileges and integrity through `scripts/check_postgres.py`.
6. Configure the final API origin, Redis, private media, scanner, SMTP, signing and approved optional services.
7. Run exact-source CI, final-host role smoke tests, sustained/burst load tests and dependency-outage drills.
8. Retrieve and restore an encrypted backup independently, including media and the correct encryption keys. Verify revocations and corrections made after the snapshot before reopening restored service.
9. Rehearse the actual compatible rollback image and verify public readiness and release identity.
10. Complete physical Android/iOS and deployed-web acceptance, then begin the agreed monitored pilot.

The rollback path changes to a schema-compatible application build. It must preserve committed records and accepted jobs. Additive consent, clinical history and provenance migrations are protected against destructive downgrade.

The original SQLite cohort and frozen snapshot are retained. The current-schema database and restricted role were added within the existing managed project. The public MVP was not redeployed, the older application databases were not migrated, and the final source changes are authorized for delivery to the feature branch.
