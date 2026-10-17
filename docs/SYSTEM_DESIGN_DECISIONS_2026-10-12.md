# System design decisions — 12 October 2026

**Latest caching/resource plan:** [Final caching, database/cache protection, bucket limits, media and CDN plan — October 17](CACHE_AND_RESOURCE_PROTECTION_PLAN_2026-10-17.md). This is the current implementation specification for those topics; the older observations below remain historical.

**Latest account/system update:** [Centre membership, approval and request handling — October 15, build 10](CENTRE_MEMBERSHIP_AND_SYSTEM_REVIEW_2026-10-15.md). This adds centre-ID applications and private activation, with 188 business operations across 152 paths. Four route names are not four backend servers.

**Later implementation:** [October 15 release report](UPGRADE_IMPLEMENTATION_2026-10-15.md). The original review below is historical. It does not describe the updated release. STT was subsequently requested and is now enabled as reviewed device speech input; TTS remains disabled.

Status: architecture assessment and proposed upgrade order. This document does not change application code, the database, the APK or the deployment.

## Endpoint hypothesis

The concern about overload is valid. Reducing the application to four HTTP endpoints would not increase capacity.

An endpoint is a method and route handled by the server. `/health` is a status probe, not the destination of business API calls. The router sends each business request directly to its appropriate handler. Having 162 available operations does not mean that 162 requests run simultaneously.

Capacity depends on concurrent requests, the work each request does, database contention, external provider latency, CPU, memory and the number of serving instances. Four giant handlers would still consume those resources and would make permissions, validation and maintenance harder.

Use clear modules for parents, children, centres and clinical staff, with multiple resource routes inside them. Shared resources can serve several roles when the backend applies the correct access checks. Do not duplicate every shared route for each role or create four independent servers solely to match four groups.

## Current implementation

- Backend: 162 business HTTP operations under `/api/v1`, across 132 distinct paths; `/health` and `/ready` are additional operational routes.
- Frontend: 128 literal request call sites, representing 115 unique method/path templates. These consume backend routes; they are not additional hosted endpoints.
- Seven account roles exist. A child is a record linked to a parent and clinical staff, without a separate child login.
- Authentication, centre membership, parent ownership and therapist assignment determine access. A name or frontend role selection never grants access.
- The public MVP uses one instance, one API worker and SQLite. It has no horizontal load balancing or separate-host failover.
- Production Compose defines PostgreSQL, Redis and Caddy in front of one API service. Multiple worker processes inside that service do not provide separate-host redundancy. This production stack has not been validated by the current audit.

## Proposed production flow

```mermaid
flowchart TD
    App[Android app / web] --> Edge[HTTPS ingress / load balancer]
    Edge --> API[API instances when measured demand requires them]
    API --> Modules[Parent / child / centre / clinical modules]
    Modules --> DB[(PostgreSQL)]
    API --> Redis[(Shared limits / selected scoped caches)]
    API --> Jobs[Bounded workers]
    Jobs --> External[AI / Calendar / email]
```

This diagram is a target architecture, not a description of the current public MVP. Start with a modular shared backend. Introduce independent services only when workload isolation or operational requirements justify them.

## Upgrade order

1. **Close parent-note visibility gaps.** Ownership checks exist, but the parent session-note route returns the complete note object. Separate published parent summaries from private clinician notes and enforce that separation across serializers, reports and AI context.
2. **Make lists load incrementally.** The backend paginates, but generic frontend fetching downloads subsequent pages automatically, up to 10,000 items. Introduce paged repository and screen contracts without breaking screens that currently expect complete lists.
3. **Bound expensive AI work.** Add per-user and per-centre budgets, provider concurrency limits, deadlines and clear overload handling. Use bounded durable jobs for long operations.
4. **Validate PostgreSQL and Redis before a production migration.** Run disposable migration, integration and recovery checks. Keep backups and do not infer readiness from SQLite tests.
5. **Measure before adding replicas.** Run realistic mixed REST workloads, uploads and bounded AI scenarios; inspect latency, throughput, errors, database locks, CPU and memory. Add API replicas with shared state and storage when the evidence calls for them.

## Rate limits and caching

Atomic database counters already enforce fixed-window rate limits across sessions/workers. Every counted request writes to the application database, which can become a SQLite bottleneck. Source defaults are 180 anonymous requests/IP/minute, 600 authenticated requests/user/minute and 60 authentication requests/action/IP/minute; deployed overrides were not independently recovered. Verify proxy IP attribution. Redis counters with expiration are a possible upgrade, not an existing feature.

