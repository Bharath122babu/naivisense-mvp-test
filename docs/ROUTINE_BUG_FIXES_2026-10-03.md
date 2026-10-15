# Routine bug fixes — 3 October 2026

Three confirmed defects in scheduling and child records were fixed.

| Problem | Correction |
| --- | --- |
| SQLite discarded timezone offsets on saved dates. Reloaded session timestamps lacked a timezone, so Flutter could interpret UTC as local time. Offset-formatted bookings could also bypass overlap checks. | Normalize parsed instants to UTC before persistence/comparison, and include UTC offsets in serialized dates and session notifications. Out-of-range UTC conversions return validation errors. |
| Child records included expired scheduled sessions in `upcoming_sessions`. Eleven old bookings could hide a future booking behind the ten-item limit. | Filter sessions by their end time before ranking/limiting in both individual and batched child responses. Keep sessions currently in progress. |
| Child age used elapsed days divided by 365.2425, which returned five on a sixth birthday in the reproduced example. | Compare calendar years and month/day, preserving the existing choice of current timezone. |

Changes are confined to `backend/app/validation.py`, `backend/app/serializers.py`, and `backend/app/routers/sessions.py`. Regression coverage is in `backend/tests/test_routine_sessions.py`. No schema migration or frontend source changes were required.

## Verification

- Before the fixes, the initial regression set reproduced **7 failures** with **4 passing controls**.
- After the fixes, all **15 regression cases passed**, covering reloads, positive/negative timezone offsets, booking conflicts, session edits, notification timestamps, invalid boundary dates, upcoming-session limits, birthdays and leap-day birthdays.
- Full backend suite: **102 passed, 6 skipped**, with one existing Starlette/httpx deprecation warning. The five PostgreSQL concurrency tests and one Redis delivery test require external services.
- Full Flutter suite: **699 passed**.
- API audit: **113 client calls / 101 unique contracts / 143 backend operations, 0 unmatched**.
- Schema audit: **38 ORM/migration tables match**, vector dimensions 768.
- Python compilation and frontend import/role audit passed.

Original source files, a reviewable patch and execution logs are saved under `.local/`. Tests used synthetic records and isolated databases. The changes do not infer the original timezone of historical SQLite values whose offset was already discarded. The existing frontend submits session times in UTC.

The local server remains stopped, and the existing release ZIP was not regenerated. These fixes are present in the extracted project's source. No deployment or external integration execution was performed.
