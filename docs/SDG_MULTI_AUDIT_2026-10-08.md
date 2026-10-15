# Branding, SDG, AI and Calendar audit

## Fixed findings

1. **Placeholder branding:** login and four role-navigation marks displayed an N while the intro already used the supplied artwork. A shared BrandLogo now renders that same asset. Existing login layout, colours and intro animation remain in place.
2. **Booking weekday mismatch:** imported availability and the app use Sunday=0; booking compared those values directly with Python's Monday=0. The booking check now converts the centre-local weekday correctly. Seven regressions verify every weekday and reject a neighbouring unavailable day.
3. **SDG approval counts:** imported logs retain completion status while canonical approvals are stored in Verification. Progress reports ignored those approvals and could show zero. Reports now count the matching review decision, including overrides of stale raw statuses, and support legacy log-only approvals. Report date filtering is retained.

## Runtime evidence

The active database's seed fingerprint matches the supplied SDG JSON. All 301 imported appointments match staff availability by centre-local day, time and mode. No imported clinical records were rewritten during this audit.

192 live API requests checked all 17 logins and all ten child profiles. Each child returned three original assessments, published home plans, supplied diet plans where present, completed synthetic graph points and correct approved-log counts. Children without a supplied diet plan return no active diet plan. For example, Aarav's report counts 321 approved logs out of 365, instead of ignoring the imported review rows.

All nine family accounts returned exactly their own children. Cross-family profile, report and plan access was denied; parent Calendar administration was denied. All seven centre/clinical accounts resolved only their permitted child names, and unassigned therapist name requests were denied.

Actual Gemini responses switched clinician context from Aarav to Mira Dev and answered Aarav's parent using published plans. The current parent context builder was checked for all ten children: no private session/assessment records, clinician intake context or private plan notes were included. Child records are retrieved freshly from the structured database; the entire SDG file is not blindly sent to the model. TTS remains disabled.

See [machine-readable audit](SDG_MULTI_AUDIT_2026-10-08.json) for per-child counts and role access results. It contains synthetic names and aggregate evidence, not credentials or model replies.

## Calendar and SDG

The Calendar integration reads the same Session rows used by SDG and the app. There are eight upcoming online sessions eligible for explicit Google sync and 53 upcoming offline sessions shown inside NaiviSense. The existing MVP Google sync covers online sessions and creates Meet links; it does not sync offline sessions.

The Web OAuth client and Calendar API are configured. The allowed Google tester account is saved. Live status still reports **connected=false** because Google authorization is pending. No real Google event was created by this audit; provider mocks and a configured status do not establish live Calendar success. A centre head must authorize and then explicitly select Sync upcoming online sessions. Parent and therapist Calendar connection/sync requests remain forbidden.

## Regression and contract checks

- Backend: **222 passed**, ten PostgreSQL/Redis integration checks skipped.
- Flutter: **758 passed**. The existing desktop sidebar test now checks the actual BrandLogo rather than the removed N placeholder.
- Analyzer: zero errors/warnings, 85 informational notices.
- API contract audit: 120 frontend calls, 108 distinct method/path combinations, 162 backend routes; zero unmatched calls.
- Schema audit: 40 ORM tables match the 40 migration tables; vector dimension contract remains 768. This is a static check, not PostgreSQL execution.
- Frontend import/role audit: 417 Dart files, 24 declared packages; zero problems.

Remaining acceptance: Google consent and real event create/update/delete, physical phone testing, and disposable PostgreSQL/Redis integration checks. These limits must remain distinct from the successful live SDG and automated checks.

## Published build

The matching web build and signed APK version 6 are published. APK signature and CRC passed; both Android architectures contain the correct backend address, and the public download SHA-256 matches the local build. APK size is 47,982,544 bytes (45.8 MiB); physical phone acceptance remains pending.
