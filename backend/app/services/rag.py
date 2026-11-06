from __future__ import annotations

import math
import hashlib,json
import time
from typing import Iterable

from sqlalchemy import text
from sqlalchemy.orm import Session

from .. import models
from ..config import get_settings
from ..errors import AppError
from ..models import new_id
from .gemini import GeminiClient

settings = get_settings()


def _validate_embedding(value):
    if not isinstance(value,list) or len(value)!=settings.gemini_embedding_dimensions:
        raise AppError(502,'EMBEDDING_DIMENSION_MISMATCH','Embedding provider returned an unexpected vector dimension',retryable=True)
    if any(isinstance(v,bool) or not isinstance(v,(int,float)) or not math.isfinite(v) for v in value):
        raise AppError(502,'EMBEDDING_INVALID','Embedding provider returned an invalid vector')


def chunk_text(text_value: str, *, max_chars: int = 1800, overlap: int = 240) -> list[str]:
    """Create deterministic, overlap-aware chunks without splitting every short paragraph."""
    clean = "\n".join(line.strip() for line in text_value.replace("\r", "").split("\n") if line.strip())
    if not clean:
        return []
    chunks: list[str] = []
    start = 0
    while start < len(clean):
        end = min(len(clean), start + max_chars)
        if end < len(clean):
            boundary = max(clean.rfind("\n", start, end), clean.rfind(". ", start, end))
            if boundary > start + max_chars // 2:
                end = boundary + 1
        chunk = clean[start:end].strip()
        if chunk:
            chunks.append(chunk)
        if end >= len(clean):
            break
        start = max(start + 1, end - overlap)
    return chunks


def _cosine(a: list[float], b: list[float]) -> float:
    if not a or not b or len(a) != len(b):
        return -1.0
    dot = sum(x * y for x, y in zip(a, b))
    na = math.sqrt(sum(x * x for x in a))
    nb = math.sqrt(sum(y * y for y in b))
    return dot / (na * nb) if na and nb else -1.0


def _vector_literal(values: Iterable[float]) -> str:
    return "[" + ",".join(f"{float(v):.10g}" for v in values) + "]"


def _is_postgres(db: Session) -> bool:
    return bool(db.bind and db.bind.dialect.name == "postgresql")


def ingest(
    db: Session,
    *,
    center_id: str | None,
    uploaded_by: str,
    title: str,
    content: str,
    source: str | None = None,
    visibility: str = "center",
    metadata: dict | None = None,
    embedder: GeminiClient | None = None,
    document_id: str | None = None,
):
    if settings.production_like and not settings.ai_reference_processing_enabled:
        raise AppError(503,'AI_REFERENCE_ACCEPTANCE_REQUIRED','External reference processing is awaiting data-processing acceptance')
    chunks = chunk_text(content)
    if not chunks:
        raise AppError(422, "VALIDATION_ERROR", "Document content is empty")
    if visibility not in {"center", "global"}:
        raise AppError(422, "VALIDATION_ERROR", "visibility must be center or global")
    if visibility == "global" and center_id is not None:
        # Global knowledge is explicitly center-neutral. This prevents accidental cross-tenant ownership.
        center_id = None

    doc = models.KnowledgeDocument(
        id=document_id or new_id(),
        center_id=center_id,
        uploaded_by=uploaded_by,
        title=title.strip()[:255],
        source=source,
        visibility=visibility,
        metadata_json=metadata or {},
        mime_type="text/plain",
    )
    from .provider_boundary import release_read
    actor=db.get(models.User,uploaded_by)
    guard=None
    if actor:
        from .provider_boundary import ProviderGuard
        guard=ProviderGuard.capture(db,actor)
    release_read(db)
    client = embedder or GeminiClient()
    lineage={**(metadata or {}),'approval_status':'published',
        'content_hash':hashlib.sha256(content.encode()).hexdigest(),
        'embedding_model':settings.gemini_embedding_model,'embedding_dimensions':settings.gemini_embedding_dimensions,
        'chunker_version':'overlap1800-240-v1'}
    lineage['generation']=hashlib.sha256(json.dumps(lineage,sort_keys=True).encode()).hexdigest()
    doc.metadata_json=lineage
    deadline=time.monotonic()+90
    embeddings = []
    for idx, chunk in enumerate(chunks):
        remaining=deadline-time.monotonic()
        if remaining<=0:raise AppError(504,'INGESTION_TIMEOUT','Knowledge processing timed out. Split this document into smaller sections.',retryable=True)
        prompt=f"title: {title.strip() or 'none'} | text: {chunk}"
        emb = client.embed(prompt,timeout=min(30,remaining)) if embedder is None else client.embed(prompt)
        _validate_embedding(emb)
        embeddings.append(emb)

    if guard:guard.revalidate(db)
    # Provider calls finish before opening a write transaction (SQLite/shared leases).
    db.add(doc)
    db.flush()
    pending_vectors: list[tuple[str, list[float]]] = []
    for idx, (chunk, emb) in enumerate(zip(chunks, embeddings)):
        row = models.KnowledgeChunk(
            document_id=doc.id,
            center_id=center_id,
            chunk_index=idx,
            content=chunk,
            embedding_json=emb,  # Portable fallback / migration aid.
            metadata_json=lineage,
        )
        db.add(row)
        db.flush()
        pending_vectors.append((row.id, emb))

    if _is_postgres(db):
        # pgvector is the production retrieval source. embedding_json remains only as a
        # portable fallback for SQLite tests and legacy data migration.
        for chunk_id, emb in pending_vectors:
            db.execute(
                text("UPDATE knowledge_chunks SET embedding = CAST(:embedding AS vector) WHERE id = :id"),
                {"embedding": _vector_literal(emb), "id": chunk_id},
            )

    db.commit()
    db.refresh(doc)
    return doc


