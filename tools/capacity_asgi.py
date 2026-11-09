"""Isolated CI application with a delayed AI provider, never a deployment entrypoint."""
import os
import time
from sqlalchemy.engine import make_url


def require_disposable():
    url = make_url(os.environ.get('DATABASE_URL', ''))
    if (os.environ.get('CI') != 'true' or
            os.environ.get('NAIVISENSE_CAPACITY_TEST') != 'true' or
            url.get_backend_name() != 'postgresql' or
            url.database != 'naivisense_capacity_test' or
            url.host not in {'localhost', '127.0.0.1'} or
            os.environ.get('GEMINI_API_KEY') or
            os.environ.get('DEEPSEEK_API_KEY') or os.environ.get('MIMO_API_KEY') or
            os.environ.get('RECOVERY_SMTP_PASSWORD') or
            os.environ.get('GOOGLE_CLIENT_SECRET')):
        raise RuntimeError('Capacity stub requires isolated credential-free CI PostgreSQL')


require_disposable()
from app.routers import ai_rag
from app.services.ai_limits import provider_slot


class DelayedProvider:
    provider = 'capacity-simulation'
    model = 'capacity-simulation-not-gemini'
    usage = {}

    def generate_text(self, *_args, **_kwargs):
        with provider_slot():
            time.sleep(1)
            return 'Synthetic capacity response; no clinical recommendation.'


ai_rag.GeminiClient = DelayedProvider
from app.main import asgi_app  # noqa: E402,F401
