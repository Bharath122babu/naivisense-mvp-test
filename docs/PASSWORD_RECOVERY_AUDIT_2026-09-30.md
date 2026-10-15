# Password recovery and frontend audit follow-up

30 September 2026. This is a source and local test review, not proof that every screen or external integration works in production.

## Findings and changes

| Area | Finding | Result |
|---|---|---|
| Sign in | “Forgot password?” was absent after a prior pass removed an empty handler. | Restored a link to a dedicated request screen and a token-based new-password screen. |
| Account data | Public center-head registration did not save email. | New signup requires a recovery email in the UI and stores it in the API. Existing users without email are unchanged. |
| API | No reset endpoints or persisted reset tokens existed. | Added `POST /api/v1/auth/forgot-password` and `POST /api/v1/auth/reset-password`, a database migration, a 30-minute single-use token, generic request response, one-minute per-account issuance throttle, and revocation of old access and refresh sessions after reset. |
| Password input | Registration stripped leading/trailing spaces from passwords while login did not. | Registration and reset now hash the exact password entered. |
| Tap targets | The selected Home sidebar icons and notification preview accepted taps with empty handlers. | Selected Home items and the preview are now noninteractive. |
| Connections | Route contract audit after changes: 99 unique frontend API contracts matched 141 registered API operations; zero unmatched. | Full backend and Flutter suites were rerun. |

## Recovery setup and limits

Set `PUBLIC_APP_URL`, `RECOVERY_SMTP_HOST`, `RECOVERY_SMTP_PORT`, `RECOVERY_SMTP_USER`, `RECOVERY_SMTP_PASSWORD`, and `RECOVERY_SMTP_FROM` in the server environment. Set `RECOVERY_SMTP_SSL=true` only when the SMTP server uses implicit TLS; the default uses STARTTLS. `PUBLIC_APP_URL` must be the trusted HTTPS browser origin in production. Apply Alembic revision `0002_password_resets`. Do not place SMTP credentials in the release ZIP or frontend build.

When delivery is not configured, the request endpoint returns `503 RECOVERY_UNAVAILABLE` with an actionable message. It does not claim an email was sent. With delivery configured, the response is generic for registered and unknown email addresses. If delivery fails at runtime, the server logs a warning without logging the token; the generic response remains to avoid account enumeration. Email delivery against a real provider has not been verified here.

Legacy users without an email cannot self-reset. Parents and staff need center or service-operator assistance until verified contact details and an authorized assisted reset flow are implemented. A center head without an email needs service-operator assistance. No phone OTP provider exists, so the app must not claim phone-based recovery.

## Remaining release risks

The production-readiness verdict remains **NO-GO**. The prior audit reproduced therapist same-center alert/payment disclosure and parent payment-status tampering. Web token storage, unverified account ownership, external-provider behavior, PostgreSQL migration deployment, and valid-data acceptance across all six roles remain launch work. The route sweep checks boundary behavior for most paths; it does not prove all business operations with valid data.
