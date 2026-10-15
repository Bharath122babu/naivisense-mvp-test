"""Public demos must retain approval, cookie and origin protections."""
from dataclasses import replace
import pytest
from app.config import Settings


def demo_settings():
    return Settings(environment='testing', public_test_mode=True,
                    public_app_url='https://test.example.com', allowed_origins='https://test.example.com',
                    jwt_access_secret='a'*48, jwt_refresh_secret='b'*48,
                    google_oauth_state_secret='c'*48, field_encryption_key='d'*48)


@pytest.mark.parametrize('changes', [
    {'environment': 'development'}, {'public_app_url': 'http://test.example.com'},
    {'allowed_origins': '*'}, {'jwt_access_secret': 'dev-change-me'},
    {'jwt_refresh_secret': 'a'*48}, {'tunnel_mode': True}, {'api_workers': 2},
])
def test_public_demo_rejects_unsafe_settings(changes):
    with pytest.raises(RuntimeError):
        replace(demo_settings(), **changes).validate_public_test()


def test_public_demo_is_separate_from_production_validation():
    settings = demo_settings()
    settings.validate_public_test()
    assert settings.secure_http and not settings.production_like
    with pytest.raises(RuntimeError):
        replace(settings, environment='production', public_test_mode=False).validate_production()


def test_public_demo_blocks_legacy_approval_bypass(client, monkeypatch):
    from app.routers import users
    monkeypatch.setattr(users, 'get_settings', demo_settings)
    response = client.post('/api/v1/users/center-heads', json={})
    assert response.status_code == 403


def test_public_demo_web_session_uses_secure_cookies(monkeypatch):
    from starlette.responses import Response
    from starlette.requests import Request
    from app.routers import auth
    from app import models
    monkeypatch.setattr(auth, 'settings', demo_settings())
    response = Response()
    request = Request({'type': 'http', 'headers': [(b'x-naivisense-client', b'web')]})
    auth._auth_response(models.User(name='Test owner', role='platform_admin'),
                        {'accessToken': 'access', 'refreshToken': 'refresh'}, request, response)
    assert all('Secure' in value and 'HttpOnly' in value for value in response.headers.getlist('set-cookie'))


@pytest.mark.parametrize('missing', ['signing_secrets', 'owner_password'])
def test_cloud_demo_checks_required_secrets_before_opening_database(monkeypatch, tmp_path, missing):
    from scripts.serve_team_test import prepare
    monkeypatch.setenv('RENDER_EXTERNAL_URL', 'https://test.onrender.com')
    keys = ('JWT_ACCESS_SECRET', 'JWT_REFRESH_SECRET', 'GOOGLE_OAUTH_STATE_SECRET', 'FIELD_ENCRYPTION_KEY')
    for i, key in enumerate(keys):
        if missing == 'signing_secrets':
            monkeypatch.delenv(key, raising=False)
        else:
            monkeypatch.setenv(key, chr(97+i)*48)
    monkeypatch.delenv('TEAM_TEST_ADMIN_PASSWORD', raising=False)
    with pytest.raises(RuntimeError, match='Cloud demo requires|TEAM_TEST_ADMIN_PASSWORD'):
        prepare('https://test.onrender.com', tmp_path)
    assert not list(tmp_path.iterdir())
