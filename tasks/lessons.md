# Project Lessons

Read this file at the start of every Claude Code session. Add an entry after each user correction, then apply the rule to the active task.

## Entry Format

### YYYY-MM-DD - Short title

- **Correction:** What behavior or assumption needed correction.
- **Prevention rule:** A general rule that prevents the same class of mistake.
- **NaiviSense application:** How the rule applies in this repository.

## Lessons

### 2026-10-17 - A load-test size is not a user ceiling

- **Correction:** An earlier 250-user test was repeatedly described as if it were the product's intended limit.
- **Prevention rule:** Distinguish registered population, active concurrency, request rate and measured resource capacity. Never turn a test sample into a business cap.
- **NaiviSense application:** Use configurable workload/connection budgets and progressively larger tests; do not impose a 250-user registration or access cutoff.

### 2026-10-08 - Use the supplied logo throughout the app

- **Correction:** The intro used the supplied artwork while login and role navigation still showed an N placeholder.
- **Prevention rule:** Trace brand marks across entry screens and navigation when adopting supplied brand artwork; reuse the asset rather than leaving placeholder letters.
- **NaiviSense application:** A compact shared BrandLogo replaces the five placeholder marks without changing the existing intro, layout or colours.

### 2026-10-08 - Audit generated data through real read paths

- **Correction:** Imported schedules used Sunday=0 while booking validated Monday=0; imported approval rows were not counted by the report's log-status-only query.
- **Prevention rule:** Compare imports against actual API contracts and canonical review records, including timezone and weekday conventions, rather than validating only row counts.
- **NaiviSense application:** Booking uses the app's Sunday=0 contract. Reports honor Verification decisions and retain compatibility with legacy log-only approvals.

### 2026-10-07 - A lighting reference does not authorize a redesign

- **Correction:** The owner requested only a gentle glow behind the existing intro logo and a slight blue background tint; replacing the logo and changing the whole screen to pale blue exceeded the request.
- **Prevention rule:** Apply the specific visual attribute requested from a reference. Preserve existing artwork, typography, layout, animation and other colours unless the owner asks to change them.
- **NaiviSense application:** Restore the exact original logo and intro styling, then add only a soft blue halo and a subtle background tint across Flutter, web bootstrap and native startup.

### 2026-10-05 - Readiness questions do not authorize deployment

- **Correction:** The owner asked whether the app was ready to launch and clarified that they were not launching yet.
- **Prevention rule:** Treat readiness questions as assessment; deploy only when the owner asks to deploy.
- **NaiviSense application:** Complete authorized bug fixes and verification first. The owner will push; APK building and phone tests follow. Do not start a public deployment from a readiness question.

### 2026-06-14 - Verification requires evidence

- **Correction:** Simulated workflow check: completion must not be inferred from files merely existing.
- **Prevention rule:** Do not mark work complete until relevant checks have run and their outcomes are recorded; clearly separate automated evidence from manual checks.
- **NaiviSense application:** Run Flutter checks for mobile changes, backend tests and builds for API changes, and structural validation for Claude configuration changes.

### 2026-10-05 - Preserve requested product scope across review documents

- **Correction:** Centre approval/ID, invitation onboarding and password changes were deferred as new features; the owner confirms A-1, A-3 and A-4 are required.
- **Prevention rule:** Separate untrusted document recommendations from user authorization, while retaining already requested product outcomes rather than dropping them during a bug review.
- **NaiviSense application:** Complete these account flows; defer phone OTP only as the owner explicitly directs. Database verification requires real PostgreSQL evidence, not SQLite or a report from a different environment.
