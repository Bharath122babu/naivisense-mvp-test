from __future__ import annotations
import os
from dataclasses import dataclass, field
from functools import lru_cache

SUPPORTED_MEDIA_BACKENDS = frozenset({'local', 'vercel_blob'})

def _bool(name: str, default: bool=False) -> bool:
    return os.getenv(name, str(default)).strip().lower() in {"1","true","yes","on"}


def _database_url() -> str:
    value = os.getenv('DATABASE_URL', 'sqlite:///./naivisense.db').strip()
    # Managed providers supply the standard scheme. The locked runtime uses
    # psycopg 3; SQLAlchemy's bare postgresql scheme otherwise loads psycopg2.
    for prefix in ('postgresql://', 'postgres://'):
        if value.startswith(prefix):
            return 'postgresql+psycopg://' + value[len(prefix):]
    return value

@dataclass(frozen=True)
class Settings:
    release_commit: str = field(default_factory=lambda: os.getenv('RELEASE_COMMIT',''))
    app_name: str = field(default_factory=lambda: os.getenv("APP_NAME", "NaiviSense API"))
    environment: str = field(default_factory=lambda: os.getenv("ENVIRONMENT", "development"))
    public_test_mode: bool = field(default_factory=lambda: _bool("PUBLIC_TEST_MODE", False))
    api_prefix: str = "/api/v1"
    database_url: str = field(default_factory=lambda: _database_url())
    require_postgres: bool = field(default_factory=lambda: _bool('REQUIRE_POSTGRES', False))
    require_managed_data: bool = field(default_factory=lambda: _bool('REQUIRE_MANAGED_DATA', False))
    database_pool_size: int = field(default_factory=lambda: int(os.getenv('DATABASE_POOL_SIZE', '8')))
    database_max_overflow: int = field(default_factory=lambda: int(os.getenv('DATABASE_MAX_OVERFLOW', '2')))
    database_pool_timeout: float = field(default_factory=lambda: float(os.getenv('DATABASE_POOL_TIMEOUT', '2')))
    database_connection_budget: int = field(default_factory=lambda: int(os.getenv('DATABASE_CONNECTION_BUDGET', '32')))
    database_admin_reserve: int = field(default_factory=lambda: int(os.getenv('DATABASE_ADMIN_RESERVE', '2')))
    api_replicas: int = field(default_factory=lambda: int(os.getenv('API_REPLICAS', '1')))
    database_statement_timeout_ms: int = field(default_factory=lambda: int(os.getenv('DATABASE_STATEMENT_TIMEOUT_MS', '15000')))
    database_lock_timeout_ms: int = field(default_factory=lambda: int(os.getenv('DATABASE_LOCK_TIMEOUT_MS', '2000')))
    # Enable only after all AI/Calendar/mail transaction phases are separated.
    database_idle_timeout_ms: int = field(default_factory=lambda: int(os.getenv('DATABASE_IDLE_TIMEOUT_MS', '0')))
    api_active_requests: int = field(default_factory=lambda: int(os.getenv('API_ACTIVE_REQUESTS', '32')))
    api_write_reserve: int = field(default_factory=lambda: int(os.getenv('API_WRITE_RESERVE', '8')))
    jwt_access_secret: str = field(default_factory=lambda: os.getenv("JWT_ACCESS_SECRET", "dev-access-change-me-please-use-32bytes"))
    jwt_refresh_secret: str = field(default_factory=lambda: os.getenv("JWT_REFRESH_SECRET", "dev-refresh-change-me-please-use-32bytes"))
    jwt_issuer: str = field(default_factory=lambda: os.getenv("JWT_ISSUER", "naivisense"))
    jwt_audience: str = field(default_factory=lambda: os.getenv("JWT_AUDIENCE", "naivisense-app"))
    access_ttl_minutes: int = field(default_factory=lambda: int(os.getenv("ACCESS_TTL_MINUTES", "30")))
    refresh_ttl_days: int = field(default_factory=lambda: int(os.getenv("REFRESH_TTL_DAYS", "30")))
    field_encryption_key: str = field(default_factory=lambda: os.getenv("FIELD_ENCRYPTION_KEY", ""))
    allowed_origins: str = field(default_factory=lambda: os.getenv("ALLOWED_ORIGINS", "http://localhost:3000,http://localhost:8080"))
    max_request_bytes: int = field(default_factory=lambda: int(os.getenv("MAX_REQUEST_BYTES", str(160*1024*1024))))
    rate_limit_per_minute: int = field(default_factory=lambda: int(os.getenv("RATE_LIMIT_PER_MINUTE", "180")))
    user_rate_limit_per_minute: int = field(default_factory=lambda: int(os.getenv("USER_RATE_LIMIT_PER_MINUTE", "600")))
    socket_connect_ip_per_minute: int = field(default_factory=lambda: int(os.getenv("SOCKET_CONNECT_IP_PER_MINUTE", "600")))
    upload_concurrency: int = field(default_factory=lambda: int(os.getenv("UPLOAD_CONCURRENCY", "16")))
    auth_rate_limit_per_minute: int = field(default_factory=lambda: int(os.getenv("AUTH_RATE_LIMIT_PER_MINUTE", "60")))
    upload_dir: str = field(default_factory=lambda: os.getenv("UPLOAD_DIR", "./uploads"))
    clamav_host: str = field(default_factory=lambda: os.getenv('CLAMAV_HOST',''))
    clamav_port: int = field(default_factory=lambda: int(os.getenv('CLAMAV_PORT','3310')))
    media_cache_max_bytes: int = field(default_factory=lambda: int(os.getenv("MEDIA_CACHE_MAX_BYTES",str(1024*1024*1024))))
    media_cache_max_age_seconds: int = field(default_factory=lambda: int(os.getenv("MEDIA_CACHE_MAX_AGE_SECONDS","86400")))
    media_storage_backend: str = field(default_factory=lambda: os.getenv('MEDIA_STORAGE_BACKEND', 'local'))
    blob_store_id: str = field(default_factory=lambda: os.getenv('BLOB_STORE_ID', ''))
    blob_read_write_token: str = field(default_factory=lambda: os.getenv('BLOB_READ_WRITE_TOKEN', ''))
    blob_media_prefix: str = field(default_factory=lambda: os.getenv('BLOB_MEDIA_PREFIX', 'naivisense/media'))
    upload_max_bytes: int = field(default_factory=lambda: int(os.getenv("UPLOAD_MAX_BYTES", str(25*1024*1024))))
    video_upload_max_bytes: int = field(default_factory=lambda: int(os.getenv("VIDEO_UPLOAD_MAX_BYTES", str(150*1024*1024))))
    gemini_api_key: str = field(default_factory=lambda: os.getenv("GEMINI_API_KEY", ""))
    ai_generation_provider: str = field(default_factory=lambda: os.getenv('AI_GENERATION_PROVIDER','gemini').strip().lower())
    ai_clinical_tasks_enabled: bool = field(default_factory=lambda: _bool('AI_CLINICAL_TASKS_ENABLED',False))
    ai_reference_processing_enabled: bool = field(default_factory=lambda: _bool('AI_REFERENCE_PROCESSING_ENABLED',False))
    ai_approved_providers: str = field(default_factory=lambda: os.getenv('AI_APPROVED_PROVIDERS','gemini'))
    deepseek_api_key: str = field(default_factory=lambda: os.getenv('DEEPSEEK_API_KEY',''))
    deepseek_model: str = field(default_factory=lambda: os.getenv('DEEPSEEK_MODEL',''))
    mimo_api_key: str = field(default_factory=lambda: os.getenv('MIMO_API_KEY',''))
    mimo_model: str = field(default_factory=lambda: os.getenv('MIMO_MODEL',''))
    ai_user_per_minute: int = field(default_factory=lambda: int(os.getenv('AI_USER_PER_MINUTE','10')))
    ai_centre_per_minute: int = field(default_factory=lambda: int(os.getenv('AI_CENTRE_PER_MINUTE','40')))
    ai_centre_per_day: int = field(default_factory=lambda: int(os.getenv('AI_CENTRE_PER_DAY','500')))
    ai_provider_concurrency: int = field(default_factory=lambda: int(os.getenv('AI_PROVIDER_CONCURRENCY','2')))
    gemini_model: str = field(default_factory=lambda: os.getenv("GEMINI_MODEL", "gemini-3.5-flash-lite"))
    gemini_embedding_model: str = field(default_factory=lambda: os.getenv("GEMINI_EMBEDDING_MODEL", "gemini-embedding-2"))
    gemini_embedding_dimensions: int = field(default_factory=lambda: int(os.getenv("GEMINI_EMBEDDING_DIMENSIONS", "768")))
    google_client_id: str = field(default_factory=lambda: os.getenv("GOOGLE_CLIENT_ID", ""))
    google_client_secret: str = field(default_factory=lambda: os.getenv("GOOGLE_CLIENT_SECRET", ""))
    google_redirect_uri: str = field(default_factory=lambda: os.getenv("GOOGLE_REDIRECT_URI", "http://localhost:8000/api/v1/google/callback"))
    google_oauth_state_secret: str = field(default_factory=lambda: os.getenv("GOOGLE_OAUTH_STATE_SECRET", "dev-google-state-change-me-use-32bytes"))
    trust_proxy: bool = field(default_factory=lambda: _bool("TRUST_PROXY", False))
    auto_create_schema: bool = field(default_factory=lambda: _bool("AUTO_CREATE_SCHEMA", True))
    serve_frontend: bool = field(default_factory=lambda: _bool("SERVE_FRONTEND", False))
    frontend_dist: str = field(default_factory=lambda: os.getenv("FRONTEND_DIST", ""))
    tunnel_mode: bool = field(default_factory=lambda: _bool("TUNNEL_MODE", False))
    public_app_url: str = field(default_factory=lambda: os.getenv("PUBLIC_APP_URL", ""))
    redis_url: str = field(default_factory=lambda: os.getenv("REDIS_URL", ""))
    api_workers: int = field(default_factory=lambda: int(os.getenv("API_WORKERS", "1")))
    jobs_enabled: bool = field(default_factory=lambda: _bool("JOBS_ENABLED", True))
    auto_schedule_recurring_sessions: bool = field(default_factory=lambda: _bool('AUTO_SCHEDULE_RECURRING_SESSIONS', True))
    require_explicit_availability: bool = field(default_factory=lambda: _bool('REQUIRE_EXPLICIT_AVAILABILITY', True))
    require_edit_versions: bool = field(default_factory=lambda: _bool('REQUIRE_EDIT_VERSIONS',False))
    recovery_smtp_host: str = field(default_factory=lambda: os.getenv("RECOVERY_SMTP_HOST", ""))
    recovery_smtp_port: int = field(default_factory=lambda: int(os.getenv("RECOVERY_SMTP_PORT", "587")))
    recovery_smtp_user: str = field(default_factory=lambda: os.getenv("RECOVERY_SMTP_USER", ""))
    recovery_smtp_password: str = field(default_factory=lambda: os.getenv("RECOVERY_SMTP_PASSWORD", ""))
    recovery_smtp_from: str = field(default_factory=lambda: os.getenv("RECOVERY_SMTP_FROM", ""))
    recovery_smtp_ssl: bool = field(default_factory=lambda: _bool("RECOVERY_SMTP_SSL", False))

    @property
    def production_like(self) -> bool:
        return self.environment.strip().lower() in {'production','staging'}

    def validate_database_budget(self) -> None:
        if min(self.media_cache_max_bytes,self.media_cache_max_age_seconds)<=0:raise ValueError("Media cache limits must be positive")
        if min(self.database_pool_size, self.database_pool_timeout, self.database_connection_budget,
               self.api_replicas, self.database_statement_timeout_ms, self.database_lock_timeout_ms,
               self.api_active_requests) <= 0 or min(self.database_max_overflow, self.database_admin_reserve,self.api_write_reserve,self.database_idle_timeout_ms) < 0:
            raise RuntimeError('Database pool/timeouts/budgets must be bounded positive values')
        # Job work uses this same bounded pool. Reserve outside it for operator,
        # migration and monitoring connections, across all replicas/workers.
        total = self.api_workers * self.api_replicas * (self.database_pool_size + self.database_max_overflow)
        if total + self.database_admin_reserve > self.database_connection_budget:
            raise RuntimeError('Database pools across workers/replicas exceed DATABASE_CONNECTION_BUDGET')

    @property
    def secure_http(self) -> bool:
        return self.production_like or self.public_test_mode

    def validate_database_backend(self) -> None:
        if self.require_postgres or self.require_managed_data:
            if not self.database_url.startswith('postgresql+psycopg://') or self.auto_create_schema:
                raise RuntimeError('Explicit database requirements need migrated PostgreSQL; SQLite fallback and schema auto-creation are disabled')
        if self.require_managed_data and not self.redis_url.startswith(('redis://','rediss://')):
            raise RuntimeError('Managed data requires an explicit Redis connection')

    def validate_public_test(self) -> None:
        """Protect a disposable HTTPS demo without relaxing production rules."""
        if not self.public_test_mode:
            return
        if self.environment.strip().lower() != 'testing':
            raise RuntimeError('PUBLIC_TEST_MODE requires ENVIRONMENT=testing')
        from urllib.parse import urlsplit
        origin = urlsplit(self.public_app_url)
        if (origin.scheme != 'https' or not origin.netloc or origin.username or
                origin.path not in {'', '/'} or origin.query or origin.fragment):
            raise RuntimeError('Public tests require an HTTPS PUBLIC_APP_URL origin')
        if (not self.origins or '*' in self.origins or
                any(not x.startswith('https://') for x in self.origins) or
                self.public_app_url.rstrip('/') not in self.origins):
            raise RuntimeError('Public tests require explicit HTTPS ALLOWED_ORIGINS including PUBLIC_APP_URL')
        values = (self.jwt_access_secret, self.jwt_refresh_secret,
                  self.google_oauth_state_secret, self.field_encryption_key)
        if any(len(x) < 32 or 'change-me' in x.lower() or x.lower().startswith('dev-') for x in values) or len(set(values)) != 4:
            raise RuntimeError('Public tests require four different random signing/encryption secrets')
        if self.tunnel_mode or self.api_workers != 1:
            raise RuntimeError('Public tests require explicit origins and one API worker')
        if self.require_postgres or self.require_managed_data:
            if not self.database_url.startswith('postgresql+psycopg://') or self.auto_create_schema:
                raise RuntimeError('Managed tests require migrated PostgreSQL; SQLite fallback and schema auto-creation are disabled')
        if self.require_managed_data:
            if not self.redis_url.startswith(('redis://', 'rediss://')):
                raise RuntimeError('Managed tests require an explicit Redis connection')

    @property
    def origins(self) -> list[str]:
        return [x.strip() for x in self.allowed_origins.split(",") if x.strip()]

    def validate_production(self) -> None:
        if not self.production_like:
            return
        secrets_to_check = {
            "JWT_ACCESS_SECRET": self.jwt_access_secret,
            "JWT_REFRESH_SECRET": self.jwt_refresh_secret,
            "GOOGLE_OAUTH_STATE_SECRET": self.google_oauth_state_secret,
            "FIELD_ENCRYPTION_KEY": self.field_encryption_key,
        }
        for name, value in secrets_to_check.items():
            if len(value) < 32 or "change-me" in value.lower() or value.lower().startswith("dev-"):
                raise RuntimeError(f"{name} must be configured with at least 32 random characters in production")
        if not self.database_url.startswith(("postgresql+psycopg://", "postgresql://")):
            raise RuntimeError("Production DATABASE_URL must point to PostgreSQL")
        if any(marker in self.database_url.lower() for marker in ("change-me", "naivisense-local-only")):
            raise RuntimeError("Production DATABASE_URL may not use a documented development password")
        if bool(self.google_client_id) != bool(self.google_client_secret):
            raise RuntimeError("GOOGLE_CLIENT_ID and GOOGLE_CLIENT_SECRET must be configured together")
        if self.google_client_id and not self.google_redirect_uri.lower().startswith("https://"):
            raise RuntimeError("Production GOOGLE_REDIRECT_URI must use HTTPS when Google OAuth is enabled")
        if self.auto_create_schema:
            raise RuntimeError("AUTO_CREATE_SCHEMA must be false in production; use Alembic migrations")
        if not self.origins or "*" in self.origins:
            raise RuntimeError("Production ALLOWED_ORIGINS must contain explicit origins and may not use wildcard CORS")
        from urllib.parse import urlsplit
        origin=urlsplit(self.public_app_url)
        if origin.scheme!="https" or not origin.netloc or origin.path not in {"","/"} or origin.query or origin.fragment:
            raise RuntimeError("Production PUBLIC_APP_URL must be a valid HTTPS origin")
        if any(not x.startswith("https://") for x in self.origins) or self.public_app_url.rstrip("/") not in self.origins:
            raise RuntimeError("Production origins must use HTTPS and include PUBLIC_APP_URL")
        if self.tunnel_mode:
            raise RuntimeError("TUNNEL_MODE must be false in production")
        if not self.jobs_enabled:
            raise RuntimeError("JOBS_ENABLED must be true in production for durable delivery")
        if self.api_workers>1 and not self.redis_url:
            raise RuntimeError("Multiple API workers require REDIS_URL for shared realtime delivery")
        if len(set(secrets_to_check.values())) != len(secrets_to_check):
            raise RuntimeError("Production signing, OAuth and field-encryption secrets must all be different")
        if not all((self.recovery_smtp_host,self.recovery_smtp_user,self.recovery_smtp_password,self.recovery_smtp_from)):
            raise RuntimeError("Production password recovery SMTP must be configured")
        if not 1<=self.access_ttl_minutes<=30 or not 1<=self.refresh_ttl_days<=30:
            raise RuntimeError("Production access/refresh lifetimes must be within 30 minutes/30 days")
        if self.max_request_bytes < max(self.upload_max_bytes,self.video_upload_max_bytes) + 1024 * 1024:
            raise RuntimeError("MAX_REQUEST_BYTES must exceed UPLOAD_MAX_BYTES to allow multipart overhead")

