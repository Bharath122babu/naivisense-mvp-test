# Verified CI and production delivery

This change closes code-level pipeline gaps. It does not turn the existing
sleeping MVP sandbox into an always-on production host, change repository
visibility, purchase a GitHub plan, or manufacture missing hosting credentials.

## Required test and packaging gates

`release-checks.yml` runs on pull requests, main/release/cleanup pushes, tags and
manual dispatch. It verifies:

1. Workflow syntax/expressions with a checksum-pinned actionlint binary;
   locked backend dependencies, complete backend tests and API/schema audits.
2. Full PostgreSQL 16/17/18 + Redis suites; infrastructure skips fail the run.
3. Flutter analysis/tests and a web build with an input/output freshness receipt.
4. A reusable capacity gate: PRs run 50 synthetic users for 30 seconds; full
   delivery runs 250 users for 600 seconds. These are test scenarios, not app
   account/concurrency limits. The existing thresholds require no unexpected
   failures, correct socket audience/delivery, bounded simulated AI concurrency
   and read/write p95 at or below two seconds. This is isolated CI evidence, not
   live-host capacity or real Gemini latency/quality acceptance.
   Reports retain every HTTP status and separately count explicit retryable AI
   quota/busy/context-change rejections. Concurrent edits must reject outdated
   AI answers; only the exact `409 AI_CONTEXT_CHANGED` retryable contract is an
   expected safety response. Other conflicts and server failures fail the gate.
5. Restricted Docker runtime, encrypted backup/restore, real image promotion and
   deliberately failed public-health-check rollback in disposable CI projects.
6. One stable **CI quality gate** fails if any required result is failed,
   cancelled or skipped. Verified APK/source packaging requires this gate and
   the signed Android job. Tagged delivery remains a draft release for review.

Actions are pinned to full verified upstream commit SHAs; Dependabot proposes
weekly action updates. Baseline workflow tokens are read-only; signing secrets
are not exposed to pull-request jobs.

## Merging on the existing private GitHub plan

The GitHub API reports `main.protected=false` and rejects repository rulesets
with HTTP 403: upgrade or make the repository public. Neither is authorized by
the user's free/private requirements. No workflow can replace GitHub's own
server-enforced branch protection.

Use the implemented gate rather than a direct merge command:

```powershell
python tools/ci_gate.py merge --pr <number> --run-id <successful-run-id>
python tools/ci_gate.py merge --pr <number> --run-id <successful-run-id> --execute
```

It checks the fixed repository/workflow identity, exact commit, completed
successful run, successful CI quality gate, current PR head/base and tested merge
base (or ancestor relationship for a branch run). It rechecks the head/base and
passes `--match-head-commit` before merging; it never uses `--admin`. It rejects
empty/skipped check evidence, unrelated workflows and stale commits. This is a
procedural safeguard: other clients/direct pushes can still bypass it, and the
GitHub merge API does not provide an atomic comparison of both PR head and base.

## MVP and production Android identities

The normal profile remains **mvp**, retaining the existing `.debug` application
ID and test certificate so existing team installations can update. Public MVP
API/socket/wake endpoints now come from repository variables with explicit test
defaults.

Manual CI can select **production**. That profile requires all of:

- Variables `PRODUCTION_API_BASE_URL`, `PRODUCTION_SOCKET_URL`,
  `PRODUCTION_ANDROID_KEY_ALIAS`, `PRODUCTION_ANDROID_CERT_SHA256`.
- Secrets `PRODUCTION_ANDROID_KEYSTORE_BASE64`,
  `PRODUCTION_ANDROID_STORE_PASSWORD`, `PRODUCTION_ANDROID_KEY_PASSWORD`.

The retained private production key has been configured in GitHub without
printing its passwords or adding them to source. A final production origin is still required;
no placeholder URL is configured merely to make a build appear green.
Production refuses sandbox/tunnel/private/placeholder endpoints and missing
signing configuration. It uses `com.naivisense.naivisense`, no MVP wake gateway,
and no fallback to test signing. CI verifies the APK certificate and package ID,
removes temporary key files, and labels the release manifest with its profile.
Production signing secrets are supplied only to the production preparation step
on main; MVP branch builds do not receive them.

## Production promotion workflow

`deploy-production.yml` is an executable **manual continuous-delivery** workflow,
not an automatic live change after every main push. Dispatch it on main with
the full source commit and successful full production-profile CI run ID.

It checks exact main CI identity and the quality/signing/package gates, verifies
all source/APK manifest hashes and profile, and rechecks current main before
transferring anything. SSH uses a pinned host key; unknown hosts are refused.

The owned Docker host must already be bootstrapped with:

- Variables `PRODUCTION_DEPLOY_HOST`, `PRODUCTION_DEPLOY_USER`,
  `PRODUCTION_DEPLOY_ROOT` (for example `/srv/naivisense`).
- Secrets `PRODUCTION_SSH_PRIVATE_KEY`, `PRODUCTION_SSH_KNOWN_HOSTS`.
- Docker/Compose, Python with venv support, working public HTTPS routing and an
  existing healthy production Compose project.
- A private `<root>/private/production.env`, including real database/runtime,
  SMTP/domain and a separate `BACKUP_ENCRYPTION_KEY`. This is not uploaded by CI.
- Off-host backup retention and operator/on-call arrangements appropriate to that
  host. The existing managed Neon/private-media backup workflow remains separate.

There is currently no supplied durable Docker host or SSH configuration. The
Vercel connector returned a team-scope 403, while the correctly scoped existing
Vercel CLI login succeeded. That login does not create a durable Docker host or
production SMTP/domain settings. The current public MVP is not silently promoted.

On the configured host, deployment uses a lock, bounded checked source extraction
and a versioned release directory. The promotion helper builds an immutable
image labelled with its source commit, retains the previous image, creates and
authenticates an encrypted pre-switch database/media backup, switches the API
without changing volumes/credentials, and checks internal and public HTTPS
readiness **including the exact running source commit**. Failure restores the
previous image; success persists the desired image tag and a deployment receipt.

**Schema changes stop before promotion.** A reviewed migration must first be
rehearsed/applied and a rollback image compatible with the resulting schema
established. Automatically downgrading a clinical database is deliberately not
implemented. The first deployment from the older live schema therefore requires
that separate migration procedure; a passing unit suite is not permission to
pretend that transition has occurred.

## Verification

- Added regression coverage for wrong/stale/skipped CI, merge races, production
  signing separation, invalid endpoints, artifact tampering/path traversal,
  migration refusal, backup-before-switch ordering, wrong release identity and
  failed-promotion rollback.
- Verify real packaged archives through the same bounded deployment extractor,
  and reproduce a concurrent clinical edit that rejects a stale AI answer and
  permits a fresh request after the edit.
- Full Docker CI exercises successful promotion and injected failure using
  distinct immutable image labels, checks preserved data, then restores and
  verifies the encrypted backup in a separate project.
- Final run links/results are recorded after this source revision completes CI.

GitHub's plan restrictions and security guidance:
https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches
https://docs.github.com/en/actions/reference/security/secure-use

DevRelay community research was attempted; its connector requires an unavailable
MLH connection. No community claims were inferred from that failure.
