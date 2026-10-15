# Intro lighting adjustment — 7 October 2026

The subsequent startup motion and 370 ms duration reduction are documented in `MVP_INTRO_MOTION_2026-10-07.md`. The lighting design and exact original artwork below remain in place.

The original logo, wordmark, tagline, layout, text colours, coloured loading line and startup behaviour are preserved. The rejected pale screen and replacement logo were reverted before release.

Only two visual adjustments remain: a slight blue tint to the existing background (`#152B43`, with a `#2A435D` radial centre), and a diffuse translucent blue glow behind the original artwork. Flutter and the web bootstrap use a radial halo which fades to transparency. Native Android startup uses the same background tint and a static soft halo on pre-Android-12 launch screens; Android 12+ retains its system-managed static logo.

The Flutter, web and Android copies of the logo match the original asset exactly (SHA-256 `64231caf6fe3b9369ff99a340dcdfa83fe810e9756641fd50df745923925d8d7`). No generated replacement is referenced or included in the app. No backend or AI change was made.

The eight existing startup tests pass on the corrected design, including readiness, input blocking, reduced motion, disposal and mobile/tablet/landscape layouts with enlarged text. The actual Flutter phone render is `MVP_INTRO_PREVIEW_2026-10-07.png`; `MVP_INTRO_PREVIEW.html` is a standalone animated visual preview.

Flutter analysis reports zero errors and zero warnings (85 pre-existing informational notices). The corrected web release built successfully and its source fingerprint matches the current frontend. The existing public test site and animated preview were refreshed; browser inspection confirmed the original branding and soft blue halo.

The optimized ARM32/ARM64 APK rebuilt successfully. Its v2 signature, ZIP integrity, bundled original logo and compiled backend URL are verified. The public download checksum matches the rebuilt APK: `4f36cb598470a7db785b34329d02a8584d4aed321b2fe46da8004f2310eb9cd5` (47,900,596 bytes). Verification is recorded in `MVP_APK_VERIFICATION_2026-10-07.json`.

Preview: https://michael-sociology-beer-parties.trycloudflare.com/downloads/intro-preview.html

APK: https://michael-sociology-beer-parties.trycloudflare.com/downloads/MVP-testing.apk

Physical Android appearance remains to be checked on a phone. The public test backend still runs through the existing temporary tunnel on the owner's PC.