@lru_cache
def get_settings() -> Settings:
    import re
    s=Settings()
    if s.ai_generation_provider not in {'gemini','deepseek','mimo'}:raise RuntimeError('AI_GENERATION_PROVIDER must be gemini, deepseek or mimo')
    if {v.strip() for v in s.ai_approved_providers.split(',') if v.strip()}-{'gemini','deepseek','mimo'}:
        raise RuntimeError('AI_APPROVED_PROVIDERS contains an unsupported provider')
    if not 1<=s.clamav_port<=65535:raise RuntimeError('CLAMAV_PORT must be a valid TCP port')
    if s.release_commit and not re.fullmatch('[0-9a-f]{40}',s.release_commit):
        raise RuntimeError('RELEASE_COMMIT must be a full lowercase Git commit SHA')
    s.validate_database_budget()
    if s.media_storage_backend not in SUPPORTED_MEDIA_BACKENDS:
        raise RuntimeError('MEDIA_STORAGE_BACKEND must be local or vercel_blob')
    if s.media_storage_backend == 'vercel_blob':
        if not s.blob_store_id or not s.blob_read_write_token:
            raise RuntimeError('Private Blob media requires its store ID and private credential')
        import re
        if len(s.blob_media_prefix)>128 or not re.fullmatch(r'[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*',s.blob_media_prefix):
            raise RuntimeError('BLOB_MEDIA_PREFIX must be a safe relative namespace')
    if s.environment.strip().lower() not in {'development','test','testing','staging','production'}:raise RuntimeError('ENVIRONMENT must be development, test, staging or production')
    s.validate_database_backend()
    if s.max_request_bytes <= 0 or s.upload_max_bytes <= 0 or s.video_upload_max_bytes <= 0:
        raise RuntimeError("Request/upload size limits must be positive")
    if not 1<=s.api_workers<=16:raise RuntimeError('API_WORKERS must be between 1 and 16')
    if not 1<=s.socket_connect_ip_per_minute<=10000:raise RuntimeError('SOCKET_CONNECT_IP_PER_MINUTE must be between 1 and 10000')
    if min(s.ai_user_per_minute,s.ai_centre_per_minute,s.ai_centre_per_day,s.ai_provider_concurrency)<=0:raise RuntimeError('AI budgets and concurrency must be positive')
    if min(s.rate_limit_per_minute,s.user_rate_limit_per_minute,s.upload_concurrency,s.auth_rate_limit_per_minute,s.access_ttl_minutes,s.refresh_ttl_days)<=0:
        raise RuntimeError("Rate limits and session lifetimes must be positive")
    if not 128 <= s.gemini_embedding_dimensions <= 3072:
        raise RuntimeError("GEMINI_EMBEDDING_DIMENSIONS must be between 128 and 3072")
    if s.database_url.startswith(("postgresql+psycopg://", "postgresql://")) and s.gemini_embedding_dimensions != 768:
        raise RuntimeError("This PostgreSQL schema stores vector(768); use 768 or create a matching Alembic migration")
    s.validate_production()
    s.validate_public_test()
    return s
