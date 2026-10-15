# Frontend inspection and dead-code cleanup — 16 October 2026

The frontend was inspected and tested before removing code. The original source remains in the private GitHub branch `backup/pre-cleanup-2026-10-16` (commit `d9ee60e2a69597abde792e41bce01389a7e7b342`). The subsequent backend import cleanup remains separate on `cleanup/unused-imports-2026-10-16`.

## Inspection before edits

- All 769 Flutter tests passed before cleanup.
- Dart analysis reported zero errors, zero warnings and 132 informational style/deprecation findings.
- The import/export graph, including conditional platform imports, reached all 354 Dart libraries from `lib/main.dart`. No whole library was classified as an orphan. This graph does not prove every public member is used, so individual members were reviewed separately.
- Runtime package imports were compared with `pubspec.yaml`. The Cupertino icon dependency also supplies an implicit platform font and was retained. No platform adapter, asset, screen or generated platform registration file was deleted.
- Each removed member was checked for callers in application and test source. Constructors, Flutter/Riverpod lifecycle methods, extensions and the device speech adapter were preserved when they appeared to have no external type-name references but were used through framework dispatch, provider factories or inferred types.

## Removed code

23 unused methods/getters were removed:

| Area | Removed members |
| --- | --- |
| Date helpers | `formatMonthYear`, `toIso`, and the two private formatters used only by them |
| Display-only model getters | `isHighPriority`, `hasInitial`, `displayGeneralNotes`, `isAssistant`, `isOpen`, `isInProgress`, `hasMeetingLink` |
| Unused API wrappers | `generateDietSummary`, `listThreads`, `closeThread`, `createGoal`, `updateGoal`, `createReview`, `updateReview`, `updateVideo` |
| Unused role preference | `getRole`, `saveRole`, and four obsolete writes during session setup; the current role continues to come from the backend user. Logout still clears the legacy preference for older installations. |
| Attendance convenience method | `markAttendanceForChild`; the active ID-based attendance method remains in use |
| Task-state leftovers | `isLogged`, unused `hydrate`, and its private hydration set. The active Today checklist still reads persisted backend logs; successful plan-overview task toggles keep their existing in-memory feedback. Stale hydration comments were corrected. |
| Unused score text helper | `scoreBandLabel`; active score colors and progress displays remain intact |

The app also opened a Hive `pending_proofs` box during startup, but no application or test code read or wrote it. That initialization, its unused box-name constant and the `hive_flutter` dependency were removed. Offline dependency resolution removed only `hive_flutter` and its now-unused transitive `hive` package; it added no packages and changed no other locked package versions. Existing on-device files are not deleted. Secure token storage, preferences used for account/session identity, backend-saved drafts and task logs are retained.

Dependency resolution also refreshed existing speech-plugin registrations for macOS and Windows. These generated changes were inspected and retained to match the already-installed speech dependencies; desktop execution was not tested in this cleanup.

One redundant `dart:typed_data` import was removed from the clinical psychologist screen; Flutter foundation already exports the used type.

No backend route or serialized data field was removed. Parent session feedback and written reviews are separate active workflows and were preserved. The two similarly named enrollment indicators/navigation widgets have different active layouts and APIs; they were retained.

## Validation after edits

- All 769 Flutter tests passed again; no tests were deleted or weakened.
- The final analysis has zero errors, zero warnings and 131 informational findings, down from 132. Only the redundant-import finding was removed; the remaining finding types and counts match the baseline.
- Static import/package/role-route audit: 427 Dart application/test files and 24 declared SDK/package dependencies checked, zero problems.
- The backend test comparing literal frontend API calls and query parameters with registered routes passed.
- The final release web build passed and has a fresh receipt matching frontend source, assets and dependency lockfile.
- The final Android release build passed for ARM32 and ARM64. APK signature verification passed with the existing testing certificate and unchanged application ID. Version remains 1.0.3-test/build 10 because this is a local cleanup validation build, not a new published release. The existing Android toolchain still prints AGP/Kotlin compatibility warnings; toolchain upgrades were outside this cleanup.
- The running public app and previously shared APK were not replaced. No physical-phone walkthrough or desktop runtime check is claimed by these automated tests and build checks.

Evidence is saved locally under `.local/frontend-cleanup-*-2026-10-16.*`. Those audit logs contain no distribution credentials and are excluded from source uploads. Existing runtime credentials, databases, uploaded media, signing keys and user account data were not cleaned or reset.
