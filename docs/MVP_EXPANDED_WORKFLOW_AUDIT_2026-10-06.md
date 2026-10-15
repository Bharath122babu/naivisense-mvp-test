# Expanded component and API audit — 6 October 2026

This second pass extends the enrollment fixes to specialist workflows, lists, payments, clinical plans, uploads and account state. The app remains an MVP testing build. Passing checks do not guarantee that every device, external provider or production workload will work.

## Confirmed additional failures repaired

| Area | Failure | Repair and evidence |
| --- | --- | --- |
| Dietician creation | Save omitted the required plan title, so the server rejected an otherwise completed form. | Required editable chart title is submitted; actual screen payload regression and valid specialist HTTP journey. |
| Dietician foods | Ingredient names used `ingredients`, while the server and parent model use `foods`; the parent received no foods. | Submit named food objects under `foods`; captured screen payload and parent HTTP read verify the names. |
| Dietician validation | Invalid calories silently became zero; reversed plan dates reached the server. | Validate integer calories 0–10000 and end date after start date. |
| Dietician retries | Meal IDs changed on every attempt, defeating safe retries; removing a meal could reuse another card's dropdown state and leak controllers. | Stable meal IDs and widget keys; removed entries dispose their controllers. |
| Dietician partial success | A saved plan followed by a failed request update looked like a failed save and invited duplicate plans. | Preserve the saved result, explain the separate request failure, and leave the save screen. Regression verifies one create. |
| Diet draft response | Updating a pending draft parsed its AI-draft envelope as an approved plan, producing empty fields. | Parse `structured_content` through the draft model; approved responses retain their normal shape. |
| Plan clocks | Home/diet `copyWith` dropped centre UTC offsets during edits. | Preserve centre clock metadata in both models; regression checks both. |
| Draft access | A therapist in the same centre could edit another therapist's child's pending home/diet draft. | Recheck child assignment before either draft update; HTTP negative tests reproduced 200 before repair and now require 403. |
| Approval replay | An already approved draft returned its plan before checking the caller's current child assignment. | Check access before the existing-result branch for both home/diet approvals; same HTTP regressions verify replay denial. |
| Diet request ownership | Accepting an unassigned request left it unassigned, allowing another dietician to complete it. | Lock/reload the request and claim it on acceptance/progress/completion; second-dietician HTTP regression verifies denial. PostgreSQL concurrency remains unverified. |
| Payment retry | Failed payments offered Mark Paid, while the server allows failed → pending → paid. | Retry Payment now requests pending on mobile, desktop and tablet; actual screen callback and backend journey verify transitions. |
| Payment failures | Status-update errors escaped the button callback, without useful feedback. | Catch and show server/network errors, prevent concurrent updates to the same payment, refresh only after success. |
| Payment input | NaN, Infinity, scientific notation, excessive precision and values outside server limits could pass local validation or crash conversion. | Parse decimal rupees to exact integer paise; enforce ₹0.01–₹10,00,000 with at most two decimals. Boundary regression covers invalid and valid amounts. |
| Payment display | Amounts with paise were rounded to whole rupees in cards/tables. | Preserve two decimal places when needed; ₹123.45 screen regression. |
| Payment linkage | Every child remained available for any selected parent, and changing parents retained an incompatible child. | Filter children by selected parent, clear the child on parent changes and validate current list membership before saving. |
| Session child selector | Loading/error states removed its required FormField; removed selections could remain valid or assert. | Keep the required field registered, offer retry and reset unavailable values; loading/error/removed-child regressions. |
| Session notes | Clearing an existing observation or homework omitted the field, leaving old text on the server. | Send the editable text fields even when empty; screen regression captures all cleared values. |
| Hidden plan denial | Active/pending plan repositories converted FORBIDDEN into a null plan. | Only NOT_FOUND means no plan; denied access is surfaced as an error. Repository regression verifies this. |
| Specialist failure states | Lead concern errors were invisible; specialist child errors had no retry; diet request action errors were never displayed. | Show loading/error states and retries, and display mutation errors. Lead retry regression exercises a second request. |
| Lead refresh | Pull-to-refresh reloaded children but kept cached concern lists. | Invalidate concern reads too; keep refresh errors in the visible provider state. |
| Hidden records | Lead concerns stopped at 3, parent reviews at 3, therapist goals at 5, dietician meals at 4, parent videos at 6, without navigation to the remainder. | Remove inaccessible truncation. Fourth-concern regressions at 390/768 pixels and fourth-review regression verify visibility. |
| Review text | Parent review observations ended after two lines with no full-review action. | Display complete published observations. |
| Parent section errors | Goal/review loading failures silently removed the section. | Display loading and failure messages with existing refresh guidance. |
| Account changes | Assessment submission results, enrollment invitation links and attendance mutation state were not reset with the other account-scoped state. | Invalidate these providers on account changes/logout, alongside the existing read-cache reset. |
| Browser concern videos | Psychologist uploads supplied only a native path; browser upload requires bytes. | Read browser bytes and forward the filename; provider attachment regression verifies forwarding and preserves partial-success feedback. |
| Video types/errors | Parent uploads declared WebM/MOV as MP4 and replaced useful errors with “Upload failed”. | Supply the supported MIME type by filename and show the actual validation/network error. |
| Picker lifecycle | Some session/video pickers updated state or read providers after the screen closed. | Check mounted before those updates/reads. |

