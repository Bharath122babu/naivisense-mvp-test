# AI features and next steps — 12 October 2026

**Later implementation:** [October 15 release report](UPGRADE_IMPLEMENTATION_2026-10-15.md). The original review below is historical. It does not describe the updated release. STT was subsequently requested and is now enabled as reviewed device speech input; TTS remains disabled.

Status: review of current source and a proposed improvement backlog. No new AI feature, provider call or deployment was performed for this review. Earlier live checks are recorded in [the October 8 pipeline report](MVP_AI_PIPELINE_2026-10-08.md); they do not establish current provider availability or clinical correctness.

## Current pipeline

Typed question → authenticated account → current centre and authorized child → fresh role-specific database facts → eligible reference guidance → Gemini → text response with supplied-record source labels.

Child records are read directly from the database. Vector retrieval is used for reference guidance, not to guess which child's records a user may access. Internal child IDs remain necessary to distinguish identical names even though the interface displays names.

The backend source defaults are `gemini-3.8-flash` for generation and `gemini-embedding-2`, 768 dimensions, for reference embeddings. Environment variables can override these values. `/api/v1/ai/status` reports configuration, not proof that the provider accepts requests. Provider credentials stay on the backend.

## Existing features

| Feature | Current behavior | Boundary or limitation |
| --- | --- | --- |
| Parent child chat | Explains the selected child's published plans and reported progress; stores child-specific history | Parent ownership is rechecked; private assessments, session notes and draft plans are excluded from parent chat context |
| Clinician child chat | Uses authorized child records, recent assessments, past sessions, plans, goals and progress | Centre and assignment checks apply; clinical history stays in the open screen rather than the parent thread |
| Child name resolution | Resolves accessible full names; clinicians can switch children by name in a message | Duplicate names require the correct profile; multiple children in one question are rejected; switching drops prior-child history |
| Therapy plan draft | Generates goals, interventions, outcomes and review criteria | Pending AI draft; role access and human review apply |
| Home support draft | Generates home activities, routines and monitoring guidance | A generated summary is not automatically a published HomePlan |
| Diet summary | Summarizes feeding/nutrition context including recorded allergies and restrictions | A summary is not automatically a published DietPlan |
| Reinforcement activities | Generates suggested activities with steps and success signals | Suggestions require review |
| Progress insights | Produces observations, uncertainty and review questions | Source records and synthetic provenance must not be represented as measured outcomes |
| Centre reference guidance | Centre heads upload text; retrieval supplies relevant chunks | Parent retrieval accepts explicitly labelled parent guidance; unlabelled guidance stays clinical |
| Draft list and approval | Lists authorized drafts and records approval | Approval of a summary is not the same as publishing a care plan |

These are backend capabilities. The therapist profile currently exposes chat, Therapy Plan, Home Plan, Activities and Insights buttons. Visibility and access are not uniform across all staff roles; the backend feature allowlists remain authoritative.

TTS and STT are both excluded as requested. The October 12 decision removes STT from the roadmap. Chat accepts typed text; the backend already reports speech input as disabled and no STT implementation was found. Children have no independent AI account.

## Parent and clinician context

Parents receive child profile information, recorded allergies/restrictions, current published home/diet plans, accepted goals and recent task/meal progress with verification status. Clinician intake fields, private session notes, assessments, internal plan notes and staff log notes are excluded. A centre head responding within a parent thread still uses parent context.

Clinicians receive additional authorized clinical records. Context is bounded and includes dates, source labels and omission notices. It uses recent records rather than the entire lifetime history. A supplied source label is not verification that every generated sentence is supported by that source.

The code requires recorded guardian external-AI permission in production-like mode. This guard is conditional; it must be reviewed before real child data enters any public test deployment. Synthetic data does not establish production consent handling.

## Improvements to make next

1. **Apply one visibility policy throughout the system.** Parent chat excludes session notes, but another parent API currently returns raw notes. Define private clinician fields and published parent summaries explicitly, then test all read paths and AI context together.
2. **Add AI-specific budgets and concurrency control.** General API rate limits are too coarse for provider work. Enforce per-user/per-centre usage budgets and a bounded provider concurrency limit. Return clear busy/quota errors without silently changing an answer or retrying indefinitely. Limits must also work across future replicas.
3. **Validate generated drafts against feature-specific schemas.** JSON parsing alone does not validate required fields, allowed values, safety fields or publication readiness. Validate before storing and before approving; keep draft approval separate from care-plan publication.
4. **Make provenance useful and checkable.** Show which records were supplied, their dates, verification state and omitted history. Reject unknown citation labels and evaluate whether claims are supported; citation-label validation alone cannot prove correctness.
5. **Handle provider failures deliberately.** Current requests have timeouts, but provider HTTP errors are largely mapped to a generic upstream failure. Distinguish quota exhaustion, timeout, unavailable model and authentication errors without exposing secrets. Add bounded retries only where safe, plus protection against duplicate submissions and duplicate drafts.
6. **Move long tasks to bounded jobs.** Reference ingestion currently embeds chunks synchronously, with a 90-second deadline. Large ingestion and slow generation need controlled queues, job status and retry/idempotency rules rather than unbounded request or worker accumulation.
7. **Evaluate the complete SDG journey.** Test every authorized role/child combination, multiple-child parents, duplicate names, reassignment, expired plans, missing records, provider failures, prompt injection, unsupported citations and cross-child history. Separately verify graph data and the records supplied to AI. Passing software tests does not validate all generated clinical answers.

Do not add speech transcription, speech output, audio chat recording or microphone permission prompts for AI chat. Video recording with audio is a separate existing feature; its microphone permission is not an STT feature and should not be removed merely to exclude STT.

## Source locations reviewed

- `backend/app/routers/ai_rag.py`: chat, draft generation, approval and reference routes.
- `backend/app/services/ai_context.py`: consent, child resolution and context projection.
- `backend/app/services/rag.py`: audience-filtered retrieval and ingestion.
- `backend/app/services/gemini.py`: provider calls and response parsing.
- `backend/app/config.py`: model defaults and runtime configuration.
- `naivisense/lib/data/repositories/ai_repository.dart`: frontend draft calls.
- `naivisense/lib/features/therapist/widgets/child/ai_drafts_section.dart`: therapist AI buttons.
- `backend/tests/test_ai_child_chat.py`: existing context, ownership, name-switch and failure tests.

This review inspected source; it did not rerun those AI tests or make a live Gemini request. The listed improvements remain unimplemented unless a later change report explicitly records completion.