def retrieve(
    db: Session,
    *,
    center_id: str,
    query: str,
    top_k: int = 6,
    embedder: GeminiClient | None = None,
    audience: str = 'clinical',
    category: str | None = None,
) -> list[dict]:
    if settings.production_like and not settings.ai_reference_processing_enabled:
        raise AppError(503,'AI_REFERENCE_ACCEPTANCE_REQUIRED','External reference processing is awaiting data-processing acceptance')
    if not query.strip():
        return []
    limit = max(1, min(int(top_k), 20))
    eligible=db.query(models.KnowledgeChunk).join(models.KnowledgeDocument,
        models.KnowledgeChunk.document_id==models.KnowledgeDocument.id).filter(
        (models.KnowledgeChunk.center_id==center_id)|(models.KnowledgeChunk.center_id.is_(None)),
        (models.KnowledgeDocument.center_id==center_id)|(models.KnowledgeDocument.center_id.is_(None)),
        models.KnowledgeDocument.metadata_json['approval_status'].as_string()=='published',
        models.KnowledgeDocument.metadata_json['embedding_model'].as_string()==settings.gemini_embedding_model,
        models.KnowledgeDocument.metadata_json['embedding_dimensions'].as_integer()==settings.gemini_embedding_dimensions,
        models.KnowledgeChunk.metadata_json['generation'].as_string()==models.KnowledgeDocument.metadata_json['generation'].as_string())
    if audience=='parent':
        # Unlabelled legacy documents remain clinical; only explicit caregiver guidance is eligible.
        eligible=eligible.filter(models.KnowledgeDocument.metadata_json['audience'].as_string()=='parent',models.KnowledgeChunk.metadata_json['audience'].as_string()=='parent')
    if category:
        eligible=eligible.filter(models.KnowledgeChunk.metadata_json['category'].as_string().in_([category,'general']))
    if eligible.first() is None:return []
    from .provider_boundary import release_read
    release_read(db)
    q = (embedder or GeminiClient()).embed(f"task: search result | query: {query.strip()}")
    _validate_embedding(q)

    if _is_postgres(db):
        rows = db.execute(
            text(
                """
                SELECT k.id, k.document_id, k.content, k.metadata_json,
                       1 - (k.embedding <=> CAST(:query_vector AS vector)) AS score
                FROM knowledge_chunks k JOIN knowledge_documents d ON d.id=k.document_id
                WHERE (k.center_id = :center_id OR k.center_id IS NULL)
                  AND (d.center_id = :center_id OR d.center_id IS NULL)
                  AND d.metadata_json->>'approval_status' = 'published'
                  AND d.metadata_json->>'embedding_model' = :embedding_model
                  AND d.metadata_json->>'embedding_dimensions' = :dimensions
                  AND k.metadata_json->>'generation' = d.metadata_json->>'generation'
                  AND k.embedding IS NOT NULL
                  AND (:audience != 'parent' OR (k.metadata_json->>'audience' = 'parent' AND d.metadata_json->>'audience' = 'parent'))
                  AND (CAST(:category AS text) IS NULL OR k.metadata_json->>'category' IN (CAST(:category AS text), 'general'))
                ORDER BY k.embedding <=> CAST(:query_vector AS vector),k.id
                LIMIT :limit
                """
            ),
            {"query_vector": _vector_literal(q), "center_id": center_id, "limit": limit, "audience":audience,"category":category or None,
             'embedding_model':settings.gemini_embedding_model,'dimensions':str(settings.gemini_embedding_dimensions)},
        ).mappings().all()
        return [
            {
                "chunk_id": r["id"],
                "document_id": r["document_id"],
                "content": r["content"],
                "score": float(r["score"]),
                "metadata": r["metadata_json"] or {},
            }
            for r in rows
        ]

    rows = (
        eligible
        .all()
    )
    scored = [(_cosine(q, r.embedding_json or []), r) for r in rows]
    scored.sort(key=lambda item: item[0], reverse=True)
    return [
        {
            "chunk_id": row.id,
            "document_id": row.document_id,
            "content": row.content,
            "score": float(score),
            "metadata": row.metadata_json or {},
        }
        for score, row in scored[:limit]
        if score > -0.5
    ]
