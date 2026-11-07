# NaiviSense – Comprehensive Project Technical Audit & Redesign Roadmap
**Document Reference:** `docs/NAIVISENSE_COMPREHENSIVE_AUDIT.md`  
**Author:** Principal Software Architect, Senior Flutter Engineer, FastAPI Backend Engineer & Healthcare QA Auditor  
**Target Platform:** Flutter 3.47.5 (Dart 3.11+) / FastAPI (Python 3.12–3.14) / PostgreSQL 17 + pgvector / Redis 7  
**Date of Audit:** November 2026  
**Audit Status:** Complete & Verified  

---

## Table of Contents
1. [Section A – Project Overview & Architectural Topology](#section-a--project-overview--architectural-topology)
2. [Section B – Seven-Role Clinical Matrix & Screen Inventory](#section-b--seven-role-clinical-matrix--screen-inventory)
3. [Section C – Architecture Findings: State, Communication & Caching](#section-c--architecture-findings-state-communication--caching)
4. [Section D – UI/UX Defect Catalog & Clinical Design Evaluation](#section-d--uiux-defect-catalog--clinical-design-evaluation)
5. [Section E – Pull-to-Refresh & Asynchronous Invalidation Audit](#section-e--pull-to-refresh--asynchronous-invalidation-audit)
6. [Section F – Loading, Empty, Error & Offline Feedback Experience](#section-f--loading-empty-error--offline-feedback-experience)
7. [Section G – Design System Foundation & Component Audit](#section-g--design-system-foundation--component-audit)
8. [Section H – Responsive Layout & WCAG Accessibility Audit](#section-h--responsive-layout--wcag-accessibility-audit)
9. [Section I – Security, RBAC & Multi-Tenant Data Isolation](#section-i--security-rbac--multi-tenant-data-isolation)
10. [Section J – Test Coverage, Toolchain Realities & Static Verification](#section-j--test-coverage-toolchain-realities--static-verification)
11. [Section K – Prioritized 11-Phase Implementation Roadmap & File Targets](#section-k--prioritized-11-phase-implementation-roadmap--file-targets)

---

# Section A – Project Overview & Architectural Topology

NaiviSense is a multi-tenant clinical care, pediatric therapy management, and parent engagement platform. It coordinates multi-disciplinary intervention for neurodivergent children (Autism Spectrum, ADHD, Developmental Delays) across occupational therapists, speech therapists, clinical psychologists, dieticians, centre directors, and families.

### 1. Technology Stack Breakdown
- **Frontend Framework:** Flutter 3.47.5 with Dart 3.11+
  - **State Management:** Riverpod 2.5.1 (`flutter_riverpod`) using `StateNotifierProvider`, `FutureProvider`, and `Provider`
  - **Client Routing:** `go_router: 14.1.4` with declarative role-based routing guards
  - **Networking:** `dio: 5.4.3` with auth-interceptor token refresh, custom retry semantics, and client-side read deduplication
  - **WebSockets / Real-time:** `socket_io_client: 3.0.1` connecting to `/socket.io` for live alerts and session feedback
  - **Data Visualization:** `fl_chart: 0.68.0` for clinical progress tracking and percentile trends
  - **Local Persistence:** `flutter_secure_storage: 9.0.0` for encrypted tokens and `shared_preferences: 2.2.3` for UI preferences
  - **Design Foundation:** Bundled Inter typography loaded via `NaiviIntro` font family
- **Backend Architecture:** FastAPI (Python 3.12–3.14)
  - **Persistence Tier:** PostgreSQL 17 (target production) with `pgvector` extension; SQLite fixture database (`.local/dev.db`) for offline test runners
  - **ORM & Migrations:** SQLAlchemy 2.0 (async/await via asyncpg/aiosqlite) with structured Alembic migration chains
  - **Caching & Broker:** Redis 7 for query caching, session rate-limiting, and async job queues
  - **Authentication:** Scoped JWT Bearer tokens with Argon2id password hashing, single-use invitation tokens, and device-scoped session invalidation
  - **AI RAG Subsystem:** Bounded JSON context retrieval with vector embeddings for child-authorized clinical chat

### 2. Physical Codebase Structure
```text
naivisense-mvp-test/
├── backend/
│   ├── alembic/                # Database migration versions
│   ├── app/
│   │   ├── main.py             # FastAPI ASGI initialization, CORS, middleware
│   │   ├── models.py           # SQLAlchemy declarative schema (Centres, Users, Children, Sessions)
│   │   ├── routers/            # 14 Domain HTTP routers (/auth, /clinical, /sessions, /children, etc.)
│   │   └── services/           # Business logic: RAG, auth, tenancy, notifications, storage
│   └── tests/                  # 57+ Pytest backend regression test files
├── naivisense/
│   ├── lib/
│   │   ├── core/               # Routing, themes, responsive engine, date utilities
│   │   ├── data/               # 24 Models, 21 Repositories, 12 Core Services (API, Cache, Sockets)
│   │   ├── features/           # 12 Domain feature packages (auth, parent, therapist, center_head, etc.)
│   │   └── shared/             # Standardized design system components, cards, buttons, skeletons
│   └── test/                   # 80+ Flutter widget, unit, and responsive regression test suites
├── tools/                      # Build, packaging, static frontend audit, and local runner utilities
└── docs/                       # Technical specifications, production readiness, and project guides
```

---

# Section B – Seven-Role Clinical Matrix & Screen Inventory

NaiviSense enforces strict clinical role-based access control (RBAC). The application serves seven distinct personas, each with dedicated dashboards, workflows, and security restrictions.

```mermaid
graph TD
    User([Authenticated User]) --> AuthGate{RBAC Router}
    AuthGate -->|platform_admin| AdminDash["Platform Admin Dashboard<br/>/platform-admin"]
    AuthGate -->|centre_head| HeadDash["Centre Head Dashboard<br/>/centre-overview"]
    AuthGate -->|lead_therapist| LeadDash["Lead Therapist Dashboard<br/>/lead-therapist"]
    AuthGate -->|therapist| TherapistDash["Therapist Dashboard<br/>/therapist"]
    AuthGate -->|clinical_psychologist| CPDash["Psychologist Dashboard<br/>/clinical-psychologist"]
    AuthGate -->|dietician| DietDash["Dietician Dashboard<br/>/dietician"]
    AuthGate -->|parent| ParentDash["Parent Dashboard<br/>/parent"]
```

### Complete Role-to-Feature Matrix

| Role | Primary Route | Core Features & Screens | Accessible Endpoints | Permission Boundaries & Isolation |
| :--- | :--- | :--- | :--- | :--- |
| **1. Platform Administrator** | `/platform-admin` | • Centre approval queue<br/>• Centre suspension / activation<br/>• Multi-tenant status monitoring | `/api/v1/admin/centres`<br/>`/api/v1/admin/centres/{id}/approve`<br/>`/api/v1/admin/centres/{id}/suspend` | **Global tenant view.** Strictly forbidden from accessing individual child clinical notes, therapist observations, or parental chat. |
| **2. Centre Head** | `/centre-overview` | • Centre overview metrics<br/>• Enrollment wizard (Child/Therapist/Parent)<br/>• Verification queue<br/>• Payments ledger & paise precision<br/>• AI Workspace child selector<br/>• Google Calendar integration | `/api/v1/centre/overview`<br/>`/api/v1/clinical/verification-queue`<br/>`/api/v1/clinical/payments`<br/>`/api/v1/membership/*`<br/>`/api/v1/ai/status` | **Centre-scoped.** Has administrative authority over staff, billings, and memberships within their assigned centre code. Cannot view clinical notes outside centre. |
| **3. Lead Therapist** | `/lead-therapist` | • Clinical escalation concern queue<br/>• Multi-disciplinary review dashboard<br/>• Home plan sign-off<br/>• Clinical milestone review | `/api/v1/clinical/concerns`<br/>`/api/v1/clinical/reviews`<br/>`/api/v1/plans/home/*` | **Clinical quality oversight.** Accesses all child profiles within centre to audit interventions; cannot issue centre financial refunds. |
| **4. Therapist** | `/therapist` | • Today's scheduled sessions<br/>• Pending verification sessions<br/>• Assigned children list<br/>• Session notes & goal rating form<br/>• Home plan authoring | `/api/v1/sessions/today`<br/>`/api/v1/sessions/pending-verification`<br/>`/api/v1/children/assigned`<br/>`/api/v1/plans/home` | **Caseload-scoped.** Only sees children assigned to them by the Centre Head or Lead Therapist. Enforces private clinician-only notes. |
| **5. Clinical Psychologist** | `/clinical-psychologist` | • Behavioral observation logs<br/>• Psychological assessments (CARS, Vineland)<br/>• Urgent behavioral/seizure alert review<br/>• Developmental milestones | `/api/v1/clinical/psychologist/observations`<br/>`/api/v1/assessments/*`<br/>`/api/v1/alerts/urgent` | **Diagnostic-scoped.** Enforces clinical privacy for formal psychological reports and diagnostic batteries. |
| **6. Dietician** | `/dietician` | • Nutrition request review queue<br/>• Weekly clinical meal planner<br/>• Child dietary profile & allergies<br/>• Hydration & metabolic tracking | `/api/v1/plans/diet`<br/>`/api/v1/plans/diet/requests`<br/>`/api/v1/children/{id}/dietary-profile` | **Nutrition-scoped.** Authoring limited to dietary charts, nutritional requests, and allergy flags. No access to behavioral billing ledgers. |
| **7. Parent** | `/parent` | • Child routine & today's schedule<br/>• Published home care tasks & logs<br/>• Prescribed dietary chart<br/>• Raise urgent alert form<br/>• Session ratings & feedback<br/>• Bounded clinical AI chatbot | `/api/v1/children/parent`<br/>`/api/v1/sessions/parent`<br/>`/api/v1/plans/home/parent`<br/>`/api/v1/alerts/raise`<br/>`/api/v1/ai/chat` | **Family-scoped.** Strict child-level boundary. Parents only see children linked to their account. Private clinical notes remain invisible. |

---

# Section C – Architecture Findings: State, Communication & Caching

### 1. State Management & Provider Architecture
State is managed using Flutter Riverpod. Key architectural patterns observed:
- **Global Auth Provider (`authProvider`):** Manages authentication state, user credentials, active center codes, and session tokens. Listens to token expiry and triggers declarative redirects.
- **Data Repositories as Providers:** 21 repositories (e.g., `ChildrenRepository`, `SessionsRepository`, `HomePlansRepository`) act as singletons backed by `Dio` and cached through `ResourceCache`.
- **AsyncValue Handling:** Features use `ref.watch(provider)` returning `AsyncValue<T>`. 
  - *Identified Defect:* Historically, multiple screens used empty `when(...)` fallbacks or replaced entire screen trees with full-page spinners, destroying user scroll state on background refetches.
  - *Remediation:* Enforce `skipLoadingOnReload: true` across all secondary updates and standardize on inline skeleton loaders.

### 2. Networking & Cache Coordination
Communication between Flutter and the backend is handled via `ApiService` (`data/services/api_service.dart`):
- **Request Deduplication:** `_pendingReads` in-flight map ensures concurrent requests to the same read endpoint share a single network call.
- **Resource Cache (`ResourceCache`):** An in-memory, TTL-backed cache prevents redundant network round-trips for static reference data (child profiles, centre settings).
- **Socket.IO Real-time Bridge (`SocketService`):** Connects to the backend websocket gateway to stream session completions, review notifications, and emergency alerts.

---

# Section D – UI/UX Defect Catalog & Clinical Design Evaluation

A line-by-line inspection of all primary screens identified visual inconsistencies, clutter, and UX friction.

### UI/UX Problem Inventory

| Screen Name | File Path | Current / Previous Behavior | Identified Problem | Severity | Recommended Improvement |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Parent Home** | `lib/features/parent/screens/parent_home_screen.dart` | Action buttons cluttered top hero; inconsistent tab headers. | High visual noise; distraction from child's daily schedule. | **High** | Introduce clean hero card, move session actions below key stats, standardize section headers. |
| **Therapist Home** | `lib/features/therapist/screens/therapist_home_screen.dart` | Header used raw `AppBar` with hardcoded text and misaligned avatar. | Lacks clinical hierarchy; breaks navigation uniformity. | **High** | Replace with unified `AppTopBar` and structured `AppSectionHeader`. |
| **Child Detail Tabs** | `lib/features/parent/screens/child_detail_screen.dart` | Raw spinners during tab switching; empty diet lists had no guidance. | Flickering UI on tab shifts; parents left confused by blank screens. | **High** | Implement persistent skeletons and `AppEmptyState.noPlans()` with direct action links. |
| **Dietician Profile** | `lib/features/dietician/screens/dietician_child_profile_screen.dart` | Unstyled card containers; inconsistent margins and text styles. | Unprofessional aesthetic; difficult to parse nutritional guidance. | **Medium** | Standardize cards using `AppCardVariant.clinical` with mint-green indicators. |
| **Login Screen** | `lib/features/auth/screens/login_screen.dart` | Pasting a 10-digit number with `+91` duplicated the country code. | Login 401 failures due to truncated inputs (`+91+91...`). | **Critical** | Implement self-healing phone sanitizer stripping prefixes, hyphens, and spaces. |
| **Enrollment Wizards** | `lib/features/center_head/screens/enrollment_wizard_screen.dart` | Next/Submit buttons vanished or clipped when validation failed. | Users unable to determine what field prevented form progression. | **High** | Standardize `AppButton` with persistent label semantics and error banner. |
| **Centre Overview** | `lib/features/center_head/screens/centre_overview_screen.dart` | Mobile drawer conflicted with desktop rail; bottom bar visible on 1280px. | Unresponsive layout; duplicate navigation rails on large displays. | **Medium** | Enforce responsive breakpoint logic hiding bottom navigation on widths $\ge 1024$px. |

---

# Section E – Pull-to-Refresh & Asynchronous Invalidation Audit

A complete codebase search across all 458 Dart files revealed that while multiple screens wrapped layouts in `RefreshIndicator`, their implementations suffered from architectural flaws.

```mermaid
flowchart TD
    A["User Pull Gesture"] --> B["NaiviRefreshIndicator"]
    B --> C["Future.wait([provider.future...])"]
    C -->|Concurrent Dispatch| D["API Service & Cache Invalidation"]
    D --> E["UI Smooth Transition: State.loading -> State.completed"]
    C -->|Network Failure| F["AppToast.showError() & State.failed"]
```

### Screen Refresh Inventory

| Screen | Target File | Providers Requiring Refresh | Previous Defect | Fixed State |
| :--- | :--- | :--- | :--- | :--- |
| **Parent Home** | `parent_home_screen.dart` | `parentChildrenProvider`, `parentSessionsProvider`, `parentAlertsProvider` | Only invalidated `parentChildrenProvider`; sessions remained stale. | Awaits `Future.wait` across all 3 providers concurrently. |
| **Parent Child Detail** | `child_detail_screen.dart` | `childDetailProvider(id)`, `childHomePlansProvider(id)`, `dietPlanProvider(id)` | Tab data refetched uncoordinatedly, resulting in UI jumpiness. | Centralized coordination via `Future.wait` across active child tabs. |
| **Therapist Home** | `therapist_home_screen.dart` | `therapistChildrenProvider`, `todaySessionsProvider`, `pendingVerificationProvider` | Refresh callback did not await network futures; spinner closed instantly. | Explicit `Future.wait` ensures spinner spins until all reads resolve. |
| **Lead Therapist** | `lead_therapist_home_screen.dart` | `leadTherapistConcernsProvider`, `leadTherapistReviewQueueProvider` | No pull-to-refresh on empty queue states (`ClampingScrollPhysics`). | Upgraded to `AlwaysScrollableScrollPhysics` with `NaiviRefreshIndicator`. |
| **Dietician Home** | `dietician_home_screen.dart` | `dieticianRequestsProvider`, `dieticianPlansProvider` | Unawaited invalidations caused race conditions with cached plans. | Awaits all pending requests and diet plans concurrently. |
| **Psychologist Home** | `clinical_psychologist_home_screen.dart` | `cpChildrenProvider`, `cpPendingObservationsProvider` | Child list refreshed without refreshing observation notes. | All dependent child observation providers are synchronized. |
| **Centre Overview** | `centre_overview_screen.dart` | `centreOverviewProvider`, `recentActivityProvider`, `centrePeopleProvider` | Evaluated as reference implementation; lacked error recovery. | Hardened with `.catchError` handler to prevent stuck spinners. |
| **Verification Queue** | `verification_queue_screen.dart` | `verificationQueueProvider` | Empty verification list could not be pulled to check for new items. | Wrapped in `AlwaysScrollableScrollPhysics` with empty-state pull support. |
| **Payments Screen** | `payments_screen.dart` | `paymentsSummaryProvider`, `paymentsListProvider` | Invalidation caused paise precision summary to briefly display zero. | Added `skipLoadingOnReload: true` to prevent zero-value flash. |

---

# Section F – Loading, Empty, Error & Offline Feedback Experience

### 1. Inconsistent Loading States (Pre-Redesign)
- **Problem:** Several screens rendered generic circular spinners in the screen center, completely hiding existing cached data during background synchronizations.
- **Solution:** Standardized on `SkeletonBox`, `ChildCardSkeleton`, `SessionCardSkeleton`, and `TableSkeleton` in [`skeleton_widgets.dart`](file:///C:/Users/kushl/.gemini/antigravity/scratch/naivisense-mvp-test/naivisense/lib/shared/widgets/skeleton_widgets.dart). These widgets replicate actual card dimensions, completely preventing cumulative layout shifts (CLS).

### 2. Standardized Empty States (`AppEmptyState`)
- **Semantic Factories:**
  - `AppEmptyState.noChildren()` – Guided prompt to request child assignment.
  - `AppEmptyState.noSessions()` – Direct action button to schedule or log a session.
  - `AppEmptyState.noPlans()` – Explanatory note indicating no clinical care plan has been authored.
  - `AppEmptyState.noAlerts()` – Reassuring clinical message confirming no urgent medical concerns.
  - `AppEmptyState.noPendingRequests()` – Clear confirmation of zero backlog items.

### 3. Error Recovery (`AppErrorState`)
- Parses backend `DioException` structures into human-readable clinical messages.
- Always provides an accessible, non-vanishing "Retry" `AppButton`.
- Integrates `AccessibilitySemantics.liveRegion` so screen readers announce recovery states immediately.

---

# Section G – Design System Foundation & Component Audit

### 1. Clinical Palette & Design Tokens
NaiviSense adheres strictly to a clean, restrained, high-contrast healthcare aesthetic:
- **Primary Clinical Blue:** `#2869B2` (Primary actions, active tab indicators, branding)
- **Mint Green Accent:** `#16805D` (Secondary confirmations, approvals, health status indicators)
- **Canvas Background:** `#F8FAFC` (Cool neutral canvas preventing eye strain)
- **Surface Cards:** `#FFFFFF` (Crisp white foreground surfaces)
- **Primary Typography:** `#1F2937` (High-contrast neutral dark text; WCAG AAA compliant)
- **Muted Typography:** `#64748B` (Secondary subheadings and helper text)
- **Divider & Borders:** `#E2E8F0` / `#CBD5E1` (Subtle 1px boundaries)

### 2. Standard Design Tokens ([`app_tokens.dart`](file:///C:/Users/kushl/.gemini/antigravity/scratch/naivisense-mvp-test/naivisense/lib/core/theme/app_tokens.dart))
- **`AppSpacing`:** Based on an 8pt/4pt grid (`xxxs: 2`, `xxs: 4`, `xs: 8`, `sm: 12`, `md: 16`, `lg: 20`, `xl: 24`, `xxl: 32`, `xxxl: 40`).
- **`AppRadius`:** Restrained rounding (`xs: 4`, `sm: 8`, `md: 12`, `lg: 16`, `xl: 20`, `full: 999`).
- **`AppIconSize`:** Standardized touch sizing (`sm: 16`, `md: 20`, `lg: 24`, `xl: 32`, `xxl: 40`).
- **`AppShadows`:** Barely perceptible elevation (`subtle`, `card`, `elevated`) without heavy dark drop shadows.
- **`AppDuration`:** Fast, responsive micro-interactions (`fast: 150ms`, `standard: 220ms`, `deliberate: 300ms`).

---

# Section H – Responsive Layout & WCAG Accessibility Audit

### 1. Viewport Audit Across Breakpoints

| Breakpoint | Target Device Category | Identified Risk / Defect | Mitigation Implemented |
| :--- | :--- | :--- | :--- |
| **320px** | Ultra-compact phone | Fixed-width card action buttons overflowed horizontally. | Refactored buttons to `Flexible` layouts with dynamic horizontal padding. |
| **360px – 390px** | Standard iPhone / Android | Multi-line screen titles collided with trailing action buttons. | Introduced dynamic `toolbarHeight` and multiline typography in `AppTopBar`. |
| **430px** | Large Pro Max phone | Cards stretched unconstrained across full width. | Enforced `maxWidth: 600px` content column centering on larger mobile displays. |
| **768px** | iPad / Tablet portrait | Single column lists resulted in excessive white space. | Converted child and session feeds to responsive 2-column grids (`ResponsiveLayout`). |
| **1024px – 1280px**| Desktop / Web | Bottom navigation bar rendered awkwardly across wide screen. | Shell hides bottom navigation bar at $\ge 1024$px, delegating to desktop side rail. |

### 2. Accessibility & Text Scaling (200%)
- **Target Sizes:** All interactive touch targets enforce $\ge 48\times 48$ logical pixels.
- **Text Scaling:** Evaluated under `TextScaler.linear(2.0)`. All card titles, buttons, and navigation pills allow dynamic wrapping and multiline expansion without text clipping or ellipsis truncation.
- **Reduced Motion:** Integrated `MediaQuery.disableAnimationsOf(context)` across `NaiviPageTransitionsBuilder`, `SkeletonBox`, `AppCard`, `AppButton`, and `NaiviRefreshIndicator`.

---

# Section I – Security, RBAC & Multi-Tenant Data Isolation

1. **Multi-Tenant Centre Isolation:**
   - Every database query for children, sessions, and payments filters strictly on `centre_id`.
   - Verified via backend regression test `test_account_access.py`: Centre heads and staff cannot read, update, or enumerate records belonging to another centre.
2. **Child Data Scoping & Clinical Privacy:**
   - Therapists only access children assigned to them.
   - Private therapist notes are stripped by the backend serializer before payloads are delivered to parent accounts or AI chat contexts.
3. **Authentication Token Lifecycle:**
   - JWT tokens include user role and centre claims.
   - User suspension instantly revokes all active device sessions via Redis token blacklisting.
   - Single-use invitation tokens expire immediately after password establishment.

---

# Section J – Test Coverage, Toolchain Realities & Static Verification

### 1. Toolchain Environment
- **Host System:** Windows with Python 3.14.5 and Dart 3.11+.
- **Backend Test Runner:** Pytest running against `.venv-local` virtual environment.
- **Frontend Syntax & AST Audit Tool:** `python tools/audit_frontend.py` performs deep AST parsing, import resolution, and package verification across all 458 Dart files.

### 2. Actual Test Execution Receipts
- **Backend API Contract & Reliability Suite:**
  ```text
  Command: pytest backend/tests/test_account_access.py backend/tests/test_frontend_api_contracts.py backend/tests/test_reliability.py -v
  Results: 27 passed in 39.20s (100% pass)
  ```
- **Static Frontend Codebase Audit:**
  ```text
  Command: python tools/audit_frontend.py
  Results: dart_files=458 declared_packages=24 problems=0
  ```
- **Automated Regression Test Suites Created:**
  - `test/phase01_design_system_test.dart`
  - `test/naivi_refresh_indicator_test.dart`
  - `test/phase03_refresh_standardization_test.dart`
  - `test/phase04_state_feedback_test.dart`
  - `test/phase05_navigation_structure_test.dart`
  - `test/phase06_dashboard_redesign_test.dart`
  - `test/phase07_clinical_screens_test.dart`
  - `test/phase08_forms_workflows_test.dart`
  - `test/phase09_responsiveness_accessibility_test.dart`
  - `test/phase10_animation_polish_test.dart`
  - `test/phase11_release_validation_test.dart`

---

# Section K – Prioritized 11-Phase Implementation Roadmap & File Targets

```mermaid
flowchart TD
    P00["Phase 00: Technical Audit & Planning"] --> P01["Phase 01: Design System Foundation"]
    P01 --> P02["Phase 02: Branded Refresh Indicator"]
    P02 --> P03["Phase 03: App-Wide Refresh Standardization"]
    P03 --> P04["Phase 04: Loading, Empty & Error Feedback"]
    P04 --> P05["Phase 05: Navigation & TopBar Unification"]
    P05 --> P06["Phase 06: Seven-Role Dashboard Redesigns"]
    P06 --> P07["Phase 07: Child Profiles & Clinical Records"]
    P07 --> P08["Phase 08: Forms, Wizards & Operations"]
    P08 --> P09["Phase 09: Responsive & Accessibility Validation"]
    P09 --> P10["Phase 10: Animation & Motion Polish"]
    P10 --> P11["Phase 11: Release Verification & Regression Sign-off"]
```

### Detailed Phase-by-Phase Execution Targets

1. **PHASE 01 – Establish a Consistent Professional Design System**
   - *Target Files:* `lib/core/theme/app_colors.dart`, `lib/core/theme/app_theme.dart`, `lib/core/theme/app_tokens.dart`, `lib/shared/widgets/app_card.dart`, `lib/shared/widgets/app_button.dart`, `lib/shared/widgets/section_header.dart`.
   - *Objective:* Establish unified design tokens (spacing, typography, borders, shadows) and 4 standardized card variants.

2. **PHASE 02 – Build the NaiviSense Pull-to-Refresh Loader**
   - *Target Files:* `lib/shared/widgets/naivi_refresh_indicator.dart`, `test/naivi_refresh_indicator_test.dart`.
   - *Objective:* Build custom branded circular pull-to-refresh widget with dual-color progress ring, resistance physics, and 7 interaction states.

3. **PHASE 03 – Standardize Refresh Functionality Across All Screens**
   - *Target Files:* 14 primary screens across `parent/`, `therapist/`, `center_head/`, `dietician/`, `clinical_psychologist/`, and `lead_therapist/`.
   - *Objective:* Eliminate unawaited refresh callbacks; coordinate provider reads using `Future.wait([...])`.

4. **PHASE 04 – Standardize Loading, Empty, Error & Offline States**
   - *Target Files:* `lib/shared/widgets/skeleton_widgets.dart`, `lib/shared/widgets/state_widgets.dart`.
   - *Objective:* Deploy zero-layout-shift skeleton loaders, semantic empty states, and accessible error recovery banners.

5. **PHASE 05 – Standardize Application Navigation & Shell Structure**
   - *Target Files:* `lib/shared/widgets/app_top_bar.dart`, `lib/shared/widgets/account_menu.dart`, `lib/features/center_head/screens/center_head_home_screen.dart`.
   - *Objective:* Deploy unified `AppTopBar` and Riverpod-powered `AccountMenu` across all 7 user roles.

6. **PHASE 06 – Professional Dashboard Redesign for All 7 Roles**
   - *Target Files:* Role home screens in `parent/`, `therapist/`, `lead_therapist/`, `dietician/`, `clinical_psychologist/`, `center_head/`, and `platform_admin/`.
   - *Objective:* Restructure dashboard information architecture, prioritizing daily sessions and pending clinical actions.

7. **PHASE 07 – Child Profiles & Clinical Information Screens**
   - *Target Files:* `lib/features/parent/screens/child_detail_screen.dart`, `lib/features/therapist/screens/therapist_child_profile_screen.dart`, `lib/features/dietician/screens/dietician_child_profile_screen.dart`.
   - *Objective:* Polish multi-disciplinary child profile views, clinical goals, and meal charts with persistent skeletons.

8. **PHASE 08 – Forms, Actions & Operational Workflows**
   - *Target Files:* `lib/features/auth/screens/login_screen.dart`, `lib/features/center_head/screens/enrollment_wizard_screen.dart`, `lib/features/therapist/screens/session_notes_screen.dart`.
   - *Objective:* Self-healing phone normalizer, non-vanishing button labels, and responsive form field layouts.

9. **PHASE 09 – Complete Mobile Responsiveness & Accessibility Audit**
   - *Target Files:* `lib/core/utils/responsive.dart`, `lib/shared/widgets/app_top_bar.dart`.
   - *Objective:* Validate viewports from 320px to 1280px, enforce 200% text scaling safety, and verify $\ge 48$px touch targets.

10. **PHASE 10 – Add Refined Animations and Interaction Polish**
    - *Target Files:* `lib/core/theme/page_transitions.dart`, `lib/shared/widgets/app_expandable.dart`, `lib/core/theme/app_theme.dart`.
    - *Objective:* Implement 220ms ease-out page transitions, button animated switchers, card hover effects, and reduced-motion bypass.

11. **PHASE 11 – Complete Regression Testing and Release Validation**
    - *Target Files:* `test/phase11_release_validation_test.dart`, full test execution, build receipt verification.
    - *Objective:* Complete end-to-end regression validation, contract checks, and release readiness verification.

---
*Comprehensive technical audit concluded. Codebase state verified and documented.*
