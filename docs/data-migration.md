# Historical data migration

The supplied source archive contained application code but no live database dump/credentials. Therefore this rebuild does **not** claim that historical production records were migrated.

## Safe migration sequence

1. Freeze writes to the legacy deployment or take a transactionally consistent export.
2. Back up the export immutably before transformation.
3. Inventory collection counts and required fields; reconcile users, children and role/center ownership before dependent records.
4. Transform legacy identifiers into the retained 24-character API ID format where possible; maintain an explicit ID mapping table for any value that must change.
5. Import in foreign-key order: users/center profiles, staff/parent profiles, children/assignments, sessions/assessments, plans/logs, clinical records, media metadata, payments/settings/chat, knowledge documents.
6. Do not copy plaintext provider credentials. Re-encrypt supported secrets with `FIELD_ENCRYPTION_KEY`, or reconnect the integration.
7. Password hashes must be handled according to the exact legacy scheme. If the legacy hash cannot be safely verified by the new server, force a password reset rather than fabricating credentials.
8. Rebuild knowledge chunks with the **current** Gemini embedding model, dimensions and asymmetric retrieval formatting. Never reuse vectors produced by an incompatible model/prefix scheme.
9. Run reconciliation: source/target row counts, orphan checks, tenant ownership checks, date/range checks and sampled business-flow verification.
10. Only cut over after backups, rollback procedure and user acceptance tests are complete.

## Why there is no automatic blind importer

Mongo-style documents often encode historical schema drift. Importing unknown production documents without seeing the actual export can silently misassign children, users or clinical records. The final mapping should be written against the real export and tested on a copy first.
