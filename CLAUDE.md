# Contributor instructions

- Read `docs/PROJECT_GUIDE.md` for setup and architecture.
- Keep business logic in `backend/app`, Flutter code in `naivisense/lib`, and operational utilities in `tools` or `backend/scripts` as appropriate.
- Preserve role/centre/child authorization, API contracts and clinical history.
- Keep migrations, regression tests, dependency locks, platform assets and licences.
- Never commit credentials, runtime databases, uploads, SDKs or generated builds.
- Update the existing guide when behavior changes. Do not add dated bug reports, review transcripts, screenshots, probe outputs or completed task logs.
- Store verification evidence in CI artifacts and the relevant pull request.
- Delete code only after tracing its callers and checking affected behavior.
- Run focused checks first; complete the required CI gates before merging.
