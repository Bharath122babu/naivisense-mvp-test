# MVP component and API fixes — 6 October 2026

This is the retained first-pass report. The later [expanded workflow audit](MVP_EXPANDED_WORKFLOW_AUDIT_2026-10-06.md) contains the additional fixes, current test counts, current test address and remaining release checks. Old public links below have expired.

The reported child-enrollment problems were reproduced and repaired. This pass also checked frontend requests against the Python API, exercised all six enrollment steps, reviewed the other forms for the same validation issue, and ran the complete existing frontend and backend suites. The current build is for team MVP testing.

## Confirmed problems and fixes

| Problem | Result after the fix | Verification |
| --- | --- | --- |
| Gender and parent dropdowns supplied a font size without a foreground color, leaving popup text unreadable. | Menu text has an explicit readable foreground. | Widget tests at 390 and 1024 pixels; live public browser at 390 pixels. |
| Loading or failed parent requests removed the required parent field from the form. Next could advance without a parent. | The required field remains registered; Next is blocked, with a retry action for failures. | Failed-parent widget regression. |
| No parents gave a blank selector with no useful next step. | The form explains that a parent is required and opens the existing parent invitation screen without losing the child draft. | Existing enrollment rendering tests and source review. |
| Diagnosis, therapy-focus and goal cards displayed error messages but were not FormFields. | Required selections participate in form validation and block advancing/submitting. | Required-card regression and complete six-step journey. |
| Required-field errors stayed visible after correction. | Enrollment steps validate after an attempted advance. Thirty validated text/phone controls across 14 files also revalidate their own corrected input. Untouched fields remain quiet. | Child-name and login-password regressions; full screen suite. |
| Birthdays were converted to UTC before being sent, potentially saving the previous calendar day. | Child and therapist enrollment send `yyyy-MM-dd` calendar dates. | Captured six-step enrollment payload and calendar-date tests. |
| Report date boundaries were converted to UTC before formatting. | Reports send the selected calendar boundaries directly. | Real repository request/response regression. |
| The progress endpoint ignored `from` and `to`. | Sessions and work logs are filtered to the requested inclusive calendar range. Session boundaries and weekly grouping use the centre timezone. Invalid or reversed ranges return 422. | Backend HTTP regression with sessions around India midnight and dated logs. |
| Progress compliance counted unrelated attendance approvals against homework/meal totals. | Numerator and denominator now count the same filtered homework/meal logs, using their approval status. | Filtered and all-history compliance regression. |
| Child payment lists sent `child_id`, but the backend accepts `childId`. | The selected child's filter reaches the backend correctly. | Captured payment repository request and query-contract audit. |
| Choosing Online in an enrollment schedule still submitted Offline from a separate stale map. | The payload reads the schedule's actual enrollment mode. | Complete enrollment regression explicitly selects Online and checks its outgoing payload. |
| Later enrollment labels and caregiver choices overflowed on a phone-sized screen. | Section labels can wrap; caregiver and consent dropdowns expand within their available width. | Six-step interaction test at 390 pixels. |
| Historical caregiver/consent text outside the current option list could crash edit mode. | Existing values remain selectable and visible while editing. | Legacy Aunt caregiver/consent regression. |
| A removed therapist could crash a prefilled dropdown. | The selector safely renders as unassigned when the selected therapist is unavailable. | Removed-therapist widget regression. |
| Enrollment could submit no therapist, despite the API requiring one. | The form blocks submission until an available therapist is assigned; failed loading offers retry and empty lists explain the prerequisite. | Six-step regression checks that no API submission occurs before assignment. |
| Schedule start/end ordering was left to a late API rejection. | Invalid ordering produces a local explanation before submitting. | Source contract review; valid schedule submission regression. |
| Rapid enrollment calls could start overlapping requests. | Screen and notifier guards reject a second call while one is loading. | Source review and existing request-safety suite. |
| Date fields allocated new undisposed controllers during every rebuild and could update a disposed screen after picking a date. | A shared date field owns/disposes its controller, preserves the chosen date, clamps picker bounds, and checks its mounted state after awaiting. The adult cutoff uses calendar years. | Date selection through the complete enrollment journey and existing therapist form tests. |

## Audit coverage and results

- **727 Flutter tests passed.** The suite covers authentication, centre-head, therapist, parent, dietician, psychologist and lead-therapist screens, shared controls, repositories, uploads and request handling. This does not mean every possible interaction was manually exercised.
- **193 backend tests passed; 10 PostgreSQL/Redis tests skipped.** SQLite tests use disposable synthetic databases. No production database was migrated or modified during this pass.
- **122 literal frontend requests and 21 literal query maps** match **158 registered API methods**. The static check compares methods, path templates and literal query names. Dynamic paths, variable query maps, arbitrary payload values and external providers require runtime coverage; this check alone cannot certify them.
- The existing HTTP suite exercises the authentication boundary of all registered v1 methods and requests them as each application role, plus a real child/therapist/session CRUD journey. Expected validation and authorization failures are distinguished from server failures.
- Static import/package/role-route audit: **407 Dart files, zero problems**.
- Flutter analysis: no errors or warnings; existing informational style notices remain. The final analysis log is retained privately in `.local`.
- The rebuilt web app is served by the existing isolated test server. Public HTTPS readiness, synthetic login, document upload and retrieval, authenticated WebSocket access, logout revocation, secure cookies and CSRF checks passed.
- The optimized testing APK uses the existing test identity and signing key, ARM64/ARM32 libraries, and the verified HTTPS test origin. ZIP CRC, signature, compiled host, app label and complete public-download hash are checked. The current checksum is in `MVP_APK_VERIFICATION_2026-10-06.json`.
- Source packaging excludes local credentials, databases, uploads, APKs, signing keys, SDKs, caches and logs. Its build receipt checks that the included web build matches the source.

## Test distribution and remaining checks

- APK: https://household-order-news-sure.trycloudflare.com/downloads/MVP-testing.apk
- Web: https://household-order-news-sure.trycloudflare.com/#/login
- This remains a temporary tunnel to the owner's PC. The PC must be awake and online. A tunnel URL change requires rebuilding the APK. Independent hosting still requires completing the previously requested account sign-in steps.
- Physical Android testing by the team remains necessary; no physical phone was attached here.
- Existing stored birthdays were not automatically rewritten. Review dates entered with older builds, because the true selected date cannot safely be inferred from an already incorrect stored value.
- PostgreSQL migration and Redis integration tests still require disposable configured services. These results must not be described as production PostgreSQL verification.
- Recovery email, SMS OTP, Google Calendar and external AI integrations are not configured in this synthetic demo. Provider-backed behavior remains unverified.
- Existing video/document limits and production privacy/authentication requirements were preserved. Use synthetic child records for team testing.

This report documents the confirmed fixes and the boundaries of the checks; it is not a guarantee that future testing cannot find additional bugs.

![Corrected gender dropdown in the live test site at phone width](MVP_GENDER_MENU_2026-10-06.jpg)
