<div align="center">

# 🧠 NaiviSense

### *Intelligent Care Coordination for Child Therapy Centres*

[![Release](https://img.shields.io/badge/release-v1.0.6-blue?style=for-the-badge&logo=github)](https://github.com/p04pranav/NaiviSense-React/releases)
[![FastAPI](https://img.shields.io/badge/FastAPI-0.141-009688?style=for-the-badge&logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com)
[![React Native](https://img.shields.io/badge/React_Native-0.88-61DAFB?style=for-the-badge&logo=react&logoColor=black)](https://reactnative.dev)
[![Expo](https://img.shields.io/badge/Expo-58-000020?style=for-the-badge&logo=expo&logoColor=white)](https://expo.dev)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-pgvector-4169E1?style=for-the-badge&logo=postgresql&logoColor=white)](https://www.postgresql.org)
[![TypeScript](https://img.shields.io/badge/TypeScript-5.9-3178C6?style=for-the-badge&logo=typescript&logoColor=white)](https://www.typescriptlang.org)
[![Python](https://img.shields.io/badge/Python-3.13-3776AB?style=for-the-badge&logo=python&logoColor=white)](https://www.python.org)
[![License](https://img.shields.io/badge/license-Private-red?style=for-the-badge)](/)

---

**NaiviSense** is a unified care-coordination platform where **centre staff**, **clinicians**, **dieticians**, and **parents** collaborate on children's therapy records, scheduled sessions, clinical assessments, home & diet plans, progress reports, real-time messaging, and **AI-assisted clinical drafts** — all with human-in-the-loop approval.

[Getting Started](#-getting-started) · [Architecture](#-architecture) · [Features](#-features) · [API Reference](#-api-endpoints) · [Deployment](#-deployment)

</div>

---

## 📋 Table of Contents

- [Overview](#-overview)
- [Architecture](#-architecture)
- [Tech Stack](#-tech-stack)
- [Features](#-features)
- [Role-Based Access](#-role-based-access-control)
- [Repository Structure](#-repository-structure)
- [Getting Started](#-getting-started)
- [Deployment](#-deployment)
- [API Endpoints](#-api-endpoints)
- [Testing](#-testing)
- [Configuration Reference](#-configuration-reference)
- [Known Limitations](#-known-limitations)
- [Troubleshooting](#-troubleshooting)
- [Contributing](#-contributing)

---

## 🔭 Overview

| Component | Technology | Hosted On |
|:---|:---|:---|
| **Backend** (`Backend/`) | FastAPI, SQLAlchemy, Alembic, PostgreSQL + pgvector | Render (web service + PostgreSQL) |
| **Frontend** (`Frontend/`) | Expo / React Native (TypeScript), exported as a web app | Cloudflare Pages |
| **Android App** (`Frontend/capacitor/`) | Capacitor WebView shell around the Pages site | APK built by GitHub Actions |
| **Media Storage** | Private bucket, S3-compatible API | Cloudflare R2 |
| **AI Drafts** | Gemini (consent-gated, human-approved) | Google AI |

> [!WARNING]
> **Development source — not production-certified.** It has automated tests and documented deployment, but no independent clinical-safety, privacy, or penetration review. **Do not put real children's medical data into it** until such review is completed.

---

## 🏗 Architecture

### System Overview

```mermaid
flowchart TB
    subgraph Clients["🖥️ Client Applications"]
        Browser["🌐 Web Browser<br/><i>Any modern browser</i>"]
        Android["📱 Android APK<br/><i>Capacitor WebView</i>"]
    end

    subgraph CDN["☁️ Cloudflare"]
        Pages["📄 Cloudflare Pages<br/><i>Static Expo Web Build</i>"]
        R2["🗄️ Cloudflare R2<br/><i>Private Media Storage</i>"]
    end

    subgraph Backend["⚙️ Render Platform"]
        API["🚀 FastAPI Server<br/><i>1 Worker + Job Runner</i>"]
        DB[("🐘 PostgreSQL<br/><i>pgvector enabled</i>")]
    end

    subgraph External["🔌 External Services"]
        Gemini["🤖 Google Gemini<br/><i>AI Clinical Drafts</i>"]
        Cron["⏰ Cron Job<br/><i>Health ping / 10 min</i>"]
        GCal["📅 Google Calendar<br/><i>Session Sync</i>"]
    end

    Browser -->|"Loads static assets"| Pages
    Android -->|"Opens Pages URL"| Pages
    Browser -->|"HTTPS + Bearer Token"| API
    Android -->|"HTTPS + Bearer Token"| API
    API -->|"SQL queries"| DB
    API -->|"S3-compatible API"| R2
    API -->|"Generation + Embeddings"| Gemini
    API <-->|"Calendar events"| GCal
    Cron -->|"GET /health"| API

    style Clients fill:#1a1a2e,stroke:#e94560,color:#fff
    style CDN fill:#0f3460,stroke:#16213e,color:#fff
    style Backend fill:#533483,stroke:#2b2d42,color:#fff
    style External fill:#1b4332,stroke:#2d6a4f,color:#fff
```

### Request Flow & Authentication

```mermaid
sequenceDiagram
    participant C as 📱 Client
    participant P as ☁️ Cloudflare Pages
    participant A as 🚀 FastAPI
    participant D as 🐘 PostgreSQL
    participant AI as 🤖 Gemini

    C->>P: Load React Native Web App
    P-->>C: Static Bundle (HTML/JS/CSS)

    Note over C,A: Authentication Flow
    C->>A: POST /api/v1/auth/login {phone, password}
    A->>D: Verify credentials + RBAC
    D-->>A: User record + centre context
    A-->>C: {access_token, refresh_token}

    Note over C,A: Authenticated API Calls
    C->>A: GET /api/v1/children (Bearer token)
    A->>A: Validate JWT + enforce tenancy
    A->>D: SELECT * WHERE centre_id = ?
    D-->>A: Scoped child records
    A-->>C: Paginated JSON response

    Note over C,AI: AI-Assisted Drafts
    C->>A: POST /api/v1/ai/draft {context}
    A->>A: Check consent + rate limits
    A->>AI: Generate clinical draft
    AI-->>A: AI-generated content
    A-->>C: Draft (requires human approval ✅)
```

### Data Model Overview

```mermaid
erDiagram
    USER ||--o{ CHILD : "enrolls/manages"
    USER ||--o{ SESSION : "conducts/attends"
    USER ||--o{ CHAT_THREAD : "participates"
    USER {
        string id PK
        string role "7 distinct roles"
        string phone UK
        string name
        string center_id FK
        boolean is_verified
    }

    CHILD ||--o{ SESSION : "scheduled for"
    CHILD ||--o{ ASSESSMENT : "evaluated by"
    CHILD ||--o{ GOAL : "tracked goals"
    CHILD ||--o{ PROGRESS_REPORT : "generated for"
    CHILD ||--o{ DIET_PLAN : "prescribed"
    CHILD {
        string id PK
        string name
        date date_of_birth
        string center_id FK
        string primary_diagnosis
        json medical_history
    }

    SESSION ||--o{ SESSION_NOTE : "documented"
    SESSION ||--o{ ATTENDANCE : "verified"
    SESSION {
        string id PK
        string child_id FK
        string therapist_id FK
        datetime scheduled_at
        string status
        string session_type
    }

    ASSESSMENT {
        string id PK
        string child_id FK
        string assessor_id FK
        string template_id
        json domain_scores
        string status
    }

    GOAL {
        string id PK
        string child_id FK
        string domain
        string description
        string status
        float progress_pct
    }

    DIET_PLAN {
        string id PK
        string child_id FK
        string dietician_id FK
        json meal_plan
        string status
    }

    PROGRESS_REPORT {
        string id PK
        string child_id FK
        json clinical_summary
        datetime generated_at
    }

    KNOWLEDGE_DOCUMENT ||--o{ KNOWLEDGE_CHUNK : "chunked into"
    KNOWLEDGE_DOCUMENT {
        string id PK
        string center_id FK
        string title
        string mime_type
    }

    KNOWLEDGE_CHUNK {
        string id PK
        string document_id FK
        int chunk_index
        text content
        vector embedding "768-dim pgvector"
    }
```

### Role-Based Navigation Architecture

```mermaid
flowchart TD
    subgraph Auth["🔐 Authentication Layer"]
        Login["Phone + Password Login"]
        Invite["One-Time Invitation Link"]
    end

    Login --> Router{"Role-Based<br/>Router"}
    Invite --> Router

    Router -->|"platform_admin"| PA["🏛️ Platform Governance<br/>━━━━━━━━━━━━━━━━━━<br/>• Partner Centres<br/>• Tenant Approvals<br/>• Platform Overview"]

    Router -->|"center_head"| CH["🏢 Centre Operations<br/>━━━━━━━━━━━━━━━━━━<br/>• Team & Members<br/>• Enrolments<br/>• AI Workspace<br/>• Reviews & Payments<br/>• Knowledge Jobs"]

    Router -->|"therapist<br/>lead_therapist"| TH["👨‍⚕️ Clinical Portal<br/>━━━━━━━━━━━━━━━━━━<br/>• Children Directory<br/>• Sessions & Notes<br/>• Clinical Workspace<br/>• Assessments<br/>• Reviews & Concerns"]

    Router -->|"dietician"| DT["🥗 Nutrition Portal<br/>━━━━━━━━━━━━━━━━━━<br/>• Children Directory<br/>• Diet Plans<br/>• Diet Requests<br/>• Meal Planning"]

    Router -->|"clinical_psychologist"| CP["🧠 Psychology Portal<br/>━━━━━━━━━━━━━━━━━━<br/>• Children Directory<br/>• Assessments<br/>• Clinical Concerns<br/>• Evaluations"]

    Router -->|"parent"| PR["👨‍👩‍👧 Family Portal<br/>━━━━━━━━━━━━━━━━━━<br/>• My Children<br/>• Sessions & Feedback<br/>• Home Tasks<br/>• Care Chat<br/>• Payments"]

    style Auth fill:#2d3436,stroke:#636e72,color:#fff
    style PA fill:#6c5ce7,stroke:#a29bfe,color:#fff
    style CH fill:#0984e3,stroke:#74b9ff,color:#fff
    style TH fill:#00b894,stroke:#55efc4,color:#fff
    style DT fill:#fdcb6e,stroke:#ffeaa7,color:#333
    style CP fill:#e17055,stroke:#fab1a0,color:#fff
    style PR fill:#00cec9,stroke:#81ecec,color:#fff
```

### CI/CD Pipeline

```mermaid
flowchart LR
    subgraph Triggers["🎯 Triggers"]
        Push["Push to main"]
        Tag["Push v* tag"]
        Manual["Manual dispatch"]
    end

    subgraph Backend_Deploy["⚙️ Backend Deploy"]
        RenderBP["Render Blueprint<br/><i>render.yaml</i>"]
        Migrate["Run Alembic<br/>Migrations"]
        StartAPI["Start FastAPI<br/>Uvicorn"]
    end

    subgraph Frontend_Deploy["🎨 Frontend Deploy"]
        ExpoBuild["Expo Web<br/>Export"]
        CFPages["Deploy to<br/>Cloudflare Pages"]
    end

    subgraph Android_Build["📱 Android Build"]
        NodeSetup["Node 22 +<br/>Java 21"]
        CapSync["Capacitor<br/>Sync"]
        Gradle["Gradle<br/>Build APK"]
        Sign{"Signing<br/>secrets?"}
        Debug["Debug APK"]
        Release["Signed Release<br/>APK"]
        Upload["Upload Artifact<br/><i>30-day retention</i>"]
    end

    Push --> RenderBP
    Push --> ExpoBuild
    Tag --> Android_Build
    Manual --> Android_Build

    RenderBP --> Migrate --> StartAPI
    ExpoBuild --> CFPages

    NodeSetup --> CapSync --> Gradle --> Sign
    Sign -->|"No"| Debug --> Upload
    Sign -->|"Yes"| Release --> Upload

    style Triggers fill:#2d3436,stroke:#636e72,color:#fff
    style Backend_Deploy fill:#6c5ce7,stroke:#a29bfe,color:#fff
    style Frontend_Deploy fill:#0984e3,stroke:#74b9ff,color:#fff
    style Android_Build fill:#00b894,stroke:#55efc4,color:#fff
```

---

## 🛠 Tech Stack

<table>
<tr>
<td align="center" width="50%">

### Backend
| Technology | Purpose |
|:---|:---|
| **FastAPI** 0.141 | Async REST API framework |
| **SQLAlchemy** 2.1 | ORM with async support |
| **Alembic** 1.20 | Database migrations |
| **PostgreSQL** + pgvector | Relational DB + vector search |
| **Pydantic** 2.13 | Request/response validation |
| **PyJWT** | JWT access & refresh tokens |
| **python-socketio** | Real-time WebSocket events |
| **httpx** | Async HTTP client |
| **Redis** (optional) | Multi-worker coordination |
| **Cryptography** | Field-level encryption |

</td>
<td align="center" width="50%">

### Frontend
| Technology | Purpose |
|:---|:---|
| **React Native** 0.88 | Cross-platform UI framework |
| **Expo** 58 | Managed workflow + toolchain |
| **Expo Router** | File-based typed routing |
| **TypeScript** 5.9 | Static type safety |
| **React** 19.3 | UI component library |
| **Socket.IO Client** | Real-time event streaming |
| **Expo Secure Store** | Encrypted credential storage |
| **Expo Image/Video** | Media capture & playback |
| **Expo Location** | Geofence attendance verification |
| **Capacitor** | Android WebView APK shell |

</td>
</tr>
</table>

---

## ✨ Features

<table>
<tr>
<td width="50%">

### 👶 Child Care Management
- Multi-domain developmental profiles
- Medical history & diagnosis tracking
- Photo & document attachments
- Cross-specialist care continuity

### 📅 Session Scheduling
- Calendar view with Google Calendar sync
- Attendance verification via geofencing
- Session notes with clinical templates
- Automated session reminders

### 📊 Assessments & Reports
- Standardized developmental assessments
- Domain-wise scoring & benchmarks
- AI-generated progress reports
- Longitudinal outcome tracking

</td>
<td width="50%">

### 🤖 AI Clinical Intelligence
- Gemini-powered clinical draft generation
- Human-in-the-loop approval workflow
- RAG over centre knowledge base
- Vector similarity search (pgvector)

### 🥗 Diet & Nutrition
- Dietician consultation workflow
- AI-assisted meal plan generation
- Diet request → plan → approval pipeline
- Family-accessible diet instructions

### 🔒 Security & Compliance
- Role-based access control (7 roles)
- Centre-level data isolation (tenancy)
- Field-level encryption for PII
- Signed APKs with keystore management

</td>
</tr>
</table>

**Plus:** Real-time messaging via Socket.IO · Protected clinical video streaming · Notification center · Payment & billing tracking · Team & membership management · Knowledge document ingestion · Responsive layout (mobile ↔ tablet ↔ desktop)

---

## 🔐 Role-Based Access Control

```mermaid
graph LR
    subgraph Roles["User Roles"]
        PA["🏛️ Platform Admin"]
        CH["🏢 Centre Head"]
        LT["👨‍⚕️ Lead Therapist"]
        TH["👩‍⚕️ Therapist"]
        DT["🥗 Dietician"]
        CP["🧠 Clinical Psychologist"]
        PR["👨‍👩‍👧 Parent"]
    end

    subgraph Access["Data Access Scope"]
        All["All Centres"]
        Centre["Entire Centre"]
        Assigned["Assigned Children Only"]
        Own["Own Children Only"]
    end

    PA --> All
    CH --> Centre
    LT --> Centre
    TH --> Assigned
    DT --> Assigned
    CP --> Assigned
    PR --> Own

    style PA fill:#6c5ce7,color:#fff
    style CH fill:#0984e3,color:#fff
    style LT fill:#00b894,color:#fff
    style TH fill:#00b894,color:#fff
    style DT fill:#fdcb6e,color:#333
    style CP fill:#e17055,color:#fff
    style PR fill:#00cec9,color:#fff
```

| Role | Scope | Key Permissions |
|:---|:---|:---|
| `platform_admin` | All centres | Create/suspend centres, re-issue invitations. **Cannot see clinical data.** |
| `center_head` | Own centre | Members, children, payments, reviews, settings, AI workspace |
| `lead_therapist` | Own centre | All children in centre, supervise therapists, review sessions |
| `therapist` | Assigned children | Sessions, clinical notes, assessments, goals, care plans |
| `dietician` | Assigned children | Diet plans, diet requests, nutrition consultations |
| `clinical_psychologist` | Assigned children | Psychological assessments, developmental evaluations |
| `parent` | Own children | View sessions, submit feedback, home tasks, meal logs, chat |

> **Authentication:** Phone number + password. Accounts created via one-time invitation links (no email service required).

---

## 📁 Repository Structure

```
NaiviSense-React/
│
├── 📂 Backend/                        # FastAPI service (deployed to Render)
│   ├── 📂 app/                        # Application core
│   │   ├── config.py                  # Environment-driven settings (dataclass)
│   │   ├── main.py                    # ASGI entrypoint & middleware
│   │   ├── models.py                  # SQLAlchemy ORM models (30+ tables)
│   │   ├── security.py                # JWT, hashing, field encryption
│   │   ├── tenancy.py                 # Centre-level data isolation
│   │   ├── realtime.py                # Socket.IO event server
│   │   ├── operations.py              # Background job queue
│   │   ├── media_catalog.py           # R2/local media abstraction
│   │   └── 📂 routers/               # API route modules
│   │       ├── auth.py                #   Login, refresh, logout
│   │       ├── users.py               #   Profile, password, photo
│   │       ├── children.py            #   Child CRUD & enrollment
│   │       ├── sessions.py            #   Session scheduling & notes
│   │       ├── assessments.py         #   Clinical assessments
│   │       ├── plans.py               #   Care & treatment plans
│   │       ├── clinical.py            #   Goals, concerns, verifications
│   │       ├── ai_rag.py              #   AI generation & RAG
│   │       ├── admin.py               #   Platform admin operations
│   │       ├── centre.py              #   Centre profile & config
│   │       ├── membership.py          #   Staff & parent invitations
│   │       ├── form_drafts.py         #   Auto-save draft forms
│   │       ├── google.py              #   Google Calendar OAuth
│   │       └── knowledge_jobs.py      #   Document ingestion pipeline
│   ├── 📂 alembic/                    # Database migrations (16 revisions)
│   ├── 📂 scripts/                    # Server start, migrate, admin seed
│   ├── 📂 tools/                      # Dev utilities & deployment scripts
│   ├── 📂 tests/                      # pytest suite (25+ test modules)
│   ├── requirements.txt               # Runtime dependencies
│   └── requirements.lock              # Pinned production versions
│
├── 📂 Frontend/                       # Expo app (deployed to Cloudflare Pages)
│   ├── 📂 app/                        # Screens (Expo Router file-based routing)
│   │   ├── 📂 (auth)/                 #   Login, register, invitation flows
│   │   └── 📂 (app)/                  #   Authenticated app screens (25+ routes)
│   ├── 📂 src/
│   │   ├── 📂 api/                    # Typed API client modules (15 services)
│   │   ├── 📂 auth/                   # Token management & auth context
│   │   ├── 📂 components/             # Shared UI components & design system
│   │   ├── 📂 data/                   # Domain types, repositories, paths
│   │   ├── 📂 hooks/                  # Custom React hooks (useRemote, etc.)
│   │   ├── 📂 lib/                    # Utilities (media, schedule, dataScope)
│   │   ├── 📂 navigation/            # RBAC nav config (tabs, sidebar, routes)
│   │   ├── 📂 services/              # Location, Socket.IO, Speech
│   │   └── 📂 theme/                 # Design tokens & ThemeProvider
│   ├── 📂 capacitor/                  # Android WebView shell
│   ├── 📂 tests/                      # Contract & integration tests
│   ├── 📂 scripts/                    # Static verification & route audits
│   └── package.json
│
├── 📂 docs/archive/                   # Build evidence & migration ledger
├── 📂 .github/workflows/             # CI/CD pipelines
│   └── android-apk.yml               #   Build signed/debug APK
├── render.yaml                        # Render Blueprint (IaC)
└── README.md                          # ← You are here
```

---

## 🚀 Getting Started

### Prerequisites

| Tool | Version | Purpose |
|:---|:---|:---|
| **Python** | 3.13+ | Backend runtime |
| **Node.js** | 22+ | Frontend toolchain |
| **PostgreSQL** | 15+ | Production database |
| **Git** | Latest | Version control |

### Quick Start (SQLite — no external services)

```bash
# 1. Clone the repository
git clone https://github.com/p04pranav/NaiviSense-React.git
cd NaiviSense-React

# 2. Backend setup
cd Backend
python -m venv .venv
.venv/Scripts/activate        # Windows
# source .venv/bin/activate   # macOS/Linux
pip install -r requirements.lock

# 3. Generate development environment
python tools/generate_dev_env.py
# Creates .env with SQLite defaults and demo secrets

# 4. Run database migrations & seed demo accounts
python scripts/migrate.py
python tools/seed_demo_accounts.py

# 5. Start the backend
python tools/start_dev_server.py
# → API running at http://localhost:8000

# 6. Frontend setup (new terminal)
cd ../Frontend
npm install
npx expo start --web
# → App running at http://localhost:8081
```

### Full Setup (PostgreSQL + R2 + Gemini)

```bash
# 1. Start PostgreSQL with pgvector extension
createdb naivisense
psql naivisense -c "CREATE EXTENSION IF NOT EXISTS vector"

# 2. Configure environment
cd Backend
python tools/generate_dev_env.py
# Edit .env:
#   DATABASE_URL=postgresql+psycopg://user:pass@localhost/naivisense
#   REQUIRE_POSTGRES=true
#   MEDIA_STORAGE_BACKEND=r2
#   R2_ACCOUNT_ID=...
#   R2_ACCESS_KEY_ID=...
#   R2_SECRET_ACCESS_KEY=...
#   R2_BUCKET=naivisense-media
#   GEMINI_API_KEY=...

# 3. Run migrations & start
python scripts/migrate.py
python tools/start_dev_server.py

# 4. Frontend with API URL
cd ../Frontend
echo "EXPO_PUBLIC_API_BASE_URL=http://localhost:8000" > .env
npm install && npx expo start --web
```

---

## ☁️ Deployment

### Deployment Architecture

```mermaid
flowchart TB
    subgraph GitHub["📦 GitHub Repository"]
        Code["Source Code"]
    end

    subgraph Render["🟣 Render Platform"]
        direction TB
        Blueprint["render.yaml<br/>Blueprint"]
        WebService["FastAPI Web Service<br/><i>Python 3.13, 1 worker</i>"]
        PG["PostgreSQL Database<br/><i>pgvector extension</i>"]

        Blueprint --> WebService
        Blueprint --> PG
        WebService --> PG
    end

    subgraph Cloudflare["🟠 Cloudflare"]
        direction TB
        CFPages["Pages<br/><i>Static Expo build</i>"]
        CFR2["R2 Bucket<br/><i>Media storage</i>"]
    end

    subgraph Actions["🔵 GitHub Actions"]
        APKBuild["android-apk.yml<br/><i>Build & sign APK</i>"]
    end

    Code -->|"Auto-deploy"| Render
    Code -->|"Auto-deploy"| Cloudflare
    Code -->|"v* tag / manual"| Actions
    WebService <-->|"S3 API"| CFR2

    style GitHub fill:#24292e,stroke:#586069,color:#fff
    style Render fill:#533483,stroke:#7c5caa,color:#fff
    style Cloudflare fill:#f38020,stroke:#faad3f,color:#fff
    style Actions fill:#2088FF,stroke:#58a6ff,color:#fff
```

### Deploy to Render (Backend)

1. **Dashboard** → *New* → *Blueprint* → select this repository
2. Render reads `render.yaml` and provisions:
   - `naivisense-api` web service (Python, free plan)
   - `naivisense-db` PostgreSQL database (free plan)
3. Fill in prompted variables: `PUBLIC_APP_URL`, `ALLOWED_ORIGINS`, R2 credentials, Gemini API key
4. First deploy runs `scripts/render_start.sh` (migrations + server start)

### Deploy to Cloudflare Pages (Frontend)

1. **Pages** → *Create project* → connect GitHub → select this repo
2. Configure build:
   - **Root directory:** `Frontend`
   - **Build command:** `npx expo export --platform web`
   - **Output directory:** `dist`
3. Set environment variable: `EXPO_PUBLIC_API_BASE_URL` = your Render service URL

### Build Android APK

Triggered automatically on `v*` tags or manually from the **Actions** tab.

```bash
# Set repository variables:
NAIVISENSE_APP_URL=https://your-site.pages.dev

# Optional signing secrets (for release APK):
ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD,
ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD
```

---

## 🔌 API Endpoints

### Core API Routes (`/api/v1/`)

```mermaid
flowchart LR
    subgraph Auth["🔐 Auth"]
        A1["POST /auth/login"]
        A2["POST /auth/refresh"]
        A3["POST /auth/logout"]
    end

    subgraph Users["👤 Users"]
        U1["GET /users/me"]
        U2["PATCH /users/me"]
        U3["PUT /users/me/photo"]
    end

    subgraph Children["👶 Children"]
        C1["GET /children"]
        C2["POST /children"]
        C3["GET /children/:id"]
        C4["GET /children/:id/report"]
    end

    subgraph Sessions["📅 Sessions"]
        S1["GET /sessions"]
        S2["POST /sessions"]
        S3["PATCH /sessions/:id"]
        S4["POST /sessions/:id/notes"]
    end

    subgraph Clinical["🏥 Clinical"]
        CL1["GET /assessments"]
        CL2["POST /assessments"]
        CL3["GET /goals"]
        CL4["GET /concerns"]
    end

    subgraph AI["🤖 AI & RAG"]
        AI1["POST /ai/draft"]
        AI2["POST /ai/chat"]
        AI3["POST /knowledge/ingest"]
        AI4["GET /knowledge/search"]
    end

    style Auth fill:#e74c3c,color:#fff
    style Users fill:#3498db,color:#fff
    style Children fill:#2ecc71,color:#fff
    style Sessions fill:#9b59b6,color:#fff
    style Clinical fill:#e67e22,color:#fff
    style AI fill:#1abc9c,color:#fff
```

| Module | Endpoints | Description |
|:---|:---|:---|
| **Auth** | `login`, `refresh`, `logout`, `google/callback` | JWT auth with rotating refresh tokens |
| **Users** | `me`, `photo`, `password` | Profile management |
| **Children** | CRUD, `report`, `enrollment` | Child records with centre tenancy |
| **Sessions** | CRUD, `notes`, `attendance` | Session scheduling & workflow |
| **Assessments** | CRUD, `templates`, `domains` | Standardized clinical evaluations |
| **Plans** | `care-plans`, `diet-plans` | Treatment & diet plan management |
| **Clinical** | `goals`, `concerns`, `verification` | Clinical workflow orchestration |
| **AI/RAG** | `draft`, `chat`, `knowledge/*` | AI generation + vector search |
| **Admin** | `centres`, `invitations` | Platform governance |
| **Centre** | `profile`, `team`, `members` | Centre operations |
| **Membership** | `invitations`, `join-requests` | Staff & parent onboarding |

Health check: `GET /health` · Readiness: `GET /ready`

---

## 🧪 Testing

### Backend Tests

```bash
cd Backend
pip install -r requirements-dev.txt

# Run the full test suite
pytest tests/ -v

# With coverage
pytest tests/ --cov=app --cov-report=term-missing
```

**Test modules cover:** authentication, RBAC authorization, session workflows, child enrollment, assessment creation, AI generation contracts, API schema migration, data scope isolation, and more.

### Frontend Tests

```bash
cd Frontend

# Type checking
npm run typecheck

# Static verification (route contracts, method signatures)
npm run test:static

# API contract tests
npm run test:contracts
```

**Test suites include:** API contracts, child enrollment, assessment authoring, diet workflows, session recovery, navigation shell, design system compliance, data scope isolation, and connectivity scenarios.

---

## ⚙️ Configuration Reference

<details>
<summary><strong>📋 All Environment Variables</strong> (click to expand)</summary>

| Variable | Required | Default | Description |
|:---|:---:|:---|:---|
| `DATABASE_URL` | ✅ | `sqlite:///./naivisense.db` | Database connection string |
| `REQUIRE_POSTGRES` | — | `false` | Reject SQLite in production |
| `JWT_SECRET` | ✅ | — | Access token signing key |
| `JWT_REFRESH_SECRET` | ✅ | — | Refresh token signing key |
| `FIELD_ENCRYPTION_KEY` | ✅ | — | PII field encryption key |
| `PUBLIC_APP_URL` | ✅ | — | Frontend origin (HTTPS) |
| `ALLOWED_ORIGINS` | ✅ | — | CORS allowed origins |
| `MEDIA_STORAGE_BACKEND` | — | `local` | `local` or `r2` |
| `R2_ACCOUNT_ID` | R2 | — | Cloudflare account ID |
| `R2_ACCESS_KEY_ID` | R2 | — | R2 API key ID |
| `R2_SECRET_ACCESS_KEY` | R2 | — | R2 API secret |
| `R2_BUCKET` | R2 | — | R2 bucket name |
| `GEMINI_API_KEY` | AI | — | Google Gemini API key |
| `AI_CLINICAL_TASKS_ENABLED` | — | `true` | Enable AI drafts |
| `API_WORKERS` | — | `1` | Uvicorn worker count |
| `JOBS_ENABLED` | — | `true` | Run background jobs |
| `ENVIRONMENT` | — | `development` | `development`/`staging`/`production` |

</details>

---

## ⚠️ Known Limitations

| Area | Limitation |
|:---|:---|
| **Clinical safety** | No independent clinical-safety or privacy audit has been conducted |
| **Free tier** | Render free-tier service sleeps after ~15 min of inactivity (mitigated with cron ping) |
| **Database** | Render free PostgreSQL expires after 30 days (upgrade before then) |
| **Email** | Not configured — invitations are shared as links by the inviter |
| **Virus scanning** | No ClamAV on free tier — uploads accepted unscanned (size/type checks still apply) |
| **Scaling** | Single-worker deployment; Redis required for multi-worker |
| **iOS** | No iOS build configured (Expo + Capacitor support exists but untested) |

---

## 🔧 Troubleshooting

| Symptom | Fix |
|:---|:---|
| Render deploy fails with `InsufficientPrivilege` | Set `DATABASE_SINGLE_ROLE=true` and redeploy |
| Deploy fails with "must be configured" `ValueError` | A required env variable is missing — error message names it |
| Site loads but login says "cannot reach server" | `EXPO_PUBLIC_API_BASE_URL` is wrong, or service is waking up |
| Blocked by CORS or CSP | `ALLOWED_ORIGINS` must match Pages origin exactly |
| Uploads fail with `SCANNER_NOT_CONFIGURED` | Set `ALLOW_UNSCANNED_UPLOADS=true` |
| `/ready` reports storage unavailable | Check R2 credentials and bucket scope |
| APK shows "You're offline" while online | Wrong `NAIVISENSE_APP_URL` baked into APK |
| Camera photo rejected as too large | Photos must be ≤ 5 MB; lower resolution or choose from gallery |

---

## 🤝 Contributing

1. **Fork** the repository
2. **Create** a feature branch: `git checkout -b feature/amazing-feature`
3. **Commit** with clear messages explaining what changed and why
4. **Run** tests before pushing (see [Testing](#-testing))
5. **Open** a Pull Request

> **Conventions:**
> - One commit per change
> - Do not add co-author or tool-attribution lines
> - Run all checks before pushing

---

<div align="center">

**Built with ❤️ for child therapy centres**

*Making therapy care coordination seamless, intelligent, and secure*

---

<sub>NaiviSense © 2026 · Private Repository</sub>

</div>
