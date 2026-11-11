/** Pure, permission-neutral projection of centre-scoped FastAPI directory records. */
export type EnrollmentKind = 'child' | 'parent' | 'therapist' | 'lead_therapist' | 'dietician' | 'clinical_psychologist';
export interface EnrollmentEntry { id: string; kind: EnrollmentKind; name: string; detail: string; deleted: boolean }
export const MANAGED_KINDS: readonly EnrollmentKind[] = ['child','parent','therapist','lead_therapist','dietician','clinical_psychologist'];
const validId = (value: unknown): value is string => typeof value === 'string' && /^[a-f\d]{24}$/i.test(value);
export function asEnrollmentEntries(kind: EnrollmentKind, records: unknown, deleted: boolean): EnrollmentEntry[] {
  if (!MANAGED_KINDS.includes(kind) || !Array.isArray(records)) throw Error('Invalid centre directory response.');
  return records.map((raw: unknown): EnrollmentEntry => {
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw Error('Invalid centre directory entry.');
    const entry = raw as Record<string, unknown>;
    const id = entry._id ?? entry.id;
    if (!validId(id)) throw Error('Centre directory returned an invalid record identifier.');
    const name = typeof entry.name === 'string' && entry.name.trim() ? entry.name.trim() : 'Unnamed record';
    const detail = kind === 'child' ? (typeof entry.parent_name === 'string' ? entry.parent_name : 'Child record') :
      (typeof entry.phone === 'string' ? entry.phone : kind.replace(/_/g,' '));
    return {id, kind, name, detail, deleted};
  });
}
export function filterEnrollmentEntries(entries: readonly EnrollmentEntry[], kind: EnrollmentKind | 'all', query: string): EnrollmentEntry[] {
  const q = query.trim().toLocaleLowerCase();
  return entries.filter(item => (kind === 'all' || item.kind === kind) &&
    (!q || `${item.name} ${item.detail}`.toLocaleLowerCase().includes(q)))
    .sort((a,b) => a.name.localeCompare(b.name) || a.id.localeCompare(b.id));
}
