# MVP component and API audit — 2026-10-06

- [x] Reproduce enrollment dropdown, validation, missing-parent and calendar-date failures; repair shared causes.
- [x] Audit every frontend request against backend paths, methods, roles and important payload/response contracts; fix confirmed mismatches.
- [x] Review all role screens and shared components for the same failure patterns; run full frontend/backend checks and targeted regressions.
- [x] Build updated web/APK, verify the live test download and refresh the source ZIP and detailed findings report.

Preserve existing functions and private local data. Use synthetic records for testing. Record untested external integrations and physical-device limits rather than claiming there are no remaining bugs.

## Expanded workflow audit

- [x] Review every role, shared forms, model parsing, permissions and mutation feedback beyond route existence.
- [x] Reproduce and repair diet creation, payment transitions/input, plan draft access, session-note clearing, stale child selectors and hidden failures.
- [x] Add valid role journeys and negative permission/failure regressions; run full checks.
- [x] Refresh web, testing APK, private ZIP and component coverage report with explicit limitations.
