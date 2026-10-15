# Error handling — 2 October 2026

Objective: ensure API failures produce safe, actionable messages and every request completes.

- [x] Harden Dart error parsing and session refresh/replay; add regression tests.
- [x] Normalize backend HTTP/database errors, correlation IDs and safe diagnostics.
- [x] Fix raw UI exceptions and missing read retries; verify suites, build and package.

No automatic retry of writes after timeouts: the server may already have saved them.
Verification: backend pytest, Flutter regression/full tests, analyzer, route audit, release web build and ZIP integrity.
Production hosting/HTTPS/PostgreSQL/SMTP checks remain separate launch gates.

Evidence: 66 backend and 692 Flutter tests passed; 101 frontend contracts/143 backend operations, unmatched 0. Analyzer: 0 errors, 54 warnings/info. JavaScript web release built successfully; existing WASM compatibility warnings remain. Local health/readiness and expected 401/404/405 error contracts passed. Source/build ZIP integrity and credential exclusions checked during final packaging.
