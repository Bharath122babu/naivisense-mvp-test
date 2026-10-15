# AI and RAG integration

## Provider

The backend calls the Gemini REST API through `app/services/gemini.py`. Model names are configuration, not hardcoded business logic. The shipped defaults are `gemini-3.8-flash` for generation and `gemini-embedding-2` for embeddings.

Generation supports structured JSON mode for clinical draft workflows and validated temperature controls. External provider failures are normalized to stable 5xx application errors without exposing provider payloads.

## RAG storage

Knowledge is center-scoped (or explicitly global) and split into deterministic overlapping chunks. Each chunk stores portable JSON embedding data for tests/migration, while PostgreSQL production retrieval uses its `vector(768)` column and cosine HNSW index.

Gemini Embedding 2 retrieval input is formatted asymmetrically:

- stored document: `title: <title> | text: <chunk>`
- search query: `task: search result | query: <query>`

Changing embedding model, dimensions, or prefix strategy requires re-embedding the corpus so stored and query vectors remain in one compatible space.

## Clinical generation flow

1. Authorize caller and child through tenant/assignment guards.
2. Build only the minimum useful child context; the child's name is deliberately omitted from provider context.
3. Retrieve center/global knowledge through pgvector.
4. If retrieval/provider setup fails, fail the generation request rather than silently producing an ungrounded clinical draft.
5. Generate structured content.
6. Validate dates, task/meal shapes, ranges and allowed values server-side.
7. Persist an AI draft and a bounded audit record.
8. Require an authorized clinician to approve the draft before it becomes active.
9. Replace the prior active plan transactionally with a database uniqueness guard.

## Privacy boundary

The system minimizes direct identifiers in AI context, but clinical context can still be sensitive health information. A production deployment must have an appropriate lawful/contractual basis and provider configuration for the jurisdiction and organization. Never assume a generic API key alone satisfies health-data compliance obligations.
