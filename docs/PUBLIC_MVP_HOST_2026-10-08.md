# Public MVP hosting — 8 October 2026

The synthetic NaiviSense backend now runs on Vercel's free Hobby account in a persistent sandbox in Mumbai. It runs independently of the owner's PC. No card, paid plan or paid upgrade was added.

- Public entry and server wake-up: https://naivisense-mvp-testing.vercel.app
- APK download, with server wake-up: https://naivisense-mvp-testing.vercel.app/apk
- Backend and web app: https://sb-7ocbi5at5sdk.vercel.run
- Final file: `NaiviSense.apk`, version code 7, Android 7 or later, ARM32 and ARM64.
- APK SHA-256: `ac94460f0aafa8dea9ff4ec58df50b3c7693f3202f1421e6dd7d849e8f10f5e5`.

Install version 7 over the previous test APK. The package ID and signing certificate are unchanged. Existing synthetic account passwords are unchanged; use the owner's private SDG account sheet. Previous PC demo records are preserved separately.

## What was verified

192 API checks passed against the public cloud backend: all 17 accounts, ten child profiles, original assessments, generated progress graphs, published plans, parent isolation, clinician child-name access, and real Gemini child switching and parent answers. The copied database contains 301 sessions, 30 assessments, 20 home plans and six diet plans. SQLite integrity and foreign-key checks passed.

The server was deliberately stopped and resumed through the public wake endpoint in 6.23 seconds. Database readiness, delivery, storage and zero failed jobs passed after recovery. A login and authenticated Socket.IO WebSocket passed on the resumed VM. The APK's signature, matching SHA-1, compiled API/wake URLs, two ARM libraries, archive integrity and remote-file checksum were verified. Relevant API, realtime recovery and intro tests passed (26 tests); Flutter analysis has no errors or warnings, with 85 existing informational lints.

Browser access to the new public site was denied by the browser permission system, so this turn did not verify the web UI visually. Physical phone acceptance remains pending.

## Free-host behaviour

Vercel Hobby sandbox sessions last at most 45 minutes. Automatic snapshots preserve the filesystem, including the synthetic SQLite database and uploads. The deployed gateway uses Vercel-managed OIDC to resume the same named sandbox and restart the backend. The APK and new web build call the wake service before API requests and periodically while foregrounded. A stopped server can take several seconds to wake. Use the public entry link for a web visit and the APK link above for a download; a direct backend URL alone does not wake a stopped VM.

This is a testing host, subject to Vercel's free quotas and availability. Hobby excess sandbox usage pauses creation rather than charging money. The sandbox keeps its latest snapshot, with the provider's seven-day inactivity expiration. This setup is sufficient for MVP testing, and is not a production persistence or availability guarantee. The synthetic backup is retained privately on the owner's PC.

## Google Calendar limitation

Appointments and the SDG schedules work inside NaiviSense. Google Calendar event/Meet synchronization is not live on this host. The new callback must be registered on the existing Web OAuth client:

`https://sb-7ocbi5at5sdk.vercel.run/api/v1/google/callback`

Browser permission denied access to Google Cloud Console, so that change could not be made. The cloud connection is paused and the original provider settings remain private for restoration after registration. The app displays that server setup is required. Real Calendar consent and an event test are still required after that. Existing PC-side OAuth configuration is preserved.

Gemini text AI remains active. TTS is disabled; STT, recovery email and SMS OTP are not configured. Use synthetic data for the presentation. Video uploads allow 90 MiB and other files 25 MiB.
