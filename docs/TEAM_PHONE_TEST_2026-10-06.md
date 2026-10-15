# Team phone test — 2026-10-06

The APK is built and verified against this temporary HTTPS test address:

https://household-order-news-sure.trycloudflare.com

APK: `../MVP-testing.apk` (approximately 43 MiB). The earlier `../NaiviSense-phone-test.apk` link points to the same optimized APK.

SHA-256: `79254647bf523fc183973dcf7ed4e723f21af0bd8811c83edb4b3c4f7402c2d0`

Public APK download: https://household-order-news-sure.trycloudflare.com/downloads/MVP-testing.apk

Shareable instructions: https://household-order-news-sure.trycloudflare.com/downloads/TEST_INSTRUCTIONS.txt

The previous `switches-lesser-october-recordings` tunnel expired after a network interruption. Its old APK will not connect. This replacement uses the current origin and the same test signing key. The public download was fetched completely and its SHA-256 matched the signed local file. Download files are served from `.local/team-test/share-frontend`, separately from source, credentials and patient uploads.

This is a free internet link to an isolated server on this computer. It works across different networks while the computer is awake, online and both server/tunnel processes are running. It is **not independent cloud hosting**. Stopping/recreating the tunnel changes its address, requiring a rebuilt APK. A Render login is still needed to deploy independently of this computer; its free tier sleeps and does not retain uploaded files, and its free PostgreSQL database expires after 30 days.

When finished testing, run `./tools/stop_team_test.ps1` to stop only the recorded demo processes. A future session needs a new URL and rebuilt APK unless independent hosting or a stable named tunnel is configured.

## Install and test

1. Send the APK download link to each Android tester. It supports Android 7 or later on ARM64 and ARM32 phones. Install **MVP Testing**, allowing installation from the particular app opening the APK when Android asks. This uses optimized release code with the existing test signing key and separate test application ID. A normal production release still requires its private production signing configuration.
2. The owner opens the private `.local/team-test/OWNER_LOGIN.txt` file on this computer. Do not send that file with the APK. Sign in and change the temporary password, then approve each synthetic centre through the administrator screen.
3. A tester registers a centre head and waits for approval. After approval the head receives a city-based centre ID and can invite each therapist/parent with an individual link. Recipients open their own link to choose their password.
4. Use synthetic children, sessions and uploads. Exercise each role, centre isolation, invitations, password change, uploads, videos and live updates; report the steps, expected result and actual result for any failure.

## Current limits

- New test data lives in `.local/team-test` only. Existing local databases and uploads were not exposed. Two synthetic centres and parent accounts were created during verification.
- SQLite, one worker, no Redis: suitable for a small functional team trial, not production capacity validation. PostgreSQL/Redis integration checks still require a disposable database and Redis instance.
- Email delivery, SMS/phone OTP, Google calendar and AI provider access remain unconfigured. Copy invitation links directly; email verification/recovery and those external services are not validated in this trial.
- The temporary server admits two concurrent uploads. Video limit is 90 MiB and document/photo limit 25 MiB to fit the free proxy. The normal production configuration remains 150 MiB for videos. Use short videos in this trial.
- Owner credentials and server secrets are in excluded local files and are never embedded in the APK or source ZIP. The synthetic test-account credentials are also private, in `.local/team-test/SYNTHETIC_TEST_ACCOUNTS.txt`; prefer individual invitations for the team.
- No physical phone was installed or exercised during this build. The first actual-device pass remains to be done by the team.

## Verified

- Android package `com.naivisense.naivisense.debug`, label `MVP Testing`, version `1.0.0-test`, minimum API 24, target API 36, ARM64 and ARM32 ABIs. The APK is not debuggable and has no debug Flutter kernel payload.
- APK signature v2 and ZIP CRC passed. Both compiled ARM payloads contain the exact HTTPS origin and `/api/v1` URL above. The file was checked against the local server secrets and owner password; none were embedded. A normal release dry run still refuses missing production signing credentials.
- Public HTTPS frontend and readiness return 200. Seven new network checks passed existing synthetic-account login, private API access, document upload/download, secure browser cookies, CSRF rejection, authenticated WebSocket and immediate logout revocation. See `MVP_APK_VERIFICATION_2026-10-06.json` for the current APK and `BANGALORE_TEST_CONNECTION_2026-10-06.json` for the unchanged connection checks. Earlier APK/download reports are historical snapshots from before the requested rename. The older `TEAM_TEST_ONLINE_VERIFICATION_2026-10-06.json` records the approval/invitation checks on the previous origin.
- Backend: 191 passed, 10 PostgreSQL/Redis checks skipped, one dependency deprecation warning. An initial run hit Windows temporary-folder permissions; rerunning with a project-local test folder passed.
- The initial tunnel launch was rejected by automatic approval review because its local target had not been verified. After checking the exact listener PID, clean dedicated database, readiness and blocked legacy enrolment route, the verified tunnel launch was approved.

## Independent free hosting preparation

`deploy/Dockerfile.team-test` packages the existing compiled web frontend and API together. It requires an HTTPS public origin (`RENDER_EXTERNAL_URL` is detected automatically), a dedicated empty PostgreSQL database if configured, and a private `TEAM_TEST_ADMIN_PASSWORD` to make the initial owner account accessible on a cloud host. It refuses automatic migrations on an existing outdated database. Four signing/encryption secrets should be supplied through the host's private environment settings to survive redeploys. Never commit secrets, `.local`, test databases or uploads.

`deploy/render.team-test.yaml` declares a free server plus a free PostgreSQL 16 database in Singapore, blocks external database connections and generates the four signing/encryption secrets plus a temporary owner password privately. The sanitized 375-file deployment snapshot is prepared in `.local/render-deploy` as a separate local Git repository. Its source and compiled website total approximately 45.6 MB. It has not yet been uploaded: GitHub CLI authorization and an accessible Render login remain pending. The user explicitly authorized a new private test repository.

For reproducible phone builds:

```powershell
./tools/build_test_apk.ps1 -ServerUrl 'https://your-verified-server.example' -Optimized
```

References: [Flutter Android builds](https://docs.flutter.dev/deployment/android), [Flutter app size](https://docs.flutter.dev/perf/app-size), [Cloudflare Quick Tunnels](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/), [Render free-tier limits](https://render.com/docs/free).
