# NaiviSense CI and release delivery

The source repository is private: https://github.com/Bharath122babu/naivisense-mvp-test.
The active workflow is `.github/workflows/release-checks.yml`.

Jobs use `ubuntu-24.04`, the runner image used for the verified build, to avoid
automatic changes to the Ubuntu major version. Artifact upload and download
actions use Node.js 24 releases pinned to their reviewed commit SHAs
([upload v7.0.2](https://github.com/actions/upload-artifact/releases/tag/v7.0.2),
[download v8.0.2](https://github.com/actions/download-artifact/releases/tag/v8.0.2)).
Default ZIP transfer and download digest validation remain enabled. Updating
these pins requires rerunning the workflow, including the artifact handoffs.

## What runs

Pushes to `main`, `release/**` and `cleanup/**`, pull requests, version tags and
manual dispatches run the test gates. Superseded branch runs are cancelled;
tagged release runs finish independently.

1. Backend tests run on a disposable SQLite database, followed by route/schema,
   frontend import and Python/Dart dependency audits.
2. The complete backend suite runs independently on PostgreSQL 16 and 17 with
   pgvector and Redis. Each database is migrated first, its schema is checked,
   and integration skips cause failure.
3. Flutter analysis rejects errors and warnings, runs the widget/unit tests,
   and builds web with a source fingerprint. Existing informational lints are
   reported without failing the build.
4. Trusted pushes build an optimized ARM32/ARM64 testing APK after the tests
   pass. The existing signing identity is restored from `MVP_KEYSTORE_BASE64`
   in GitHub Actions secrets. Its certificate is checked explicitly, allowing
   updates over existing test installations. Pull requests do not receive this
   secret or produce distributable APKs.
5. A Docker rehearsal checks production startup and encrypted backup/restore
   with disposable databases, volumes and randomly generated test secrets.
6. Only after every gate passes, the packaging job creates `NaiviSense.apk`,
   `NaiviSense-source.zip`, their SHA-256 files and `release-manifest.json`.
   The ZIP includes backend, Flutter source, migrations, tests, tools, CI files
   and the matching prebuilt web app. Local configuration, keys, account data,
   databases, uploads, toolchains and old APK/ZIP files are excluded.

## Delivery

Successful ordinary pushes expose the bundle as the `naivisense-mvp-release`
Actions artifact for three days. Intermediate web/APK artifacts expire after
one day to limit private repository storage use. Push a version tag such as `v1.0.4-test.11` to
create a **draft prerelease** with the same assets after every gate succeeds.
Review and publish that draft from GitHub Releases when ready. No workflow
deploys to the live backend or migrates the live database.

For recovery troubleshooting, manual dispatch offers `operations_only=true`.
That mode checks the committed web build's freshness and runs only the
disposable Docker rehearsal. It never packages or delivers a release. Failure
diagnostics identify the stage and redact generated credentials before logging.
Ordinary releases still require every test and build gate.

An additional manual `production-verification.yml` workflow measures a bounded
250-user synthetic workload on two workers with PostgreSQL/Redis, uploads and
authenticated Socket.IO. Its AI provider is explicitly simulated to test shared
leases without charges. Keep the resulting report and its limitations; this is
not an automatic approval of the live host. See `PRODUCTION_OPERATIONS.md` and
`PRODUCTION_GATES_2026-10-16.md` for deployment and remaining acceptance gates.

The MVP APK uses the existing public test backend and its wake endpoint. That
host sleeps and is subject to free hosting quotas; CI artifacts do not change
that availability limit. This is a test build signed with the existing MVP
certificate, not a Play Store production release.

## Local verification and packaging

Use the pinned Flutter version in the workflow and Python 3.13 or the tested
local environment. Install `backend/requirements.lock` and `pytest` first.

```sh
python -m pytest backend/tests -q
python tools/audit_frontend.py
cd naivisense
flutter pub get --enforce-lockfile
flutter analyze --no-fatal-infos
flutter test --no-pub
cd ..
python tools/build_web.py
python tools/package_release.py --output ../NaiviSense-source.zip
python tools/release_manifest.py --source ../NaiviSense-source.zip --apk ../NaiviSense.apk --output ../release-manifest.json
```

Run backend tests with `PYTHONPATH=backend` when invoking them from the project
root. Real PostgreSQL/Redis tests require explicitly supplied disposable URLs;
SQLite cannot verify those concurrency and delivery behaviours. Android
building requires the SDK, JDK 17 and the existing private test keystore; on
Windows `tools/build_test_apk.ps1` handles the local tool locations. Never put
the keystore or backend environment values in the source repository.
