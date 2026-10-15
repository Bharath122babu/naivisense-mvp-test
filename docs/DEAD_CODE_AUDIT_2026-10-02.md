# Dead code and unwanted file audit

Date: 2026-10-02

Cleanup status: the user authorized removal after this audit. The findings below describe the pre-cleanup snapshot; removed file links are historical locations. See `DEAD_CODE_CLEANUP_2026-10-02.md` for changes and verification.

## Result

Yes: the project contains unused frontend source, redundant imports and local variables, empty placeholders, unused dependency declarations, and generated files in the source release. No source files were changed or deleted; the existing ZIP was not rebuilt.

| Finding | Count | Confidence |
| --- | ---: | --- |
| Dart files unreachable from the current app and tests | 18 | High for the current entrypoint; includes one empty placeholder |
| Compiler-confirmed unused Dart imports | 6 | Confirmed |
| Compiler-confirmed unnecessary Dart imports | 2 | Confirmed |
| Compiler-confirmed unused local variables | 17 | Confirmed |
| Python import names unused within their modules | 20 | Static cleanup candidates; check import side effects before removal |
| Declared Flutter packages with no app/test imports | 4 | Strong removal candidates; regenerate dependency/plugin files afterward |
| Empty unused placeholders | 2 | Confirmed; one overlaps the 18 Dart files |
| Generated Apple platform files in the release ZIP | 11 | Confirmed generated files; regenerate for native builds |

## 1. Unreachable Flutter source

An import/export/part graph of all 344 files under `naivisense/lib` reaches 326 files from `lib/main.dart`. The following 18 files have no incoming source imports and are also unreachable from test imports. They total 43,680 bytes before compression. This establishes that the current app does not compile these files into its entrypoint; it does not determine whether a future feature should reuse them.

| File | Assessment |
| --- | --- |
| [naivisense/lib/data/models/google_calendar_status.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/models/google_calendar_status.dart) | Unused model; its public class has no external use. |
| [naivisense/lib/data/models/settings_entry.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/models/settings_entry.dart) | Unused model; its public class has no external use. |
| [naivisense/lib/features/center_head/widgets/admin_assessment_button.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/center_head/widgets/admin_assessment_button.dart) | Obsolete assessment launch button; only mentioned in a comment explaining its removal. |
| [naivisense/lib/features/center_head/widgets/assigned_child_row.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/center_head/widgets/assigned_child_row.dart) | No incoming imports or external uses of its public class found. |
| [naivisense/lib/features/center_head/widgets/child_step6.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/center_head/widgets/child_step6.dart) | Empty, zero-byte placeholder. |
| [naivisense/lib/features/center_head/widgets/chip_group2.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/center_head/widgets/chip_group2.dart) | Alternate implementation of ChipGroup. Active enrollment widgets import chip_group.dart. |
| [naivisense/lib/features/center_head/widgets/custom_switch_tile.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/center_head/widgets/custom_switch_tile.dart) | No incoming imports or external uses of its public class found. |
| [naivisense/lib/features/center_head/widgets/inline_staff_card.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/center_head/widgets/inline_staff_card.dart) | No incoming imports or external uses of its public class found. |
| [naivisense/lib/features/center_head/widgets/specialty_chip.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/center_head/widgets/specialty_chip.dart) | No incoming imports or external uses of its public class found. |
| [naivisense/lib/features/center_head/widgets/task_group.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/center_head/widgets/task_group.dart) | No incoming imports or external uses of its public class found. |
| [naivisense/lib/features/parent/widget/diagnosis_chips.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/parent/widget/diagnosis_chips.dart) | Unused diagnosis widget; similar class exists in another unreachable file. |
| [naivisense/lib/features/parent/widget/last_session_notes_section.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/parent/widget/last_session_notes_section.dart) | No incoming imports or external uses of its public class found. |
| [naivisense/lib/features/parent/widget/raise_alert_card.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/parent/widget/raise_alert_card.dart) | No incoming imports or external uses of its public class found. |
| [naivisense/lib/features/therapist/screens/session_notes_sheet.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/therapist/screens/session_notes_sheet.dart) | Unused alternate session-notes UI. Active callers use session_notes_screen.dart. |
| [naivisense/lib/features/therapist/widgets/child/diagnosis_section.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/therapist/widgets/child/diagnosis_section.dart) | Unused diagnosis widget; similar class exists in another unreachable file. |
| [naivisense/lib/features/therapist/widgets/home/info_chip.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/therapist/widgets/home/info_chip.dart) | No incoming imports or external uses of its public class found. |
| [naivisense/lib/features/therapist/widgets/home/task_section.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/therapist/widgets/home/task_section.dart) | No incoming imports or external uses of its public class found. |
| [naivisense/lib/shared/widgets/emoji_rating.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/shared/widgets/emoji_rating.dart) | No incoming imports or external uses of its public class found. |

