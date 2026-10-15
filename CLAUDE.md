# NaiviSense Claude Code Guide

## Project Principles

The project may undergo significant UI/UX redesign, but existing functionality must be preserved.

- The approved design is the source of truth for visual appearance and UX.
- The existing application is the source of truth for functionality and behavior.
- Prefer the smallest change that fully satisfies the task.
- Do not make unrelated changes.
- Do not overwrite, revert, or discard existing user changes unless explicitly instructed.

---

## Session Start

Before starting work:

1. Run `git status --short` and preserve all unrelated and pre-existing changes.
2. Inspect the files directly relevant to the current task.
3. Read `tasks/lessons.md` if it exists and contains lessons relevant to the task.
4. Read `PROJECT_OVERVIEW.md` only when project-level architectural context is needed.
5. Read the README for the subsystem being changed when relevant.
6. Do not read large parts of the codebase unless required.

Prefer targeted investigation over broad repository exploration.

---

## Context and Token Efficiency

Use context efficiently.

- Inspect only files directly relevant to the task before expanding the investigation.
- For small or localized bugs, inspect the affected file and its direct callers/dependencies.
- Do not scan the entire repository unless architectural understanding is required.
- Do not repeatedly read unchanged documentation during the same task.
- Do not repeat rules already present in this `CLAUDE.md`.
- Keep plans proportional to task complexity.
- Avoid unnecessary explanations, duplicated investigation, and broad formatting churn.
- Prefer concise summaries after inspection.
- Do not investigate pre-existing unrelated warnings or errors unless requested.
- After completing a major unrelated task, recommend starting a fresh session or using `/clear` when appropriate.

---

## Planning and Task Tracking

Treat work as non-trivial when it involves:

- Three or more meaningful implementation steps
- Multiple modules
- Architectural decisions
- Significant UI redesign
- Changes with meaningful regression risk

For non-trivial work:

1. Enter plan mode.
2. Inspect the relevant implementation.
3. Provide a concise, decision-complete implementation plan.
4. List files expected to be modified, created, or deleted.
5. Identify risks and affected functionality.
6. Wait for user approval before implementation when interaction mode permits.

Use `tasks/todo.md` only when:

- The task is large or long-running
- The task spans multiple modules
- Work will continue across sessions
- Persistent task tracking provides clear value
- The user explicitly requests task tracking

When using `tasks/todo.md`:

- Keep it concise.
- Include the objective, implementation steps, verification commands, and acceptance criteria.
- Keep only one checklist item in progress.
- Mark work complete only after verification.
- Replace completed task details when starting a new task unless history is useful.

If assumptions fail, requirements change, or verification exposes a design problem:

- Stop implementation.
- Reassess the task.
- Update the plan before continuing.

---

## Delegation

Use subagents only when they materially reduce ambiguity or protect the main context.

Do not use subagents for simple or localized tasks.

Possible uses:

- `codebase-explorer` for focused read-only architecture or dependency tracing
- `debugger` for evidence-driven diagnosis of complex errors or regressions
- `code-reviewer` for independent review after significant or risky changes

Delegation rules:

- Give each subagent one focused objective.
- Give each subagent only the minimum required context.
- Avoid duplicating investigation already completed by the main session.
- Do not delegate simple file inspections.
- Subagents analyze and report.
- The primary session owns final edits, integration decisions, and verification.

---

## Implementation Standards

- Find and fix the root cause.
- Do not hide failures with temporary workarounds.
- Prefer the smallest change that fully solves the problem.
- Follow existing project patterns when they are appropriate.
- Avoid unrelated refactors.
- Avoid new abstractions without a concrete benefit.
- Avoid broad formatting churn.
- Do not remove functionality to make a UI implementation easier.
- Do not use arbitrary fixed dimensions when a responsive layout solution is more appropriate.
- Before finalizing a non-trivial change, ask whether the solution can be simpler or clearer.
- Rework unnecessarily brittle or complex solutions.

Never:

- Overwrite user changes
- Revert unrelated changes
- Discard existing functionality
- Expose credentials
- Expose `.env` contents
- Expose tokens
- Expose local-only Claude settings

---

# Flutter UI Redesign Rules

When implementing UI redesigns:

- Treat the approved design as the source of truth for visual appearance.
- Treat the existing Flutter application as the source of truth for functionality.
- Major UI/UX changes are allowed.
- Existing functionality must remain intact.

You may modify:

- Screens
- Pages
- Widgets
- UI components
- Layouts
- Styling
- Themes when explicitly required
- Parent-specific or feature-specific UI helpers
- Responsive UI code
- UI-related assets
- Imports related to UI changes

You may:

- Modify existing UI files.
- Modify directly related UI components.
- Create new reusable UI components when useful.
- Remove obsolete UI-only components after confirming they are unused.
- Refactor UI code to support the approved design.
- Add or remove UI-related imports.

Before creating a new component:

- Inspect existing reusable components.
- Reuse existing components where appropriate.
- Do not create abstractions that add unnecessary complexity.

Before deleting a file:

- Verify that it is not used elsewhere.
- Do not delete shared components still used by other features.
- Do not delete functionality-related files.

---

## Responsive Design

All UI redesigns should support:

1. Mobile
2. Tablet
3. Desktop

Rules:

- Use the approved mobile design as the visual foundation when desktop/tablet designs are not explicitly provided.
- Do not simply stretch mobile layouts on larger screens.
- Adapt layouts intelligently for available space.
- Use appropriate max-width constraints.
- Use centered content where appropriate.
- Adjust spacing and component sizing for larger screens.
- Reorganize layouts when necessary while preserving functionality.
- Avoid hardcoded dimensions that only work on one screen size.
- Reuse the project's existing responsive utilities and patterns where possible.
- Do not introduce new responsive systems when an existing project utility already solves the problem.

---

## Functionality Protection

Do not unnecessarily modify:

- Business logic
- Authentication behavior
- API calls
- API endpoints
- Request/response structures
- Providers
- State-management behavior
- Repositories
- Services
- Models
- Validation logic
- Data processing
- WebSocket behavior
- Existing user actions
- Existing navigation behavior

If a UI implementation requires modifying a non-UI file:

1. Identify the exact file.
2. Explain why the change is necessary.
3. Explain what behavior could be affected.
4. Propose the smallest possible change.
5. Request confirmation before making the change when interaction mode permits.

Do not rewrite functionality simply because the UI is changing.

---

## Backend Protection

The backend must not be modified during Flutter UI redesign tasks unless the user explicitly requests a backend change.

Do not modify:

- Backend source code
- API implementations
- Database logic
- Server logic
- Backend routes
- Backend authentication
- Backend WebSocket logic

When investigating a backend error:

- Focus on the exact failing endpoint or function.
- Inspect the stack trace and relevant code first.
- Find the root cause.
- Avoid unrelated backend refactors.
- Preserve the existing API contract unless explicitly instructed otherwise.

---

## Protected Files

Do not modify these files without a clear reason:

- `main.dart`
- App router or routing configuration
- Authentication providers
- API services
- Repositories
- Models
- Shared global configuration

These files may be inspected to understand the application.

Before modifying protected files:

1. Explain why the change is required.
2. Identify the exact intended change.
3. Explain potential impact.
4. Ask for approval when interaction mode permits.

Existing navigation behavior and routes should remain unchanged unless explicitly requested.

---

## Verification

Never claim completion without appropriate evidence.

Start with focused verification and expand the scope based on the change's blast radius.

For Flutter changes in `naivisense/`:

```bash
flutter analyze
flutter test