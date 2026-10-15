# Frontend and backend upgrade — October 15, 2026

This release implements the recorded session workflow and AI safeguards. It supersedes the October 12 source review; that review is retained as the original decision record. The user subsequently requested STT, superseding the earlier instruction to exclude it. TTS remains off.

## Implemented behavior

| Area | Frontend | Backend |
| --- | --- | --- |
| Parent privacy | Published therapist guidance and explicit summary-pending states | Parent-safe projections on session lists/details, note routes and reports; private observations, notes and outcome/follow-up resolution excluded |
| Session experience | Optional 1–5 stars and written feedback; edit, retry and staff reply | Ownership/eligibility checks, unique session/parent review, bounded comment, edit history, staff inbox and 30-day aggregates |
| Completion and history | Pending-review queue, complete paged session browser, cancelled/no-show states and missing-note-safe details | Independent outcome endpoint, audited corrections, attendance reconciliation and one completion notification |
| Clinical notes | Explicit unassessed scores, private fields, parent-summary publication switch, recovery/discard guard | Encrypted account/session drafts, seven-day draft cleanup, separate summary publication and completion |
| Follow-up | Staff assignment, due dates, open queue and resolution | Authorized ownership, bounded queries and durable overdue notices |
| Parent schedule changes | Cancellation/reschedule request with reason and preferred time; staff decisions with retry | One pending request per session/parent; atomic schedule/cancel + decision, conflicts/availability and current ownership rechecked |
| Notifications | Completion links open session details; published reviews link to child progress | Deduplicated persistent completion/reminder/change/review notices; minute reminder sweep and stale-job checks |
| Scores | Missing scores stay absent across forms, detail cards and trend lines | Nullable measurements retained; reports average measured values only; no automatic default score of 5 |
| AI work | Duplicate generation taps blocked; actionable failures; centre reference-job screen | Shared user/centre budgets, provider slots, strict feature-specific schemas, unknown citation-label rejection and role/child context checks |
| STT | Optional microphone in parent/clinician AI chat; editable transcript, start/stop, typed fallback; cancelled/old-account results ignored | Validated `input_mode=text|speech` on both chat contracts; identical child authorization and AI budgets; redacted telemetry records mode |
| Reference ingestion | Paged status, manual refresh and failed-job retry | Encrypted durable jobs, stable document identity, 64-chunk bound, centre/global admission caps including retries, safe replay |

Final note submission retains its completion action; staff can also record or correct the outcome independently without waiting for notes. Star ratings measure session experience. They do not enter developmental graphs or clinical AI progress measurements. No fabricated feedback was added to the synthetic dataset. A reviewed AI summary is not automatically a published HomePlan or DietPlan.

## STT boundaries

STT uses `speech_to_text` 7.3.0 and the device/browser speech service. It is not a server-hosted Whisper/Gemini transcription model. Speech-service availability, supported languages, online/offline behavior and silence limits depend on the device. The operating-system service may process audio remotely. NaiviSense does not upload or store an audio recording for AI chat, and never sends a transcript automatically.

Permission is requested only when starting voice input. Recognition is bounded to 45 seconds per attempt; the operating system may stop sooner. Users stop, review names/details, edit and send through the existing authorized text API. Denied/unavailable speech leaves typing usable. App backgrounding, child changes, account changes and screen closure cancel recognition. Android recognizer discovery and microphone permission are included; Apple permission descriptions are added, but no iOS binary was built.