The similarly named active widgets and the active `session_notes_screen.dart` must remain. The byte-identical duplicate scan found no nonempty duplicate `.dart`, `.py`, `.json`, or `.md` source files within the scanned source tree.

## 2. Compiler-confirmed Dart cleanup

A fresh `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` completed today with 55 warnings/info and no errors. Only 25 diagnostics concern unused or unnecessary code. The other 30 are style/deprecation diagnostics and are not counted as dead code.

| Diagnostic | Location |
| --- | --- |
| Unused import: 'package:flutter/material.dart' | [naivisense/lib/data/repositories/diet_plans_repository.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/repositories/diet_plans_repository.dart:1) |
| The import of 'dart:typed_data' is unnecessary because all of the used elements are also provided by the import of 'package:flutter/foundation.dart' | [naivisense/lib/data/repositories/videos_repository.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/repositories/videos_repository.dart:1) |
| Unused import: 'package:naivisense/features/assessments/providers/assessment_provider.dart' | [naivisense/lib/data/services/socket_event_handler.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/services/socket_event_handler.dart:2) |
| Unused import: 'package:naivisense/features/center_head/providers/enrollment_provider.dart' | [naivisense/lib/data/services/socket_event_handler.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/services/socket_event_handler.dart:4) |
| Unused import: 'package:naivisense/features/clinical_psychologist/providers/clinical_psychologist_provider.dart' | [naivisense/lib/data/services/socket_event_handler.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/services/socket_event_handler.dart:5) |
| Unused import: 'package:naivisense/features/dietician/providers/dietician_provider.dart' | [naivisense/lib/data/services/socket_event_handler.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/services/socket_event_handler.dart:6) |
| Unused import: 'package:naivisense/features/lead_therapist/providers/lead_therapist_provider.dart' | [naivisense/lib/data/services/socket_event_handler.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/services/socket_event_handler.dart:7) |
| The value of the local variable 'isTablet' isn't used | [naivisense/lib/features/clinical_psychologist/screens/clinical_psychologist_home_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/clinical_psychologist/screens/clinical_psychologist_home_screen.dart:21) |
| The value of the local variable 'isDesktop' isn't used | [naivisense/lib/features/clinical_psychologist/screens/clinical_psychologist_home_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/clinical_psychologist/screens/clinical_psychologist_home_screen.dart:23) |
| The value of the local variable 'isTablet' isn't used | [naivisense/lib/features/clinical_psychologist/screens/clinical_psychologist_home_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/clinical_psychologist/screens/clinical_psychologist_home_screen.dart:304) |
| The value of the local variable 'isTablet' isn't used | [naivisense/lib/features/dietician/screens/dietician_child_profile_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/dietician/screens/dietician_child_profile_screen.dart:32) |
| The value of the local variable 'isDesktop' isn't used | [naivisense/lib/features/dietician/screens/dietician_child_profile_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/dietician/screens/dietician_child_profile_screen.dart:33) |
| The value of the local variable 'isTablet' isn't used | [naivisense/lib/features/dietician/screens/dietician_child_profile_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/dietician/screens/dietician_child_profile_screen.dart:132) |
| The value of the local variable 'isTablet' isn't used | [naivisense/lib/features/dietician/screens/dietician_home_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/dietician/screens/dietician_home_screen.dart:25) |
| The value of the local variable 'isDesktop' isn't used | [naivisense/lib/features/dietician/screens/dietician_home_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/dietician/screens/dietician_home_screen.dart:26) |
| The value of the local variable 'isTablet' isn't used | [naivisense/lib/features/lead_therapist/screens/lead_therapist_home_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/lead_therapist/screens/lead_therapist_home_screen.dart:21) |
| The value of the local variable 'isDesktop' isn't used | [naivisense/lib/features/lead_therapist/screens/lead_therapist_home_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/lead_therapist/screens/lead_therapist_home_screen.dart:23) |
| The value of the local variable 'isTablet' isn't used | [naivisense/lib/features/lead_therapist/screens/lead_therapist_home_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/lead_therapist/screens/lead_therapist_home_screen.dart:285) |
| The value of the local variable 'isTablet' isn't used | [naivisense/lib/features/parent/screens/chatbot_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/parent/screens/chatbot_screen.dart:125) |
| The value of the local variable 'isDesktop' isn't used | [naivisense/lib/features/parent/screens/chatbot_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/parent/screens/chatbot_screen.dart:127) |
| The value of the local variable 'isDesktop' isn't used | [naivisense/lib/features/parent/screens/chatbot_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/parent/screens/chatbot_screen.dart:364) |
| The value of the local variable 'isDesktop' isn't used | [naivisense/lib/features/parent/screens/chatbot_screen.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/parent/screens/chatbot_screen.dart:434) |
| The import of 'dart:typed_data' is unnecessary because all of the used elements are also provided by the import of 'package:flutter/foundation.dart' | [naivisense/lib/features/parent/widget/video_upload_button.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/parent/widget/video_upload_button.dart:2) |
| The value of the local variable 'isTablet' isn't used | [naivisense/lib/features/therapist/screens/session_notes_sheet.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/therapist/screens/session_notes_sheet.dart:80) |
| The value of the local variable 'isDesktop' isn't used | [naivisense/lib/features/therapist/screens/session_notes_sheet.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/therapist/screens/session_notes_sheet.dart:81) |

