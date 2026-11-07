# NaiviSense Phase 2: Design System & Visual Polish

**Repository:** `Bharath122babu/naivisense-mvp-test`  
**Branch:** `k`  
**Date:** November 7, 2026  
**Auditor:** Staff Full-Stack Product Engineer & Healthcare UI/UX Architect  
**Benchmark:** NaiviSense Landing Page (`naivisense-landing-page-main`)

---

## 1. Objective & Scope

Upgrade the entire NaiviSense design system, typography, color tokens, and surface materiality to achieve 100% cohesion with the clinical, editorial aesthetic of the NaiviSense Landing Page.

---

## 2. Implemented Design System Specifications

### A. Typography Hierarchy
1. **Bricolage Grotesque**:
   - Used for all page titles, section headers, dialog titles, and clinical KPI callouts.
   - Distinctive humanist sans-serif with negative letter-spacing (-0.3 to -0.8) giving an authoritative clinical yet warm identity.
2. **Inter with `FontFeature.tabularFigures()`**:
   - Used for body text, form labels, data tables, clinical ratings (1–10), and developmental scores (DQ 74).
   - Enforces monospaced numeric widths across all data columns to ensure medical readability.

### B. Theme & Color Tokens

#### Light Mode Palette (Warm Clinical Ivory)
- **Canvas / Background**: `Color(0xFFFAF8F4)` (Warm Clinical Ivory)
- **Surfaces & Cards**: `Color(0xFFFFFFFF)` / `Color(0xFFF3EFEA)` (Elevated Card Alt)
- **Primary Ink**: `Color(0xFF201D19)` (High-legibility primary text)
- **Muted Clinical Slate**: `Color(0xFF63605C)` (Secondary labels and descriptions)
- **Card Border**: `Color(0xFFE5E1D8)`
- **Border Subtle**: `Color(0x12000000)`

#### Semantic Domain Accents
- **Emerald** (`#085041` / Light `#5DCAA5` / Subtle `0x14085041`): Initial Child Registration, Baselines, and Milestone Growth.
- **Indigo** (`#3C3489` / Light `#AFA9EC` / Subtle `0x143C3489`): AI Clinical Intelligence, Correlations, and Developmental EHR.
- **Ocean Blue** (`#0C447C` / Light `#85B7EB` / Subtle `0x140C447C`): Session Documentation, SOAP Notes, and Clinician Scoring.
- **Warm Amber** (`#633806` / Light `#EF9F27` / Subtle `0x14633806`): Sangat Layer (Caregiver Home Routine, Emotional Thermometer).

#### Dark Mode Palette (Deep Slate Navy)
- **Dark Canvas**: `Color(0xFF080F1E)` (Deep Slate Navy)
- **Dark Surface**: `Color(0xFF0F172A)`
- **Dark Card**: `Color(0x0FFFFFFF)` (Translucent elevated surface)
- **Dark Border**: `Color(0x14FFFFFF)` (Subtle 1px border)
- **Dark Text Primary**: `Color(0xFFF8FAFC)`
- **Dark Text Secondary**: `Color(0xFF94A3B8)`

### C. Surface Materiality
- Standard border radii: `AppRadius.sm` (8px for chips/tags), `AppRadius.md` (12px for inputs/buttons), `AppRadius.lg` (16px for cards/modals).
- Standard elevation: 0dp flat with 1px subtle borders (`Color(0x12000000)`) matching modern glassmorphic web standards.

---

## 3. Verification & Quality Gates

- `python tools/audit_frontend.py`: **458 Dart files audited, 0 problems**.
- Declared dependencies: `google_fonts: ^6.1.0` verified.
- Light and Dark ThemeData configured in `AppTheme.light` and `AppTheme.dark`.
