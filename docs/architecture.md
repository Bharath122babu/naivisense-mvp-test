# Architecture

## Design goals

The rebuild uses one authoritative relational store, explicit tenant boundaries, backward-compatible client contracts, and human-gated AI workflows. PostgreSQL owns operational state and RAG vectors; there is no second vector database to reconcile.

## Components

```text
Flutter
  ├─ Dio REST client
  ├─ secure token storage
  └─ Socket.IO client
       │
       ▼
FastAPI ASGI application
  ├─ security middleware / request IDs / bounded requests / rate limiting
  ├─ JWT access + rotating refresh sessions
  ├─ role and center authorization
  ├─ domain routers
  ├─ Socket.IO authenticated rooms
  ├─ protected filesystem media adapter
  ├─ Google Calendar adapter
  └─ Gemini + RAG services
       │
       ▼
PostgreSQL + pgvector
```

## Tenant model

A center head is the root of a tenant. Staff and parents carry a `center_id`; children also carry `center_id` and a parent foreign key. Domain accessors verify center ownership before returning or mutating records. Parent reads are additionally child/family-scoped. Therapist access to children is assignment-scoped except where elevated roles explicitly permit center-wide work.

Opaque 24-character IDs are retained at the API boundary so the Flutter application is not coupled to a database-specific identifier type.

## Persistence strategy

Relational tables are used for identity, ownership, scheduling, plans, approvals, payments, media metadata, AI audit records and knowledge ownership. JSONB is used only where the domain genuinely contains variable nested clinical structures such as assessment detail, plan tasks/meals and context objects.

Important database invariants include:

- foreign-key ownership links;
- unique user phone/email constraints;
- unique child/therapist/type assignment;
- one verification per source log;
- one attendance record per session;
- one active home plan per child;
- one active diet plan per child;
- unique document/chunk ordering;
- pgvector `vector(768)` knowledge embeddings with HNSW cosine indexing.

## Transaction model

Plan replacement locks the child row, deactivates the old plan, flushes that transition, then inserts the replacement. A partial unique index provides a second database-level concurrency barrier. Refresh-token rotation locks the persisted refresh session before revocation/replacement. Session create/reschedule locks scheduling participants before overlap validation.

## Realtime

Socket.IO connections require a valid **access** token. The user is reloaded from the database and must still be active; tenant identity is derived from the stored user rather than trusted from a caller-supplied room identifier.

## Health

`/health` reports process liveness. `/ready` runs a database query and, on PostgreSQL, verifies the exact expected Alembic revision. This prevents a container with an incomplete pgvector/schema bootstrap from being considered ready.
