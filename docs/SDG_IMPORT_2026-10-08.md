# Synthetic MVP data import

The owner's supplied `synthetic/naivisense_seed.json` is imported into the isolated team-test database. The previous database is backed up privately before activation. Importing requires an empty staging database; the reusable importer never deletes an existing database.

The dataset contains one centre, six clinical staff, nine parent accounts and ten children, plus a synthetic platform owner and centre head: 17 logins in total. Aarav and Sia share a parent. Other families remain separate. Passwords are independently generated and stored only in a private login sheet outside the source package.

Imported records: 30 source assessments, 20 home plans, six diet plans, 301 appointments, 240 attendance rows, 1,825 task logs, 1,142 meal logs, 2,967 verification rows, 30 goals and 20 payments. Source assessments retain their original domain values and missing domains. Children without a supplied diet plan remain without one.

The seed supplies behaviour rates and assessment anchors rather than individual session history. Appointment attendance, completion logs, review states and session graph scores are deterministic synthetic expansions. Scores vary around interpolated assessment anchors on the app's 0–10 scale. Unassessed session domains use an explicitly marked overall-score proxy; this does not fill missing source assessment domains. Generated trends are labelled as synthetic test data in the app and must not be presented as measured outcomes.

History uses 10 August–8 October 2026. Birthdays are approximated from the supplied ages. Seed Monday=0 weekdays are converted to the app's Sunday=0 representation. The latest supplied home and diet plans remain active through 22 October for demo use. These transformations are recorded in the private database's `sdg_manifest` setting. Staff and child appointment overlap checks pass.

Clinical chat resolves full child names within the current centre and rechecks staff assignment on every request. Naming a different accessible child changes the target and discards the previous child's conversation history. The screen shows the current child and offers Change child. Multiple named children in one message are rejected; duplicate names require the correct profile. Parent chat remains bound to that parent's own selected child and receives only published caregiver-visible records.

The corrected Gemini credential passed model listing, text generation and 768-dimensional embedding probes. A live clinician reply selected Mira Dev after switching from Aarav, and a live parent reply used Aarav's published routines. The server loads `.local/team-test/.env` before application settings. File extensions do not determine provider authentication; the earlier credential value was rejected. The separate Google OAuth client secret is not used for Gemini. Neither credential is packaged in the web app, APK or source archive.

To prepare another fresh staging database, run `python -m scripts.import_sdg --seed ../docs/synthetic/naivisense_seed.json --data-dir <private-test-dir> --output <private-test-dir>/sdg-staged-new.db` from backend. Validate before explicitly activating that isolated database. Never use the synthetic importer to replace production records.

The public test origin is a temporary Cloudflare tunnel to the host computer. Real-phone testing and PostgreSQL/Redis integration checks remain separate from the automated SQLite and Flutter checks.