## Coverage by component group

| Group | Coverage and result | Limits |
| --- | --- | --- |
| Login, registration, invitations, password recovery/change, centre status/profile, platform administration | Existing account-access, invitation, password and registration regressions; source review of redirects, role gates and failure handling. | SMTP/SMS delivery and a real owner approval session are not performed in this pass. |
| Centre-head dashboard, child/parent/staff management, enrollment, payments, notifications, verification, settings and reports | Existing responsive/functional screen tests plus enrollment regressions from the first audit; new money/linkage/retry fixes; registered-route and HTTP permission checks. | No production payment provider transaction; no real records used. |
| Therapist home/profile/child profile, assessments, sessions, notes, plans, goals and reports | Existing screen/assessment/plan lifecycle tests; new child-selector, cleared-note and centre-clock regressions; draft assignment and replay HTTP probes. | Live AI generation and Google Calendar delivery are not configured. |
| Parent home, child detail, Today/Plan/Progress/History, alerts, attendance, videos and chatbot | Existing responsive/task/session/assessment/real-time tests; review visibility, plan-denial, upload feedback and account-reset fixes; parent reads in the valid multi-role HTTP journey. | GPS, Android camera/gallery and native playback still need physical-phone checks; chatbot provider is unconfigured. |
| Lead therapist | Queue loading/error/retry and all concerns reviewed; fourth concern tested at mobile/tablet widths; resolution API exercised in the real role journey. | No load test with thousands of concerns. |
| Dietician | Request ownership/actions, diet creation and active-plan display reviewed; exact screen payload and partial-save regression; real dietician → parent → verification journey. | PostgreSQL contention and large plan volumes remain untested. |
| Clinical psychologist | Child/concern workflow, attachment failures and browser bytes reviewed; concern API exercised and attachment provider regression passes. | Browser/native media decoding still needs representative real clips. |
| Shared forms, models, networking, media and server | Calendar dates, live field errors, selector lifecycle, money, copy/parse contracts, retry/idempotency, pagination, authentication and tenancy reviewed. | Static path checks cannot certify every dynamic payload or every device. |

Inventory: **38 screen files**, **21 repository files**, **411 Dart files** including tests. The static import/package/role-route audit reports **0 problems**. All **158 registered v1 methods** retain the existing authentication/role probes; **122 literal frontend requests and 21 literal query maps** match registered methods and accepted names. Valid synthetic role journeys add data checks beyond those route probes.

## Validation and release

- **741 Flutter tests passed.** This includes meaningful new failures reproduced before repairs, as well as existing component and responsive tests.
- **197 backend tests passed; 10 PostgreSQL/Redis checks skipped.** Tests use disposable synthetic SQLite data. No production database or migration was changed.
- Flutter analyzer: **0 errors, 0 warnings**; 85 informational style/deprecation notices remain.
- Fresh web build and testing APK are rebuilt from this source. APK CRC, signing identity, ARM32/ARM64 contents, app label, compiled test host and public-download SHA256 are verified in `MVP_APK_VERIFICATION_2026-10-06.json`.
- The source ZIP excludes credentials, databases, uploads, APKs, signing keys, SDKs, caches and private logs. The included web build must match its source fingerprint.
- Final public HTTPS verification results are recorded in `MVP_LIVE_VERIFICATION_2026-10-06.json`; these checks are synthetic and do not certify physical Android behavior.

## Remaining work before a production release

1. Run the skipped checks against disposable PostgreSQL/Redis, including the data-changing migration and concurrent request claims. Never substitute SQLite results for PostgreSQL migration evidence.
2. Exercise every role on actual team phones: small screens, keyboards, reconnects, GPS denial, slow uploads, camera/gallery formats, playback and app resume.
3. Configure and test SMTP/recovery, Google Calendar and AI providers. Phone OTP waits for the chosen SMS provider.
4. Load-test realistic centre volumes, concurrent enrollment/session/logging and large histories. The automatic list aggregation limit remains 10,000; very large histories need paged UI work.
5. Replace the temporary PC tunnel with stable hosting before expecting reliable remote access. The old household-order URL expired; the refreshed APK uses the current fibre-basement URL.
6. Review historical birthdays entered with older builds; an incorrect stored date cannot safely be auto-corrected without the true chosen date.

Current test app: https://fibre-basement-antibodies-pounds.trycloudflare.com/#/login

Current APK: https://fibre-basement-antibodies-pounds.trycloudflare.com/downloads/MVP-testing.apk

The PC must stay awake and online. Another tunnel restart requires another URL/APK update. Use synthetic data for team testing. This is an explicit list of verified repairs and remaining verification, not a claim of zero possible bugs.
