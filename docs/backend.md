# Python backend

## Stack

- Python 3.13
- FastAPI / ASGI
- SQLAlchemy 2
- Alembic
- PostgreSQL 17 + pgvector
- PyJWT
- cryptography/Fernet for stored third-party credentials
- httpx for Gemini/Google HTTP integrations
- python-socketio

## Modules

`app/main.py` builds middleware, exception handlers, routers, health checks and the Socket.IO ASGI wrapper. `app/models.py` is the ORM schema. `app/tenancy.py` contains reusable center/child ownership guards. `app/validation.py` performs domain validation that would otherwise surface as database 500 errors. `app/security.py` owns password hashing, JWTs, refresh semantics and encrypted secret helpers.

Routers are split by domain: auth, users, children, assessments, sessions/notes/timings, plans, clinical workflows, AI/RAG and Google integration. External providers live in `app/services/`.

## Error contract

Errors use the Flutter-compatible envelope:

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Invalid request",
    "details": null,
    "retryable": false
  }
}
```

Unhandled exceptions are logged server-side with a request ID and return a sanitized 500 response. Provider response bodies are not echoed to clients.

## Authentication

Access and refresh JWTs use different secrets and include issuer, audience, token type, expiry and JTI claims. Refresh tokens are represented by hashed persisted sessions and are single-use: rotation revokes the old session before issuing its replacement. Logout revokes outstanding refresh sessions.

## Uploads

Clinical media is not mounted as an unauthenticated static folder. Uploads are signature/size/type checked, persisted under `UPLOAD_DIR`, represented by database metadata, and retrieved through an authenticated media route that rechecks tenant/family authorization.

The Compose stack uses a persistent upload volume. Production installations may replace the filesystem service with private object storage while keeping the same authorization model.

## Database lifecycle

PostgreSQL is Alembic-only. The baseline migration is explicit/static and does not import current ORM metadata, so future model edits cannot mutate migration history. SQLite `create_all()` exists only for isolated tests and local portability.

## Configuration

See `backend/.env.example`. Production startup validates that:

- PostgreSQL is configured;
- schema auto-creation is disabled;
- cryptographic secrets are at least 32 characters and not development placeholders;
- CORS origins are explicit.

`TRUST_PROXY=true` is optional and should only be enabled behind an ingress that strips/sets forwarding headers; otherwise client IP is taken from the direct peer.
