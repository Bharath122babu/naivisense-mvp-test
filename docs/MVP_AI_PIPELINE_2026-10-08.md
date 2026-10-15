# Child-aware AI MVP

Typed question → authenticated user and current centre → authorized child → fresh role-specific database facts → eligible centre guidance → Gemini → text reply and supplied-record references.

Child names are visible. Internal IDs remain behind the interface to distinguish identical names. A parent with one child is bound automatically. Parents with multiple children can enter the child's name or open Child AI chat from the correct profile. Ambiguous names are rejected. Clinicians and centre heads open Child AI chat from the child's profile; every request checks current centre membership and therapist assignment.

Parent context contains the child profile, allergies/restrictions, current published home/diet plans, accepted goals and reported task/meal progress with its actual verification state. It excludes assessments, session notes, internal plan notes, staff log notes, pending drafts and private intake fields. Centre heads reading a parent thread still receive parent context. Clinical chat includes recent completed assessments, past sessions, published plans, goals and progress. Chat cannot save or approve care plans.

Care records are read directly from the database on each request. Only reference guidance uses vector retrieval. Parent guidance must explicitly be uploaded by the centre head with `audience: parent`; legacy/unlabelled guidance remains clinical. Empty knowledge does not call the embedding provider. A knowledge-search failure is disclosed and generation uses the available child records. A generation failure returns an error, never a fabricated answer.

Context is bounded as valid JSON, with dates, source labels and omission notices. Source labels describe records supplied to the model; they do not prove that a generated statement is clinically correct. Caregiver-reported completion is distinct from approved verification.

Parent chat history is persisted and reused for the same child. Clinician chat history is kept in the open screen only, and cannot enter parent history. Both parent history access and new messages recheck ownership. AI telemetry contains model, timing and token counts, without messages or clinical content.

Provider configuration: `GEMINI_API_KEY` on the backend, generation `gemini-3.8-flash`, embedding `gemini-embedding-2` (768 dimensions). No key is included in the frontend/APK/archive. `/ai/status` reports configuration, not proof of provider acceptance. TTS is excluded. STT has not been implemented in this change.

The synthetic dataset is now imported into a fresh isolated test database. See SDG_IMPORT_2026-10-08.md for counts, transformation details and test-data limitations. The previous test database is backed up privately.

The corrected Gemini credential passed model listing, generation and embedding probes. The local launcher loads the private .local/team-test/.env before application settings. The credential remains outside the APK, frontend and source archive. The earlier HTTP 401 was a rejected credential value, not a TXT file extension issue.

Clinicians may switch by full child name in the message or through Change child. The backend enforces centre/assignment access, rejects multiple child names in one request and discards previous-child history on a switch. Parents remain bound to their own selected child.

Validation on the staged backend: all 17 synthetic logins, all ten children's assessment/graph records, a real clinician Gemini name-switch response, a real parent Gemini response and cross-family access denial passed. Automated Flutter tests: 755 passed, including clinician context switching; focused chat and progress rendering: ten passed. Provider acceptance does not establish that every generated clinical answer is correct; clinician review remains necessary.

Final backend regression: 211 passed; ten PostgreSQL/Redis integration checks skipped because no disposable integration services are configured. Static analysis: zero errors, zero warnings, 85 existing informational notices. Public API checks confirmed all 17 synthetic logins, ten children with graph/assessment records and working clinician/parent Gemini replies.