Official package behavior and platform requirements: [speech_to_text](https://pub.dev/packages/speech_to_text). No TTS or audio-answer playback is included.

## Architecture and limits

The updated inventory contains **184 business HTTP operations across 148 paths**, plus operational probes. Business requests go to their own resource handlers, not to `/health`. Role groups share authorized resources; replacing them with four giant endpoints would not improve capacity.

AI defaults are 10 requests/user/minute, 40/centre/minute, 500/centre/day and two shared concurrent provider calls. Production configuration exposes these values. With Redis configured, atomic counters expire in Redis; an outage returns a clear retryable error instead of silently resetting budgets. The single-instance demo uses shared database counters. Provider leases expire after a crash. Calls have bounded deadlines and output size; synchronous generation remains bounded rather than automatically retried. Reference ingestion uses the durable queue. Automatic queueing of every generation request is a later extension.

Session repositories and the new session/reference workflow screens fetch explicit pages with Load More. Existing legacy collection consumers still use the compatibility auto-pagination contract, bounded to 10,000 items; converting every older list to a paged/search screen remains follow-up work. Private API responses remain `no-store`. Bundled static assets receive a short public cache lifetime. There is deliberately no general shared cache of private care responses without scoped keys and invalidation.

The public test server remains a **single worker with SQLite on a free resumable sandbox**, reached through the existing Vercel gateway. It has cold starts and snapshot/lifetime limits. It has no separate-host failover or horizontal load balancing. Production Compose specifies PostgreSQL, Redis and Caddy; multiple processes in one service do not provide host redundancy. No paid hosting was created.

## Verification

- **766 Flutter tests passed** after the final STT changes, including transcript editing/no automatic send, denied permissions, cancellation during permission prompts, late results, feedback retry, note edits and dialog Save behavior.
- Static Dart analysis reported **zero errors and zero warnings**; informational style/deprecation findings remain.
- **261 backend tests passed with zero skipped tests** on disposable PostgreSQL 18.0 + pgvector 0.8.1 + Redis 8.0.5. This includes real row-lock races, refresh replay, feedback uniqueness, change-request uniqueness, worker claims and seeded migrations. These versions do not validate the exact PostgreSQL 17/Redis 7 production Compose images.
- The final SQLite suite passed **248 tests**, with 13 PostgreSQL/Redis-specific tests intentionally skipped; all of those checks ran in the PostgreSQL/Redis suite.
- Migrations 0001–0007 passed on PostgreSQL. A seeded migration retained session notes and nullable measurements. The hosted SQLite dataset was also backed up and migrated on an isolated copy: existing clinical rows and their original fields matched before/after byte-for-byte at the query level.
- Short isolated REST probe: 250 virtual clients sharing three synthetic families, one request every six seconds, 1,000 requests including 10% encrypted draft writes, all HTTP 200. Over 30 seconds: 33.4 requests/second, p50 15.1 ms, p95 563.4 ms, p99 700.9 ms, maximum 849.8 ms, readiness remained healthy; server peak RSS 187.6 MiB. This localhost probe excludes internet latency, uploads, external AI, phone interaction, soak tests and failover. It is not a guarantee for 250 real active users on the free SQLite demo.
- APK 1.0.2-test, version code 9, ARM32/ARM64, existing test certificate verified. SHA-256: `f26ba74f3d358870986729dbc0c89cfa75d01412f4d1268d5c5328b48b640ed8`.
- Web build receipt verifies compiled output matches frontend source. Source packaging checks CRC, source byte equality and excludes runtime credentials, databases, uploads, APK, signing keys and local dependencies.

## Remaining independent acceptance

Actual microphone capture, recognition accuracy and permission behavior require a physical-phone check; automated tests use a fake recognizer. Public browser inspection was unavailable under the saved browser access setting, so no new browser screenshot/phone walkthrough is claimed. Existing Google Calendar integration retains its authorization and job contracts; no new upstream Calendar event or end-user consent flow is claimed by this release. Live Gemini availability is reported separately from software tests; configured credentials alone do not prove provider service or clinical correctness.

Before real records or broad production rollout: validate the exact production images and restricted role, exercise restore/failover, run sustained mixed traffic including uploads and bounded AI, review consent/data retention, and complete the remaining legacy list pagination. The tested software changes do not make the free demo highly available or prove every generated clinical answer.

Endpoint inventory: [October 15 CSV](API_ENDPOINT_INVENTORY_2026-10-15.csv). Original scope: [system decisions](SYSTEM_DESIGN_DECISIONS_2026-10-12.md) and [AI notes](AI_FEATURES_AND_NEXT_STEPS_2026-10-12.md).

## Public release verification — October 15

The updated public server is ready on migration `0007_session_workflows`. All **17 existing SDG accounts across seven roles logged in successfully**. Role-specific collection/queue reads passed; parent session-note projection and private clinician draft write/read/delete isolation passed. A real Gemini response using a synthetic child returned HTTP 200 through the reviewed `input_mode=speech` text contract. This is an API/transcript check, not physical microphone verification. The public APK download matches the local APK SHA-256. Existing accounts, clinical data and credentials were retained.

Share [the APK download](https://naivisense-mvp-testing.vercel.app/apk). [Open the public MVP](https://naivisense-mvp-testing.vercel.app). Full source archive: `NaiviSense-MVP-source-2026-10-15.zip`; it excludes private runtime data and credentials.
