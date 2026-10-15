# Approved account access work - A-1, A-3, A-4

- [x] Confirm scope, inspect current source, preserve source backup.
- [x] Check both startup revision comparisons use the shared constant.
- [x] Implement approval/centre ID, invitations, forced/self-service password change and all-device logout UI.
- [x] Test tenant boundaries, state changes, token races and existing workflows.
- [ ] Verify migrations on a disposable PostgreSQL copy when services are available; never upgrade real data as a test.
- [x] Record capacity/media decisions and regenerate the review ZIP.

Phone OTP is deferred until an SMS provider is selected. PostgreSQL/Redis are not currently discoverable on this Windows machine; confirm whether the supplied statement refers to Claude's separate environment.

Local evidence: 179 backend passes, 10 real-service skips; 715 Flutter passes; web release and source/schema audits passed. The short local capacity probe passed. PostgreSQL/Redis remain an explicit external verification gate; not marked complete.
