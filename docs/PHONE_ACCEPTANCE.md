# Android acceptance — evidence required

No physical device was attached when the 16 October 2026 ADB inventory ran.
Flutter tests, APK signature verification and an emulator do not substitute for
the following physical-device checks. Record the tester, date, device/Android
version, APK SHA-256, backend origin, result and issue evidence for each row.
Use synthetic staging accounts, never real child records.

| Scenario | Acceptance condition | Result |
| --- | --- | --- |
| Install/update and intro | Correct logo, readable layout, no signing conflict or startup crash | Pending |
| Centre onboarding | Centre starts pending; platform review is required before care access | Pending |
| Request membership | Centre code creates an application, not an immediate privileged account | Pending |
| Approve and activate | Centre issues invitation; recipient sets password; expired/replayed link fails | Pending |
| Sign in/recovery | Correct account opens; wrong password stays rejected; real recovery email arrives | Pending |
| Parent isolation | Own child/graphs/plans work; another family's records are inaccessible | Pending |
| Clinician assignment | Assigned child opens by name; unassigned child is rejected; chat history resets on child switch | Pending |
| Session lifecycle | Booking, completion, deliberate scoring, private notes and published parent guidance work | Pending |
| Feedback | Eligible parent can rate/edit; another family, future/cancelled session cannot | Pending |
| Media | Camera/gallery permissions, actual video upload/playback and error recovery work | Pending |
| AI | Correct child context and role boundaries; no invented missing observations; quota/busy errors are usable | Pending |
| Calendar | Real consent returns to app; disposable no-attendee event create/update/delete verified | Pending |
| Offline/interrupted write | Disable/re-enable network; retries do not duplicate session/feedback/upload | Pending |
| Account switching | Logout/login clears previous family's data, drafts, messages and socket subscriptions | Pending |
| App resume | Background/foreground and expired-token refresh restore the correct session | Pending |
| Accessibility/device layout | Keyboard does not hide submission, controls readable at larger font sizes | Pending |

Production uses the independent production package/signing identity. Register
its actual package and certificate with Google only after choosing the final
backend origin. The currently shared MVP APK remains a separate test build.
