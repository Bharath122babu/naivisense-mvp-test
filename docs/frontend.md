# Flutter frontend integration

The existing Flutter application is retained. The backend rebuild deliberately preserves its `/api/v1` route and JSON contracts instead of forcing a simultaneous UI rewrite.

## Runtime endpoints

`lib/core/constants/app_constants.dart` reads:

- `NAIVISENSE_API_BASE_URL`
- `NAIVISENSE_SOCKET_URL`

through `String.fromEnvironment`. Localhost remains a development default only. Production builds should inject HTTPS/WSS endpoints with `--dart-define` or the CI build system.

## Authentication

The sign-in screen links to public center-head registration. Parents and staff
are enrolled by the center head, not through public signup. The form validates
center name, administrator name, phone, password and confirmation before
calling `POST /api/v1/auth/register`.

The server preserves `accessToken`, `refreshToken`, user objects and the nested
error envelope expected by the client. Refresh tokens rotate server-side and
reuse is rejected. Mobile uses secure storage; the web build still stores
tokens with `SharedPreferences`, which is a production security issue tracked
in `PRODUCTION_READINESS_AUDIT_2026-09-30.md`.

## Contract audit

`backend/scripts/audit_routes.py` statically scans direct Dio repository calls and compares HTTP method/path pairs with registered FastAPI routes. It is a regression guard for removed/renamed endpoints, not a substitute for Flutter compilation or end-to-end UI tests.

## Privacy logging

Release code has been cleaned of `print`, `debugPrint` and `debugPrintStack` diagnostics in `naivisense/lib`, including diagnostics that previously exposed exact GPS coordinates, identifiers, tokens or response bodies.

## Build validation

The bundled Flutter SDK was used for a release web build, static analysis and
the full widget/unit test suite. The most recent run passed 644 tests. The
analyzer had no errors but still reports non-fatal warnings and lints. Rerun
these checks in CI before each release:

```bash
cd naivisense
flutter pub get
flutter analyze
flutter test
```
