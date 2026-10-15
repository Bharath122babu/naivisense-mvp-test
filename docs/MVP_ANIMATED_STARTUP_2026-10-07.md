# Animated startup — 7 October 2026

Implemented the supplied NaiviSense logo as a bundled, offline-capable introduction in Flutter. The source artwork is unchanged. The subsequent minimal blue tint and halo adjustment is documented in MVP_INTRO_GLOW_2026-10-07.md; it preserves this design and startup behaviour.

## Behavior

- Logo fades in, rises and scales gently; wordmark and tagline follow.
- A subtle breathing movement and brand-colour loading line continue during session restoration.
- The introduction now lasts about 1.43 seconds on a ready launch (370 ms shorter; see MVP_INTRO_MOTION_2026-10-07.md), then fades to the existing login, invitation, password/status gate or role dashboard over 380 ms.
- Router and account permissions remain in control. Underlying account actions and screen-reader content are blocked until the intro leaves.
- It runs once per app launch, not on every login, logout, page change or resume.
- Reduced-motion settings show a static brand screen and skip the decorative delay.
- Longer session restoration displays a connection message after eight seconds; existing authentication timeouts/error handling still apply.
- Inter is bundled with its OFL licence for offline typography.

## Platform startup

Android has a matching dark native launch background and logo, including Android 12+ system splash settings. The native image is static; Flutter supplies the animation as soon as the engine starts. Web includes a branded bootstrap screen before Flutter loads, with a retry option if startup is slow or fails. The custom web bootstrap follows [Flutter's initialization API](https://docs.flutter.dev/platform-integration/web/initialization).

## Validation

749 frontend tests passed, including eight new checks covering timing, input blocking, a single intro per launch, slow readiness, reduced motion, disposed timers/tickers, mobile/tablet/landscape layouts with enlarged text and rendering the actual bundled artwork. Analyzer: no errors or warnings; 85 existing informational notices.

Actual Flutter phone-layout preview: `MVP_INTRO_PREVIEW_2026-10-07.png`.

Fresh web build passed. Browser verification observed the branded bootstrap and its transition to the existing login screen. The signed APK is version 1.0.1-test (build 2); its original logo, bundled font, ARM32/ARM64 contents, compiled host and full public-download checksum passed verification. Physical Android launch and resume behavior remain for the team to check on an actual phone. The private source packager checks the included web build against its source fingerprint and excludes credentials, databases, uploads, APKs, keys and local tooling.

Temporary internet access still runs through the owner's PC; keep it awake and online for remote testing. No permanent cloud hosting was added.

APK verification: `MVP_APK_VERIFICATION_2026-10-07.json`. Public connection checks: `MVP_LIVE_VERIFICATION_2026-10-07.json`.

Animated visual preview: https://michael-sociology-beer-parties.trycloudflare.com/downloads/intro-preview.html

APK: https://michael-sociology-beer-parties.trycloudflare.com/downloads/MVP-testing.apk
