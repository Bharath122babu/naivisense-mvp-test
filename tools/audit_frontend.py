#!/usr/bin/env python3
"""Static Flutter-source checks that do not require a Flutter SDK.

This is intentionally stdlib-only so it can run from the backend virtualenv.
It catches broken active Dart imports, undeclared package imports, and role
routing drift introduced while merging separate frontend/backend archives.
It does not replace `flutter analyze`.
"""
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "naivisense"
LIB = APP / "lib"


def pubspec_packages() -> set[str]:
    declared: set[str] = {"naivisense"}
    section: str | None = None
    for line in (APP / "pubspec.yaml").read_text(encoding='utf-8').splitlines():
        if re.fullmatch(r"(dependencies|dev_dependencies):\s*", line):
            section = line.split(":", 1)[0]
            continue
        if section and line and not line.startswith(" "):
            section = None
        if section:
            match = re.match(r"^  ([A-Za-z0-9_]+):", line)
            if match:
                declared.add(match.group(1))
    return declared


DECLARED = pubspec_packages()
IMPORT = re.compile(r"^\s*(?:import|export|part)\s+['\"]([^'\"]+)['\"]", re.M)
problems: list[str] = []
files = list(LIB.rglob("*.dart"))
test_dir = APP / "test"
if test_dir.exists():
    files.extend(test_dir.rglob("*.dart"))

for file in files:
    text = file.read_text(encoding='utf-8')
    for target in IMPORT.findall(text):
        if target.startswith("dart:"):
            continue
        if target.startswith("package:"):
            package, _, rest = target[len("package:"):].partition("/")
            if package not in DECLARED:
                problems.append(f"undeclared package {package}: {file.relative_to(APP)} -> {target}")
                continue
            if package == "naivisense" and not (LIB / rest).exists():
                problems.append(f"missing package import: {file.relative_to(APP)} -> {target}")
            continue
        if target.startswith(("http:", "https:")):
            continue
        if not (file.parent / target).resolve().exists():
            problems.append(f"missing relative import: {file.relative_to(APP)} -> {target}")

# All server-supported login roles must be routable immediately after login.
role_routes = {
    "center_head": "/center-head",
    "therapist": "/therapist",
    "lead_therapist": "/lead-therapist",
    "parent": "/parent",
    "dietician": "/dietician",
    "clinical_psychologist": "/clinical-psychologist",
}
router_text = (LIB / "core/routing/app_router.dart").read_text(encoding='utf-8')
login_text = (LIB / "features/auth/screens/login_screen.dart").read_text(encoding='utf-8')
for role, route in role_routes.items():
    if f"'{role}' => '{route}'" not in router_text:
        problems.append(f"router missing role mapping: {role} -> {route}")
    if f"case '{role}':" not in login_text or f"context.go('{route}')" not in login_text:
        problems.append(f"login missing role navigation: {role} -> {route}")

if "'admin' => '/admin'" in router_text or "GoRoute(path: '/admin'" in router_text:
    problems.append("unsupported admin role is still active in routing")

print(f"dart_files={len(files)} declared_packages={len(DECLARED)} problems={len(problems)}")
for problem in problems:
    print(problem)
raise SystemExit(1 if problems else 0)
