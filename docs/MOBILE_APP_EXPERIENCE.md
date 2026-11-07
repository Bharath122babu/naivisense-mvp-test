# NaiviSense: Native Mobile App Architecture & iOS Design System

**Date:** November 7, 2026  
**Repository:** `naivisense-mvp-test`  
**Branch:** `k`  
**Live Mobile Preview:** [http://localhost:8081](http://localhost:8081)  

---

## 1. Executive Summary & Design Vision

NaiviSense is designed as a **tier-1 pediatric care and multidisciplinary coordination mobile application**, providing a unified clinical experience across parents, therapists, nutritionists, and center heads.

To ensure the highest visual standard, the application adheres to:
1. **iOS Human Interface Guidelines & Material 3 Alignment**:
   - Realistic iPhone 16 Pro chassis with authentic Titanium finish, subtle glass reflections, and physical bezels.
   - Pinned top iOS Dynamic Island with contextual status indicators (Sangat pulse, upcoming session countdown).
   - Bottom navigation bar with 5 iconic mobile tabs and active domain accent indicators.
   - Smooth card elevation, rounded corners (`16px–24px`), and tactile haptic-ready press states.
2. **Typography & Tabular Numerics**:
   - `Bricolage Grotesque` for expressive pediatric headers, metric callouts, and greeting titles.
   - `Inter` with `tabular-nums` for developmental scores (e.g. `DQ 74 → 83`), percentages, and timestamps.
3. **Clinical Domain Color Tokens**:
   - **Canvas**: Warm Ivory `#FAF8F4` (Light) / Slate Navy `#080F1E` (Dark).
   - **Emerald** (`#085041` / `#5DCAA5`): Clinical milestones, developmental trajectory, and nutrition masteries.
   - **Ocean Blue** (`#0C447C` / `#85B7EB`): Clinical therapy sessions, SLP telemetry, and appointment loops.
   - **Warm Amber** (`#633806` / `#EF9F27`): The proprietary **"Sangat Layer™"** caregiver home ecosystem.
   - **Indigo** (`#3C3489` / `#AFA9EC`): Pediatric AI clinical intelligence and causal findings.

---

## 2. Core Mobile Navigation Structure

The mobile experience is organized around 5 primary bottom tabs:

| Tab | Mobile Screen Purpose | Key Features & Interactions |
|---|---|---|
| **1. Today** | Daily Caregiver & Clinician Companion | - Hero Child Card with live DQ progression (`DQ 74 → 83`)<br>- Sangat Pulse™ 1–5 mood slider (Distress → Thriving)<br>- Next therapy session countdown card<br>- Interactive 4-step Sangat home routine checklist<br>- Quick Gut-behavior nutrition alert |
| **2. Care Plan** | 15 Developmental Rubric Domains & Goals | - Active multidisciplinary IEP goals with progress rings<br>- 15 standardized clinical domains (0–4 scale)<br>- In-session telemetry drawer for clinicians (1–10 engagement & regulation sliders)<br>- Milestone victory badge |
| **3. Sangat™** | Caregiver Home Ecosystem | - 7-day Sangat regulation pulse trend graph<br>- Family care hour distribution (Mother 45%, Dadi 35%, Father 20%)<br>- Therapist homework assignments<br>- 30s home practice video submission loop |
| **4. Nutrition** | Pediatric Nutrition & Gut-Brain Axis | - CMPA elimination status (Strict cow's milk protein avoidance)<br>- Texture progression matrix (Puree, Soft solids, Crispy solids)<br>- Daily hydration goal tracker with 1-tap logging |
| **5. AI Copilot** | Cross-Disciplinary Intelligence | - Causal clinical correlation findings (e.g., OT deep pressure + speech therapy synergy)<br>- Real-time pediatric copilot chat for parents & clinicians<br>- Adherence compliance scoring (88% High Adherence) |

---

## 3. Persona & Role Switching in the App

A pill switcher at the top of the mobile screen enables instantaneous role persona switching:
- **Parent / Caregiver**: Focuses on daily routines, Sangat pulse check-ins, homework loop, and progress celebration.
- **Therapist / Clinician**: Provides tactile in-session telemetry recording, SOAP notes draft generation, and homework dispatch.
- **Dietician / Nutritionist**: Focuses on allergen management, texture progression, and gut-behavior correlation.
- **Center Head / Admin**: Highlights centre capacity, multidisciplinary staff allocation, and child enrollment.

---

## 4. Multi-Device Viewport Options

The application preview supports seamless switching between:
- 📱 **Mobile App (iOS)**: Centered iPhone 16 Pro chassis with Dynamic Island (Default).
- 📟 **iPad Tablet**: Expanded layout designed for in-clinic therapist tablets.
- 💻 **Clinical Workstation**: Multi-column desktop workstation for clinical administrators and coordinators.
