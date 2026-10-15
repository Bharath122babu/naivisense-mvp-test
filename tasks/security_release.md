# Security release work — 1 October 2026

Objective: close reproduced access/payment defects, harden account sessions and deployment, and record a truthful release gate.

- [x] Shared child visibility, private fields/media, payment settlement rules and regression tests.
- [x] Browser HttpOnly sessions, CSRF, immediate logout/reset revocation and login abuse controls.
- [x] Account recovery/verification, production configuration, migrations and deployment artifacts prepared.
- [x] Backend security suite, Flutter suite/analyzer/build, dependency/route checks and release report.
- [x] Final package integrity and current local server checks: 926 entries, CRC/source-build/credential-exclusion checks passed; local health/readiness and live CRUD passed. Package SHA-256: c2bfd6be36a21b0b33d8eb07c396922647bf928a6083915b7742b3b5c0b0edc9.
- [ ] External launch gates: actual hosting/domain/SMTP, PostgreSQL container execution, HTTPS/session/integration checks, backup restore, monitoring and Android device/signing verification if required. See docs/SECURITY_RELEASE_2026-10-01.md.

Verification must distinguish local SQLite tests from PostgreSQL/HTTPS/SMTP staging. Missing deployment credentials must not be treated as a passed release gate.
