"""FastAPI + React Native contract guardrails, with no Flutter dependency."""
from pathlib import Path
import json
import re
import subprocess
import os

from app.main import app

ROOT = Path(__file__).resolve().parents[2]

def test_auth_endpoints_registered_for_mobile_bearer_flow():
    paths = app.openapi()["paths"]
    for route,method in [('/api/v1/auth/login','post'),('/api/v1/auth/refresh','post'),
                         ('/api/v1/auth/logout','post'),('/api/v1/auth/me','get'),
                         ('/api/v1/children','get')]:
        assert method in paths.get(route, {}), (route,method)

def test_native_client_uses_configurable_api_base_without_hardcoded_production_host():
    source=(ROOT/'expo/src/api/session.ts').read_text(encoding='utf-8')
    assert 'EXPO_PUBLIC_API_BASE_URL' in source
    assert 'requireHttps: !__DEV__' in source
    assert 'https://unconfigured.invalid/api/v1' in source

def test_method_audit_has_no_confirmed_endpoint_mismatches():
    audit=ROOT/'migration/verify_method_contracts.cjs'
    # Execute using Node where available. No network and no application changes.
    completed=subprocess.run(['node',str(audit)],cwd=ROOT/'expo',text=True,capture_output=True,
                             env=dict(os.environ))
    if completed.returncode!=0:
        raise AssertionError(completed.stdout+completed.stderr)
    result=json.loads((ROOT/'migration/method-contracts.json').read_text(encoding='utf-8'))
    assert result['checked'] >= 100
    assert result['missing'] == []
