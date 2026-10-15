from __future__ import annotations

import re
import sys
from pathlib import Path

BACKEND_ROOT = Path(__file__).resolve().parents[1]
if str(BACKEND_ROOT) not in sys.path:
    sys.path.insert(0, str(BACKEND_ROOT))

from app.main import app

VAR = re.compile(r"\$\{[^}]+\}|\$[A-Za-z_]\w*")


def norm(path: str) -> str:
    path = path.split("?", 1)[0]
    path = VAR.sub("{var}", path)
    path = re.sub(r"\{[^}/]+\}", "{var}", path)
    path = re.sub(r"//+", "/", path)
    if path != "/":
        path = path.rstrip("/")
    return path


backend: set[tuple[str, str]] = set()
for path, operations in app.openapi()["paths"].items():
    if not path.startswith("/api/v1"):
        continue
    for method in operations:
        backend.add((method.upper(), norm(path.removeprefix("/api/v1"))))

# Repositories mostly use a field named `_api`; some providers intentionally
# bind `final api = ref.read(apiServiceProvider)`. Audit both forms so the
# integration check cannot silently skip provider-level network calls.
root = Path(__file__).resolve().parents[2] / "naivisense" / "lib"
pattern = re.compile(
    r"(?<![A-Za-z0-9_])(?:_api|api)\."
    r"(get|post|put|patch|delete|postForm)(?:<[^\n(]+>)?"
    r"\s*\(\s*(['\"])(.*?)\2",
    re.S,
)
frontend: list[tuple[str, str, str]] = []
for file in root.rglob("*.dart"):
    txt = file.read_text(errors="ignore")
    for match in pattern.finditer(txt):
        path = match.group(3)
        if not path.startswith("/"):
            continue
        method = "POST" if match.group(1) == "postForm" else match.group(1).upper()
        frontend.append((method, norm(path), str(file.relative_to(root))))

missing = [x for x in frontend if (x[0], x[1]) not in backend]
print(
    f"frontend_calls={len(frontend)} "
    f"unique_frontend_calls={len(set((m, p) for m, p, _ in frontend))} "
    f"backend_api_routes={len(backend)} unmatched={len(missing)}"
)
for method, path, file in missing:
    print(f"MISSING {method:6} {path:70} {file}")
raise SystemExit(1 if missing else 0)
