# Startup motion and timing — 7 October 2026

Inspected the owner's phone recording locally. It shows the system splash followed by the larger Flutter intro. The existing logo, background tint, layout, typography and colours are preserved.

The Flutter logo now eases from 72% size to full size with a small settle, followed by the existing gentle float. The diffuse blue halo also changes opacity and scale gently. Entrance animation finishes in 1,050 ms; the web bootstrap uses matching zoom, float and glow animations. Reduced-motion settings keep the artwork static and skip the decorative wait.

| Timing | Before | After |
| --- | ---: | ---: |
| Minimum intro display | 1,800 ms | 1,430 ms |
| Exit fade | 380 ms | 380 ms |
| Normal intro when session is ready | 2,180 ms | 1,810 ms |

The programmed intro is exactly 370 ms shorter. Android system/engine startup and unresolved session restoration can add time; access remains covered until restoration finishes.

The eight startup checks pass, including the shorter timing boundary, blocked account actions, once-per-launch behaviour, slow restoration, reduced motion, disposal, responsive layouts and the actual bundled artwork render. Analyzer reports zero errors and zero warnings, with 85 existing informational notices. The web release built successfully and its source fingerprint matches the current frontend. Live browser inspection confirmed both the logo motion and pulsing halo.

Preview: https://michael-sociology-beer-parties.trycloudflare.com/downloads/intro-preview.html

The standalone preview repeats the motion for inspection; the actual app dismisses its intro when the timing and session-readiness conditions are satisfied.

The optimized ARM32/ARM64 APK built successfully. Its v2 signature, ZIP integrity, exact original logo and compiled test backend are verified. The public download matches SHA-256 `dddd9b9e927df010b6fc0d1bee14155cc18ffc4d1188c66b71a728863c42b5d9` (47,900,596 bytes). Evidence is recorded in `MVP_APK_VERIFICATION_2026-10-07.json`.

APK: https://michael-sociology-beer-parties.trycloudflare.com/downloads/MVP-testing.apk

A physical phone check remains with the team. The existing temporary public backend still requires the owner's PC to stay online. No backend or AI changes were made.