Two unused variables are inside the unreachable session-notes sheet, so those counts overlap. Removing the whole sheet would also remove those two diagnostics.

## 3. Backend cleanup candidates

A Python AST scan found these imported names absent from their module's expressions and annotations. These are redundant imports, not unused endpoints. Imported modules can have initialization side effects, so cleanup should be followed by backend startup and regression tests.

| Module | Unused imported names and lines |
| --- | --- |
| [backend/app/models.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/models.py) | `relationship` (line 5) |
| [backend/app/realtime.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/realtime.py) | `models` (line 5) |
| [backend/app/security.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/security.py) | `json` (line 2) |
| [backend/app/routers/ai_rag.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/ai_rag.py) | `Query` (line 4) |
| [backend/app/routers/children.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/children.py) | `model_dict` (line 10) |
| [backend/app/routers/clinical.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/clinical.py) | `os` (line 2), `visible_children` (line 12) |
| [backend/app/routers/google.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/google.py) | `RedirectResponse` (line 3), `get_current_user` (line 7) |
| [backend/app/routers/plans.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/plans.py) | `timedelta` (line 2) |
| [backend/app/routers/sessions.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/sessions.py) | `SessionLocal` (line 7), `create_event` (line 17), `update_event` (line 17), `delete_event` (line 17), `send_center_email` (line 18), `emit_user` (line 19) |
| [backend/app/routers/users.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/users.py) | `Query` (line 3), `child_dict` (line 9), `center_id_for` (line 14) |
| [backend/app/services/gemini.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/services/gemini.py) | `time` (line 2) |

There is also an obsolete `BackgroundTasks` parameter on [backend/app/routers/sessions.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/backend/app/routers/sessions.py:47). Session events now enqueue durable jobs; the helper does not use that parameter. Its callers still pass it, so remove the helper parameter and the corresponding route parameters/call arguments together if cleaning this up. Keep the event and calendar job functionality.

No undecorated top-level backend function/class with only one occurrence was found by the simple name scan across app, tests, scripts, and tools. This is not proof that every backend branch is exercised. FastAPI routes, socket handlers, migrations, ORM classes, and test fixtures must not be classified as dead merely because they lack a direct caller.

## 4. Unused dependency declarations

The following packages are declared in [naivisense/pubspec.yaml](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/pubspec.yaml) but have no package imports in `lib` or `test`:

- `cupertino_icons`
- `cached_network_image`
- `lottie`
- `connectivity_plus`

Cleanup validation corrected the `cupertino_icons` candidate: Flutter Material adaptive widgets internally reference its font, so the dependency was retained. The other three packages and their 15 exclusive transitive dependencies were removed.

They are removal candidates. `connectivity_plus` still appears in generated native registration/lock files because it is declared. Remove declarations through the normal dependency workflow, regenerate native plugin files, and rebuild supported platforms. Do not hand-delete shared transitive dependencies from lockfiles.

## 5. Unwanted placeholders and release clutter

| Item | Evidence and action |
| --- | --- |
| [naivisense/lib/data/repositories/new.json](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/data/repositories/new.json) | Zero bytes, not referenced, not declared as a Flutter asset; included in the release ZIP. Safe removal candidate. |
| [naivisense/lib/features/center_head/widgets/child_step6.dart](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/lib/features/center_head/widgets/child_step6.dart) | Zero bytes and no imports; included in the ZIP. Safe removal candidate. |

The existing 955-entry ZIP includes 11 generated Apple platform files totaling 6,322 bytes. Some generated environment files contain absolute paths from the local machine. These are unnecessary in a portable source release; exclude them during packaging and regenerate them on the machine performing the native build.

