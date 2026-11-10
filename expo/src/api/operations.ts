/** A persisted idempotency store. No clinical payloads or credentials are persisted. */
export interface Kv { read(key: string): Promise<string | null>; write(key: string, value: string): Promise<void>; remove(key: string): Promise<void> }
export interface Digest { hash(input: string): Promise<string>; nonce(): string }
export function canonical(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(canonical);
  if (value instanceof Date) return value.toISOString();
  if (value !== null && typeof value === 'object') {
    if (typeof FormData !== 'undefined' && value instanceof FormData) {
      throw new Error('Multipart idempotency requires a content digest, not raw FormData.');
    }
    return Object.fromEntries(Object.entries(value as Record<string, unknown>).sort(([a], [b]) => a.localeCompare(b))
      .map(([key, entry]) => [key, canonical(entry)]));
  }
  return value === undefined ? null : value;
}
export class PersistentOperations {
  constructor(private readonly kv: Kv, private readonly digest: Digest) {}
  private async storageKey(userId: string, path: string, body: unknown) {
    const hash = await this.digest.hash(JSON.stringify([userId, path, canonical(body)]));
    return `ns_op_${hash}`;
  }
  async keyFor(userId: string, path: string, body: unknown): Promise<string> {
    const key = await this.storageKey(userId, path, body);
    const saved = await this.kv.read(key);
    if (saved) {
      const [stamp, token] = saved.split(':');
      if (token && Date.now() - Number(stamp) < 23 * 60 * 60 * 1000 && Number(stamp) <= Date.now()) return token;
    }
    const token = this.digest.nonce();
    await this.kv.write(key, `${Date.now()}:${token}`);
    return token;
  }
  async remove(userId: string, path: string, body: unknown): Promise<void> {
    await this.kv.remove(await this.storageKey(userId, path, body));
  }
}