Riverpod caches reads and refreshes on relevant events and account changes. Private API responses use `Cache-Control: no-store`; there is no general Redis read-response cache. Add server caching only for measured hotspots, with centre/user/role/child-aware keys and write invalidation. Cache versioned static assets separately from private care records.

## Evidence and limits

The current audit passed 58 focused backend tests and confirmed healthy live readiness. A disposable parent-note probe demonstrated missing field projection. Previous probes with 300 sockets did not establish capacity for 250 active users making sustained API and AI requests.

See [the detailed audit](API_ARCHITECTURE_AUDIT_2026-10-12.md) and [the endpoint inventory](API_ENDPOINT_INVENTORY_2026-10-12.csv).

Architecture references: [FastAPI deployment concepts](https://fastapi.tiangolo.com/deployment/concepts/) and [SQLite deployment guidance](https://www.sqlite.org/whentouse.html).

## Session feedback and other missing workflow pieces — October 12 addition

User decision: remove STT from the AI roadmap. TTS also remains excluded. See [the updated AI notes](AI_FEATURES_AND_NEXT_STEPS_2026-10-12.md).

This addition is a source review of session, attendance, review, notification and parent/staff screen code. Public browser access was blocked by a saved permission setting. No screenshots, live phone walkthrough or new runtime tests support these findings. Proposed changes below remain pending; no application code, APK, schema or deployment was changed.

### Existing features versus missing features

The existing `/reviews` resource represents clinician-written monthly/quarterly progress reviews, not parent satisfaction ratings. Its model has period dates and observations but no session reference or star rating. Parents can read published reviews; only authorized clinicians/centre heads can create or update them. Keep these progress reviews separate from parent session feedback.

The parent Session Details screen's **Session feedback** section displays clinician-entered “What Worked”, “What Didn't Work” and “Homework for You”. It has no parent review form or submission action. Rename it to a clear label such as “Therapist guidance” when adding a separate “Your session feedback” section.

| Finding | Evidence in current source | Proposed change | Priority |
| --- | --- | --- | --- |
| Parent 1–5-star session rating and written feedback are missing | No session-rating model, write contract, API or parent form was found; existing Review is a period-based clinical review | Add a distinct session-feedback resource, rating selector and written comment | High |
| No actionable completion-to-feedback workflow | `_submit_notes` marks a session completed; notes routes do not create a completion/feedback notification. Generic `dataChanged` invalidation exists but is not a persistent review prompt | Notify the parent once on an eligible completion, provide a deep link and keep a pending-feedback action in session details/history | High |
| Parent session history is incomplete | `child_detail_history_tab.dart` filters to `status == 'completed' && notes != null` | Include cancelled sessions and other past sessions, with explicit status and “summary pending” states; opening details must tolerate missing notes | High |
| Unobserved default scores can become recorded scores | `session_notes_screen.dart` initializes mood to calm and all four scores to 5; submit sends these values without requiring interaction | Require deliberate scoring, or an explicit “not assessed” value. Preserve the distinction between missing and measured scores in graphs and AI | High |
| Session completion and note submission are coupled | `_submit_notes` changes scheduled to completed after the start time; there is no separate note draft or summary publication state | Define session outcome, draft notes and parent-summary publication separately. Feedback should follow an actual session outcome, not depend on private notes being published | High |
| Follow-up has no closure workflow | `follow_up_required` appears in contracts, serializers and displays; no dedicated owner, due date or resolution flow was found | Add assigned staff, due date, status and resolution; provide a staff queue and an approved parent-facing explanation when appropriate | High |
| Unsaved notes can be lost | Note fields live in screen state/controllers; this screen has no draft persistence or unsaved-change guard | Add draft recovery and a discard warning, scoped to account/session; do not persist private notes unencrypted as generic preferences | Medium |
| Some note fields cannot be entered in the main form | Backend accepts observations, progress log, behavior/resolution notes and follow-up; the screen submits only mood, four scores, activities and three guidance texts | Align supported fields and staff roles with the form; separate private notes from published parent guidance | Medium |
| Parent reschedule/cancellation requests are missing | Session update/cancel endpoints allow therapist/centre head; no parent request resource was found | Let parents request a change with a reason; staff accept/decline, conflict checks apply and both parties receive the result | Medium |
| Session outcomes and attendance are not fully reconciled | Session routes use scheduled/completed/cancelled; Attendance separately supports present/absent/late | Define no-show handling and reconciliation with attendance, avoiding past sessions left indefinitely scheduled. Staff must be able to correct an outcome with a reason | Medium |
| Notification labels exist without matching automatic triggers | `session_reminder` and `review_published` are manual compose options; inspected backend jobs/routes have no scheduled reminder sweep or dedicated review-publication notification | Add deduplicated timed reminders and published-review notifications; preserve generic invalidation and respect notification settings | Medium |
| Success text claims an AI process that is not implemented here | Notes screen shows “Session notes saved — AI snapshot rebuilding”; chat context reads records on demand | Use accurate success text such as “Session notes saved”; do not imply a queued AI rebuild | Medium |

Scheduling/rescheduling/cancellation notices already exist. Attendance check-in, clinical review publication and generic realtime refresh also exist. Their presence should not be confused with an automatic pre-session reminder, a completion prompt or parent-written session feedback.

### Proposed parent feedback contract

1. Show a **Rate this session** action after an eligible completed session. Provide 1–5 selectable stars, an optional written comment and clear selected-state/accessible labels. Feedback is optional; skipping must not block care or app access.
2. Derive centre, child, parent and therapist linkage from the authenticated account and session on the server. Recheck current child ownership and session eligibility for every read/write. Do not accept client-supplied role or ownership as authority.
3. Store a dedicated `SessionFeedback` record with session, centre, child and submitting-parent references, integer rating, bounded comment and timestamps. Record the session therapist linkage; do not infer it from whichever clinician later opens the child profile.
4. Proposed MVP policy: one feedback record per session and submitting parent, enforced by a database uniqueness constraint; editing updates that record. Bound rating to integer 1–5 and comment to a documented limit, for example 2,000 characters. Retry/double-tap must not produce duplicate reviews. Preserve edit history when staff follow-up depends on an earlier version.
5. Suggested operations: `GET /sessions/{sid}/feedback`, `POST /sessions/{sid}/feedback`, `PATCH /sessions/{sid}/feedback` for the owning parent, plus a separately authorized centre feedback inbox. These are proposed routes, not existing endpoints.
6. Parents see their own feedback. Centre heads and authorized session staff receive only the feedback needed for their work. Add a reply/acknowledgement workflow if required; staff must not rewrite a parent's rating or comment. Keep feedback private to the care team unless the parent separately authorizes public publication.
7. A low rating can create a private service-follow-up item; do not treat a rating as a clinical diagnosis, an emergency alert or measured developmental progress. Existing concerns/alerts remain the route for care issues. Reviews must not replace safety reporting.
8. Show a success state, submitted rating/comment, save failure/retry and empty state. Preserve entered text on a failed request. Refresh related account-scoped providers after writes and keep cross-account caches isolated.
9. Centre aggregates should include review counts and date ranges, exclude unsubmitted records and explain that ratings measure service experience. Do not insert fabricated ratings for the synthetic demo or feed satisfaction scores into child progress graphs.

### Verification needed before shipping

- Owning parent can rate and comment; another family or centre cannot read or write that feedback.
- Cancelled, future and otherwise ineligible sessions are rejected by the server; absent/no-show policy is explicit.
- Ratings outside 1–5, decimals, oversized comments and duplicate submissions are handled correctly.
- Completed-session notification is emitted once, links to the correct child/session, and does not expose private clinician notes.
- Parent history remains usable with cancelled sessions and absent notes; detail screens never force-unwrap unavailable notes.
- Unassessed scores remain missing, not a default 5 or zero, across saved data, graphs, reports and AI context.
- Note draft recovery, discard confirmation, feedback retry and account-switch cleanup work on the phone.
- Staff feedback inbox, follow-up ownership and feedback edit/reply permissions behave consistently.

Suggested implementation order: parent-note privacy and session eligibility → session feedback model/API/UI → persistent completion prompt and staff inbox → full session history and deliberate scoring → follow-up/draft recovery → reminders and parent change requests.

Source anchors: `backend/app/models.py` (Session, Review, Attendance), `backend/app/routers/sessions.py`, `backend/app/routers/clinical.py`, `backend/app/contracts.py`, `backend/app/services/jobs.py`, `backend/app/services/change_events.py`, `naivisense/lib/features/parent/screens/session_detail_screen.dart`, `naivisense/lib/features/parent/widget/child_detail_history_tab.dart`, and `naivisense/lib/features/therapist/screens/session_notes_screen.dart`.