| Generated release file |
| --- |
| [naivisense/ios/Flutter/ephemeral/flutter_lldb_helper.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/ios/Flutter/ephemeral/flutter_lldb_helper.py) |
| [naivisense/ios/Flutter/ephemeral/flutter_lldbinit](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/ios/Flutter/ephemeral/flutter_lldbinit) |
| [naivisense/ios/Flutter/ephemeral/flutter_native_integration.env](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/ios/Flutter/ephemeral/flutter_native_integration.env) |
| [naivisense/ios/Flutter/flutter_export_environment.sh](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/ios/Flutter/flutter_export_environment.sh) |
| [naivisense/ios/Flutter/Generated.xcconfig](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/ios/Flutter/Generated.xcconfig) |
| [naivisense/macos/Flutter/ephemeral/.swift_pm.lock](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/macos/Flutter/ephemeral/.swift_pm.lock) |
| [naivisense/macos/Flutter/ephemeral/Flutter-Generated.xcconfig](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/macos/Flutter/ephemeral/Flutter-Generated.xcconfig) |
| [naivisense/macos/Flutter/ephemeral/flutter_export_environment.sh](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/macos/Flutter/ephemeral/flutter_export_environment.sh) |
| [naivisense/macos/Flutter/ephemeral/flutter_native_integration.env](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/macos/Flutter/ephemeral/flutter_native_integration.env) |
| [naivisense/macos/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/macos/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift) |
| [naivisense/macos/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Sources/FlutterGeneratedPluginSwiftPackage/FlutterGeneratedPluginSwiftPackage.swift](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/naivisense/macos/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Sources/FlutterGeneratedPluginSwiftPackage/FlutterGeneratedPluginSwiftPackage.swift) |

The packaging policy in [tools/package_release.py](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/tools/package_release.py) excludes major caches but does not exclude these Apple-generated files. Native project references to generated files are expected: keep the project configuration and let Flutter regenerate the files before compiling iOS/macOS.

## 6. Local clutter versus active state

| Item | Audit result | Cleanup guidance |
| --- | --- |
| Python `__pycache__` / `.pytest_cache` | 62 files, 911,871 bytes in the scanned project, excluding SDK/virtualenv internals | Rebuildable caches; keep excluded from the release. |
| `.local/*.log` | About 2.4 MB across accumulated verification and server logs at initial scan | Archive/delete old completed-run logs if desired; retain active server logs and useful verification evidence. |
| `.local/flutter-sdk`, `.venv-local`, `.local/tool-home` | Local tooling/runtime | Rebuildable, but deleting them can break the current launcher or running environment. |
| `.local/naivisense.db`, `.local/uploads` | Application data | Keep. These are not disposable cache files. |
| `.local` credential/config JSON files | Private development state | Keep private and excluded from the release; do not delete active configuration as clutter. |
| `naivisense/build/web` | Currently served compiled application | Keep while the local server uses it. |
| Other Flutter build caches | Generated state | Remove only when a rebuild is intended. |

The ZIP contains no `.local`, `.venv-local`, `uploads`, `__pycache__`, or actual `.env` entries. Only environment templates are included. This checks those categories; it is not an exhaustive secret-content audit.

## 7. Files to retain

- Python package `__init__.py` files, including the two empty ones: package markers are intentional.
- Alembic migrations: previous migrations remain necessary for new installations and upgrades.
- Tests, deployment configuration, lockfiles, and launch/verification scripts.
- Role-specific widgets still connected to the app, even when filenames look similar.
- Platform source scaffolding for supported targets. Decide supported platforms before dropping entire directories.
- Documentation and historical audit reports unless deliberately archiving them. Age alone does not make them dead code.

## Recommended cleanup order

1. Remove the two empty placeholders and the 17 nonempty unreachable Dart files after deciding whether any should be retained for future use.
2. Remove compiler-confirmed imports/locals and reviewed Python imports; simplify the obsolete BackgroundTasks plumbing.
3. Remove the four unused package declarations and regenerate dependency/plugin files.
4. Exclude generated Apple environment/ephemeral files from source packaging; archive old local logs separately.
5. Run Flutter analysis/tests, backend regression/startup checks, rebuild the web client, and regenerate the release ZIP/checksum.

## Verification limits

This was a static audit plus a fresh Flutter analyzer run and ZIP inventory. No application code was modified, no user data was deleted, and no runtime tests were needed for the report itself. File reachability was checked from the existing `lib/main.dart` and current tests; a future alternate entrypoint could change the classification. Python unused-import findings require the usual side-effect and regression checks before editing.

Machine-readable findings: [.local/dead-code-audit.json](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/.local/dead-code-audit.json). Fresh analyzer evidence: [.local/dead-code-analyzer.log](C:/Users/ASUS/Downloads/NaiviSense-final-connected/NaiviSense-final/.local/dead-code-analyzer.log). These are local audit evidence, not release artifacts.
