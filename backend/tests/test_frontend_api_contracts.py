"""Compare the shipped Dart API calls with FastAPI's registered methods."""
from pathlib import Path
import re
import subprocess
import sys

from app.main import app


def test_ci_route_audit_handles_dotted_dart_interpolation():
    script = Path(__file__).resolve().parents[1] / 'scripts/audit_routes.py'
    result = subprocess.run([sys.executable, str(script)], capture_output=True, text=True, timeout=30)
    assert result.returncode == 0, result.stdout + result.stderr
    assert 'unmatched=0' in result.stdout


def test_ci_schema_audit_covers_incremental_column_helpers():
    script = Path(__file__).resolve().parents[1] / 'scripts/audit_schema.py'
    result = subprocess.run([sys.executable, str(script)], capture_output=True, text=True, timeout=30)
    assert result.returncode == 0, result.stdout + result.stderr
    assert 'schema_audit=ok' in result.stdout


def test_frontend_literal_api_calls_have_registered_backend_methods():
    root = Path(__file__).resolve().parents[2]
    operations = [(method.upper(), path) for path, methods in app.openapi()['paths'].items()
                  for method in methods if method in {'get', 'post', 'put', 'patch', 'delete'}]
    calls = []
    # Ignore comments before extracting literal endpoints; dynamic path-only calls
    # are verified by the runtime HTTP suite rather than guessed here.
    pattern = re.compile(r'\.(get|post|postForm|put|patch|delete)(?:<[^()\n;]+>)?\s*\(\s*([\'"])(/[^\'"\n]*)\2')
    missing = []
    query_problems = []
    query_calls = 0
    for file in (root / 'naivisense/lib').rglob('*.dart'):
        source = re.sub(r'//[^\n]*', '', file.read_text(encoding='utf-8'))
        source = re.sub(r'\$\{[^}]+\}', '*', source)
        for call in pattern.finditer(source):
            method, _, path = call.groups()
            if file.name == 'api_service.dart': continue  # Internal transport wrappers.
            method = 'POST' if method == 'postForm' else method.upper()
            path = re.sub(r'\$\{[^}]+\}|\$[A-Za-z_]\w*', '*', path)
            frontend_parts = path.strip('/').split('/')
            matching = []
            for backend_method, backend_path in operations:
                parts = backend_path.removeprefix('/api/v1').strip('/').split('/')
                if backend_method == method and len(parts) == len(frontend_parts) and all(
                    a == b or a == '*' or b.startswith('{') for a, b in zip(frontend_parts, parts)
                ): matching.append(backend_path)
            calls.append((str(file.relative_to(root)), method, path, matching))
            if not matching: missing.append(calls[-1][:3])
            # Check literal query maps as well as endpoint spelling. Variable
            # query maps and outgoing bodies remain covered by runtime tests.
            start = source.index('(', call.start())
            depth = 0; quote = None; escaped = False; end = start
            for end in range(start, len(source)):
                char = source[end]
                if quote:
                    if escaped: escaped = False
                    elif char == '\\': escaped = True
                    elif char == quote: quote = None
                elif char in {'"', "'"}: quote = char
                elif char == '(': depth += 1
                elif char == ')':
                    depth -= 1
                    if not depth: break
            params = re.search(r'params:\s*\{([^}]+)\}', source[start:end])
            if params and matching:
                query_calls += 1
                keys = re.findall(r'[\'"]([A-Za-z_]\w*)[\'"]\s*:', params[1])
                allowed = {p['name'] for route in matching
                           for p in app.openapi()['paths'][route][method.lower()].get('parameters', [])
                           if p['in'] == 'query'}
                query_problems.extend((str(file.relative_to(root)), path, key)
                                      for key in keys if key not in allowed)
    assert len(calls) > 100, f'Extraction unexpectedly incomplete: {len(calls)}'
    assert not missing, missing
    assert not query_problems, query_problems
    print(f'Checked {len(calls)} literal Dart requests and {query_calls} literal query maps against {len(operations)} registered API methods')
