# Flutter frontend repair pass

**Date:** 30 September 2026. **Scope:** the existing Flutter web/mobile frontend and its connection to the already implemented `/api/v1` backend. This is not a claim that every possible frontend defect has been found, and it does not clear the backend launch blockers in `PRODUCTION_READINESS_AUDIT_2026-09-30.md`.

## Fixed

- Added a responsive **Create your center account** form and sign-in link. It sends `name`, `center_name`, phone, password, and the only publicly allowed role, `center_head`, to `/auth/register`. The UI explains that center heads enroll parents and staff. It validates required fields and password confirmation.
- A live browser check caught the phone field's missing empty-state message; sign-in and signup now show an inline mobile-number error on empty submission.
- The first pass removed a nonfunctional “Forgot password?” control. The subsequent recovery pass restored it with email request and single-use reset screens; see `PASSWORD_RECOVERY_AUDIT_2026-09-30.md` for delivery setup and limits.
- Stopped trimming login passwords; leading/trailing spaces are valid password characters and must match what the server hashes. Both auth forms now validate against the server's 8–128 character limit and read the fully qualified phone from validation, including browser autofill.
- Prevented a failed login/register request from using a stale stored refresh token in the Dio 401 interceptor.
- Replaced unsafe `state.extra as ChildModel` casts on parent child, parent alert, and center-head child routes. Browser refresh and direct links now load the child by URL ID, with loading/error/retry states, rather than crashing when route extras are absent. Child access remains enforced by the API.
- Made the therapist stats test clock deterministic, closing the failure observed just after midnight.
- Awaited location and assessment futures inside their `try` blocks so asynchronous errors reach the intended error handlers. Guarded meeting-link and session navigation callbacks after widget disposal; refreshed session providers without awaiting work after navigation.

## Verification

| Check | Result |
|---|---|
| Flutter widget/unit suite | 644 passed, 0 failed |
| Flutter release web build | Passed; rebuilt `naivisense/build/web` |
| Frontend import/package audit | 394 Dart files, 0 problems |
| API route contract audit | 97 unique frontend contracts matched 139 backend operations; 0 unmatched |
| Live local browser | Signup rendered at desktop and 390 px mobile widths; empty submission showed validation; back-to-login worked; a child deep link without route extras showed a retry state instead of crashing |
| Local API health | `200` |

The analyzer reports no compile errors, but still has 49 nonfatal warnings and style/deprecation notices. Android compilation was not run because this environment has no Android SDK configured. Production backend security and operations remain a separate **no-go** as documented in the production readiness audit.
