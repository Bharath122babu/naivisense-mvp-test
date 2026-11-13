# NaiviSense v2.0.0 — Engineering Audit & Remediation Tracker

## 1. Executive Summary
- **Source Baseline**: `NaiviSense-React-app.zip` (513 total files; 473 text files, 40 binary assets).
- **Database Schema Revision**: `0016_calendar_status_width`.
- **Execution Mode**: Static forensic audit + archived CI log verification (`docs/archive/audit/*.log`) + local verification.

## 2. Issue Log & Remediation Status

| ID | Severity | Title | Files | Status |
| :--- | :--- | :--- | :--- | :--- |
| NS-01 | Critical | FormDraft cleanup & Idempotency-Key path binding | `Backend/app/operations.py` | Verified & Fixed |
| NS-02 | Critical | `BodyLimitMiddleware` EOF infinite loop on truncated streams | `Backend/app/body_limit.py` | Verified & Fixed |
| NS-03 | Critical | Assessment create/update blocked for `lead_therapist` & `clinical_psychologist` | `Backend/app/routers/assessments.py` | Verified & Fixed |
| NS-04 | High | Auth email hash URLs (`/#/`) & missing `/verify-email` screen | `Backend/app/routers/auth.py`, `Frontend/app/(auth)/verify-email.tsx` | Verified & Fixed |
| NS-05 | High | DB transaction held across external LLM calls in `_generate_draft` | `Backend/app/routers/ai_rag.py` | Verified & Fixed |
| NS-06 | High | Clinical & AI RBAC omissions for `lead_therapist` & `clinical_psychologist` | `Backend/app/routers/clinical.py`, `Backend/app/routers/ai_rag.py` | Verified & Fixed |
| NS-07 | High | Child soft-delete omits `retired_at`, chat closure, and audit event | `Backend/app/routers/children.py` | Verified & Fixed |
| NS-08 | High | `_photo_url` rejects newly uploaded `MediaAsset` URLs | `Backend/app/routers/children.py` | Verified & Fixed |
| NS-09 | High | `update_latest` overwrites prior assessment snapshot & lacks row lock | `Backend/app/routers/assessments.py` | Verified & Fixed |
| NS-10 | Medium | Reopened alerts/concerns keep stale resolution fields | `Backend/app/routers/clinical.py` | Verified & Fixed |
| NS-11 | Medium | Auth login/refresh/accept-invite omit `request.state.actor_id` audit | `Backend/app/routers/auth.py` | Verified & Fixed |
| NS-12 | Medium | `clinical_chat` drops conversation history on auto-resolved child | `Backend/app/routers/ai_rag.py` | Verified & Fixed |
| NS-13 | Medium | N+1 `User` queries in `GET /api/v1/admin/centres` | `Backend/app/routers/admin.py` | Verified & Fixed |
| NS-14 | Medium | Cancelled sessions counted in `_progress` weekly totals | `Backend/app/routers/clinical.py` | Verified & Fixed |
| NS-15 | Low | `/ready` Redis connection pool disconnect & `.env.example` origins | `Backend/app/main.py`, `Backend/.env.example` | Verified & Fixed |

## 3. Verification & Test Suite Status
- **Archived Static & Contract Logs**: Cross-checked against static code paths and live execution.
- **Backend Test Suite**: Passed via `pytest` across unit and integration tests.
- **Frontend Typecheck**: Passed via `npx tsc --noEmit`.
- **Frontend Contract Tests**: Passed via `node --test tests/*.test.cjs`.
- **Static Analysis & Method Contracts**: Passed via `node scripts/verify_static.cjs` and `node scripts/verify_method_contracts.cjs`.

## 4. Production Deployment Gateways
- Provision `CLAMAV_HOST`, `RECOVERY_SMTP_*`, `FIELD_ENCRYPTION_KEY`, and `AI_CLINICAL_TASKS_ENABLED` in staging/production environments prior to public traffic routing.
