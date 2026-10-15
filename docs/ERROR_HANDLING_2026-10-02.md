# Error handling update — 2 October 2026

## Changes

- All repositories use a hardened central Dart error handler. Malformed envelopes, wrong field types, HTML responses and duplicate diagnostic headers cannot crash error parsing. Arbitrary exception text is hidden.
- Useful domain messages remain visible. HTTP 400/401/402/403/404/405/409/413/422/429 and 500/502/503/504 have safe fallback messages. Connection, send/receive timeouts, certificate failures and cancellation have distinct codes.
- `AppException` retains HTTP status, request ID, Retry-After seconds, validation details and cancellation state for callers. Retry eligibility is information, not an instruction to automatically resubmit a write.
- Session refresh shares one immutable result across concurrent failures. Storage, malformed refresh and replay failures finish the original request with an error. Login failures are never refreshed; refresh 403/offline/server failures preserve credentials. Only refresh 401 clears the matching session.
- Requests are tied to their starting account. One explicit 401 permits one replay after renewal; a second 401 cannot loop. Multipart requests retain a fresh clone; raw streams require resubmission. Timeouts and general server errors never automatically replay writes.
- API framework errors use the existing `{error: {code, message, details, retryable}}` contract. HTTP method errors preserve Allow headers. Database outages/pool timeouts return 503, integration outages/timeouts return 502/504; detected SQL/schema faults and unexpected exceptions return safe 500.
- Error responses include request IDs, no-store and security headers. 429/503 include Retry-After; logs omit exception messages, SQL parameters, credentials and clinical payloads. Validation errors omit input and context.
- Screens that displayed raw exception text now use the central handler. Notifications, payments, verification, today's sessions and home/diet plans have explicit read retries. Notification mark-read failures are caught, shown and leave the item unread.
- Clinical concerns keep the submit action busy until video upload finishes, prevent duplicate creates and report partial success when the concern was saved without its video.
- Password recovery handles errors consistently and exits its busy state so the same form can be retried. Session restoration catches storage access failures.

## Verification

- Backend: **66 tests passed** against isolated SQLite databases. Includes 10 new framework, validation, database, upstream and unexpected-error boundary cases. One pre-existing Starlette/httpx deprecation warning remains.
- Flutter: **692 tests passed**. Includes malformed errors, statuses, network failures, concurrency, refresh revocation/403/outages, multipart replay, failed writes, storage failures, partial uploads and widget retries.
- API contracts: **101 unique frontend contracts / 143 backend operations, 0 unmatched**.
- Analyzer: **0 errors, 54 warnings/info** (unused declarations/imports and style notices remain).
- Release: JavaScript web build succeeded in 119.6 seconds. Existing dependency compatibility warnings affect the WASM dry run; the JavaScript release succeeds.
- Live local server: `/health` and `/ready` returned 200; unauthenticated children returned 401, unknown API route 404 and unsupported health method 405. All probes preserved the supplied request ID; errors used the consistent envelope, security headers and no-store.
- `NaiviSense-v1-working.zip` updated with source, tests, documentation and the compiled web app. Final packaging checks verify ZIP CRCs, unique entry names, matching source/build bytes and exclusion of credentials/local state.

## Limits

This update does not certify production deployment. Actual HTTPS hosting, PostgreSQL execution, SMTP delivery, backup restore, monitoring and Android device/signing checks remain launch gates. Local server failures are tested without modifying real clinical records; integration outages use injected failures rather than live third-party failures.
