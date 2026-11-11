/** Centre-scoped RAG ingestion contracts; content is never stored in local durable state. */
export type ReferenceAudience = 'clinical' | 'parent';
export interface ReferenceJob {
  id: string; title: string; status: 'pending'|'processing'|'done'|'failed';
  attempts: number; errorCode: string | null; documentId: string | null; createdAt: string | null;
}
export interface ReferencePage { jobs: ReferenceJob[]; nextOffset: number | null }
function object(value: unknown): Record<string,unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('Invalid reference job response.');
  return value as Record<string,unknown>;
}
export function buildReferenceJob(title: string, content: string, audience: ReferenceAudience): {
  title: string; content: string; audience: ReferenceAudience; category: 'general'
} {
  const safeTitle = title.trim();
  const safeContent = content.trim();
  if (!safeTitle || safeTitle.length > 255) throw new Error('Reference title must contain 1–255 characters.');
  if (safeContent.length < 10 || safeContent.length > 90000) {
    throw new Error('Reference content must contain 10–90,000 characters.');
  }
  if (audience !== 'clinical' && audience !== 'parent') throw new Error('Invalid reference audience.');
  return {title:safeTitle, content:safeContent, audience, category:'general'};
}
export function parseReferenceJob(value: unknown): ReferenceJob {
  const row=object(value);
  if (typeof row._id!=='string'|| !/^[a-f0-9]{24}$/i.test(row._id) ||
     typeof row.title!=='string' || !['pending','processing','done','failed'].includes(String(row.status)) ||
     typeof row.attempts!=='number' || !Number.isSafeInteger(row.attempts) || row.attempts<0) {
    throw new Error('Invalid reference job fields.');
  }
  return {
    id:row._id,title:row.title,status:row.status as ReferenceJob['status'],attempts:row.attempts,
    errorCode:typeof row.error_code==='string'?row.error_code:null,
    documentId:typeof row.document_id==='string'?row.document_id:null,
    createdAt:typeof row.created_at==='string'?row.created_at:null,
  };
}
export function parseReferencePage(value: unknown, header: string|null, currentOffset: number): ReferencePage {
  if (!Array.isArray(value)) throw new Error('Invalid job list response.');
  const jobs=value.map(parseReferenceJob);
  if (header===null) return {jobs,nextOffset:null};
  if (!/^\d+$/.test(header)) throw new Error('Invalid reference job page cursor.');
  const next=Number(header);
  if (!Number.isSafeInteger(next) || next<=currentOffset || next>10000) {
    throw new Error('Unsafe reference job page cursor.');
  }
  return {jobs,nextOffset:next};
}
export function referenceRetryPath(id:string):string {
  if(!/^[a-f0-9]{24}$/i.test(id)) throw new Error('Invalid reference job ID.');
  return `/rag/jobs/${id}/retry`;
}
