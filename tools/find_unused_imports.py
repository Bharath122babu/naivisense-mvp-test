import re
from pathlib import Path

lib = Path("naivisense/lib")
files = list(lib.rglob("*.dart"))

unused_candidates = []

for f in files:
    content = f.read_text(encoding="utf-8", errors="ignore")
    lines = content.splitlines()
    import_lines = [(i, l) for i, l in enumerate(lines) if l.strip().startswith("import ")]
    
    for idx, imp in import_lines:
        m = re.search(r"import\s+['\"]([^'\"]+)['\"](?:\s+as\s+(\w+))?;", imp)
        if not m:
            continue
        path_str = m.group(1)
        as_prefix = m.group(2)
        body = "\n".join([l for j, l in enumerate(lines) if j != idx and not l.strip().startswith("import ")])
        if as_prefix:
            prefix_pattern = r"\b" + as_prefix + r"\."
            if not re.search(prefix_pattern, body):
                unused_candidates.append((f, idx + 1, imp, f"unused prefix {as_prefix}"))
        elif path_str.startswith("package:flutter/") or path_str.startswith("dart:"):
            # If dart:async and async/await/Future/Stream in body, it's used
            if path_str == "dart:async":
                if not any(k in body for k in ["Completer", "StreamSubscription", "Timer", "FutureOr", "StreamController"]):
                    unused_candidates.append((f, idx + 1, imp, "dart:async not needed"))
            elif path_str == "dart:math":
                if "math." not in body and not any(k in body for k in ["min(", "max(", "pi", "sqrt(", "sin(", "cos(", "Random("]):
                    unused_candidates.append((f, idx + 1, imp, "dart:math not needed"))
        else:
            stem = Path(path_str.split("/")[-1]).stem
            parts = stem.split("_")
            camel = "".join(p.capitalize() for p in parts)
            # check if exported symbols might be in that file
            target_file = None
            if path_str.startswith("package:naivisense/"):
                target_file = lib / path_str[len("package:naivisense/"):]
            elif not path_str.startswith("package:"):
                target_file = (f.parent / path_str).resolve()
            
            if target_file and target_file.exists():
                target_text = target_file.read_text(encoding="utf-8", errors="ignore")
                # find top-level declarations
                decls = re.findall(r"(?:class|enum|mixin|typedef|extension)\s+([A-Za-z0-9_]+)", target_text)
                decls += re.findall(r"(?:final|const|var)\s+([a-zA-Z0-9_]+Provider)\b", target_text)
                decls += re.findall(r"([a-zA-Z0-9_]+Provider)\s*=", target_text)
                if decls:
                    used = any(re.search(r"\b" + re.escape(d) + r"\b", body) for d in decls)
                    if not used:
                        unused_candidates.append((f, idx + 1, imp, f"none of {decls[:3]} used"))
                elif camel not in body and stem not in body:
                    unused_candidates.append((f, idx + 1, imp, f"stem {stem} not in body"))

print(f"Possible unused imports: {len(unused_candidates)}")
for f, l, imp, reason in unused_candidates:
    print(f"  {f.relative_to(lib)}:{l}: {imp.strip()} ({reason})")
