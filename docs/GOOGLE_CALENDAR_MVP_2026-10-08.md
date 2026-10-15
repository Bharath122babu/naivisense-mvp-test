# Google Calendar MVP

The centre head authorizes one Google account for centre scheduling. The app opens Google's browser authorization flow; the backend exchanges the code and encrypts the offline refresh token. It requests `openid`, `email` and `https://www.googleapis.com/auth/calendar.events`. This Google scope permits event access across calendars, while this implementation uses only `primary`.

NaiviSense's phone/password login remains the app login. Native Android Credential Manager identity sign-in is not part of this integration. Android returns a small connection-result page because its external browser does not share the APK's authenticated session. The Calendar card refreshes on app resume and has a manual refresh action. Web returns to the centre profile.

## Configuration

Project `project1-510921` has Calendar API enabled and a Web application client named **NaiviSense MVP backend**, alongside the user's Android client. The consent screen is named **NaiviSense MVP Testing** and remains External / Testing. The user-approved Google account was added to the test-user list; further users need separate allowlisting.

Authorized redirect for the current demo:

`https://michael-sociology-beer-parties.trycloudflare.com/api/v1/google/callback`

The private `.local/team-test/google-web-client.json` is configured with:

```powershell
python -m backend.scripts.configure_google_calendar --client-json .local/team-test/google-web-client.json --data-dir .local/team-test
```

This writes Google configuration into the existing private `.env`, preserving Gemini. Restart the isolated demo server to load it. Neither client secrets nor tokens belong in source, ZIPs or APKs. A tunnel change requires a new registered redirect and updated backend/app origin. Google's Testing status gives refresh tokens a seven-day lifetime: [Google OAuth documentation](https://developers.google.com/identity/protocols/oauth2).

## Behaviour and boundaries

- Centre-head-only endpoints start authorization, show connection status, disconnect and explicitly queue upcoming online sessions.
- A signed, ten-minute state contains a random nonce. Only its hash is stored; attempts are single-use. Starting again supersedes the prior attempt; disconnect invalidates unfinished attempts.
- Permission rejection or failure does not overwrite a previously connected account. The backend verifies that the granted scopes include Calendar events and resolves the account email through authenticated Google userinfo.
- Upcoming sync uses existing durable jobs and deterministic event IDs. Online sessions get Calendar events and Meet links; edits/cancellations reconcile with the current session version. Offline sessions are outside the current Calendar flow.
- Clinicians can change only Calendar events linked to their assigned sessions. Parents cannot manage the centre's connection.
- Disconnect clears encrypted credentials locally before calling Google revocation. If Google cannot confirm revocation, the UI tells the owner to remove access from Google Account settings. Existing events are retained.
- Connection itself does not bulk-create events. The centre head reviews and confirms the sync action.

## Verification

Backend: 215 passed, ten external PostgreSQL/Redis integration checks skipped. Four new tests cover one-use state, encryption, role restrictions, partial permissions, superseded/cancelled attempts, explicit job queueing and disconnect.

Flutter: 758 passed. Three new connection-screen tests cover setup-required, retry and confirmed sync/disconnect at phone width. Existing profile and mobile drawer tests now inject Calendar status and verify navigation to the connection screen. Analyzer: no errors or warnings, 85 existing informational notices.

The live backend recognizes the Web client. Actual Google consent, real event creation and physical phone acceptance must be recorded separately; automated provider mocks do not establish those outcomes.

Release web and signed ARM32/ARM64 APK version code 5 were rebuilt and published. The live web asset matches the compiled file. APK signature, ZIP CRC, package name, compiled host and public download checksum passed. APK SHA-256: `fe3973eab39c1dd8ad365b9409abea66b9a72a78baf84649e5aadc9115497c2b` (47,982,544 bytes / 45.8 MiB).

The real centre-head browser journey opens the new Calendar screen and displays the configured, not-yet-connected state. Google reaches the testing consent notice for the allowed account. At this release point, user authorization is pending; no real event has been created.
