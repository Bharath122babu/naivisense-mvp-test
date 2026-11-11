/**
 * Native bearer-session API client. The Django/Express-style cookie mode is NOT
 * used: NaiviSense FastAPI expects rotating refresh tokens in mobile requests.
 * This module intentionally has no React or Expo imports so it can be tested.
 */
export type JsonValue = null | boolean | number | string | JsonValue[] | { [key: string]: JsonValue };
export type HttpMethod = 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE';
export interface StoredSession { accessToken: string; refreshToken: string; userId: string }
export interface SessionStorage {
  read(): Promise<StoredSession | null>;
  write(session: StoredSession): Promise<void>;
  clear(): Promise<void>;
  isLogoutPending(): Promise<boolean>;
  setLogoutPending(pending: boolean): Promise<void>;
}
export interface OperationStore {
  /** Stores ONLY a hash of the request identity and a random key; never the request body. */
  keyFor(userId: string, path: string, body: unknown): Promise<string>;
  remove(userId: string, path: string, body: unknown): Promise<void>;
}
export interface ClientOptions {
  baseUrl: string;
  storage: SessionStorage;
  operations?: OperationStore;
  fetchFn?: typeof fetch;
  /** Can be disabled only in an explicit local debug build, never in release. */
  requireHttps?: boolean;
  onRevoked?: (userId: string) => void;
}
export interface RequestArgs {
  query?: Record<string, string | number | boolean | null | undefined>;
  body?: unknown;
  auth?: boolean;
  idempotent?: boolean;
  ifMatch?: string;
  headers?: Record<string, string>;
  timeoutMs?: number;
  signal?: AbortSignal;
}
export interface ApiResponse<T> { data: T; headers: Headers; status: number }

export class ApiError extends Error {
  constructor(public readonly code: string, message: string, public readonly status: number = 0) {
    super(message);
    this.name = 'ApiError';
  }
}
export function asMessage(error: unknown): string {
  return error instanceof ApiError ? error.message : error instanceof Error ? error.message : 'An unexpected error occurred.';
}
export function normalizeUrl(url: string): string {
  const cleaned = url.trim().replace(/\/+$/, '');
  if (!/^https?:\/\/[^/?#]+(?:\/[^?#]*)?$/.test(cleaned)) {
    throw new ApiError('CONFIG_ERROR', 'Configure a valid EXPO_PUBLIC_API_BASE_URL ending in /api/v1.');
  }
  const parsed = new URL(cleaned);
  if (parsed.username || parsed.password || parsed.search || parsed.hash || parsed.pathname !== '/api/v1' ||
      (parsed.protocol !== 'https:' && parsed.protocol !== 'http:')) {
    throw new ApiError('CONFIG_ERROR', 'Backend URL may not contain credentials, queries, fragments or a custom path.');
  }
  if (!cleaned.endsWith('/api/v1')) {
    throw new ApiError('CONFIG_ERROR', 'The backend URL must end with /api/v1.');
  }
  return cleaned;
}
export function makeUrl(baseUrl: string, path: string, query?: RequestArgs['query']): string {
  if (!/^\/[a-zA-Z]/.test(path) || /(?:^|\/)\.\.(?:\/|$)/.test(path) || path.includes('?') || path.includes('#')) {
    throw new ApiError('PATH_ERROR', 'Invalid internal API path.');
  }
  const target = new URL(baseUrl + path);
  for (const [key, value] of Object.entries(query ?? {})) {
    if (value !== undefined && value !== null) target.searchParams.set(key, String(value));
  }
  return target.toString();
}
const AUTH_PUBLIC = new Set([
  '/auth/login', '/auth/refresh', '/auth/forgot-password', '/auth/reset-password',
  '/auth/verify-email', '/auth/resend-verification', '/auth/accept-invite',
  '/auth/join-requests', '/auth/join-status',
]);
export function isPublicPath(path: string): boolean { return AUTH_PUBLIC.has(path); }
const REPLAY_SAFE_POSTS = new Set([
  '/children', '/payments', '/videos', '/sessions', '/alerts', '/concerns', '/goals',
  '/reviews', '/diet-requests', '/notifications', '/home-plans', '/diet-plans',
  '/assessments', '/users/center-heads', '/users/parents', '/users/therapists',
  '/users/staff', '/users/me/photo', '/ai/therapy-plan', '/ai/home-plan',
  '/ai/reinforcement-activities', '/ai/insights-v2',
]);
export function needsIdempotency(path: string): boolean {
  return REPLAY_SAFE_POSTS.has(path) ||
    /^\/sessions\/[a-f\d]{24}\/(feedback|change-requests)$/.test(path) ||
    /^\/chatbot\/thread\/[a-f\d]{24}\/messages$/.test(path) ||
    path.endsWith('/ai-draft');
}
const SLOW_RE = /^\/(ai|chatbot|rag)\//;
function timeoutFor(path: string): number {
  return SLOW_RE.test(path) || path.endsWith('/ai-draft') || path.endsWith('/feedback') ? 120_000 : 30_000;
}

export class ApiClient {
  readonly baseUrl: string;
  private readonly storage: SessionStorage;
  private readonly operations?: OperationStore;
  private readonly fetchFn: typeof fetch;
  private onRevoked?: (userId: string) => void;
  private session: StoredSession | null = null;
  private refreshPromise: Promise<boolean> | null = null;
  private generation = 0;
  private accountScope = 0;
  private pendingGets = new Map<string, Promise<ApiResponse<unknown>>>();

  constructor(options: ClientOptions) {
    this.baseUrl = normalizeUrl(options.baseUrl);
    if (options.requireHttps !== false && !this.baseUrl.startsWith('https://')) {
      throw new ApiError('TLS_REQUIRED', 'HTTPS is required for API requests in release builds.');
    }
    this.storage = options.storage;
    this.operations = options.operations;
    const rawFetch = options.fetchFn ?? globalThis.fetch;
    this.fetchFn = (input: RequestInfo | URL, init?: RequestInit) => rawFetch.call(globalThis, input, init);
    this.onRevoked = options.onRevoked;
  }
  setRevokedHandler(handler?: (userId: string) => void) { this.onRevoked = handler; }
  get currentUserId(): string | null { return this.session?.userId ?? null; }
  get isSignedIn(): boolean { return this.session !== null; }
  async loadSession(allowPending = false): Promise<StoredSession | null> {
    if (!allowPending && await this.storage.isLogoutPending()) {
      throw new ApiError('SIGN_OUT_PENDING', 'Sign-out has not been confirmed. Retry signing out to continue.');
    }
    const saved = await this.storage.read();
    if (!saved) { this.resetInMemory(); return null; }
    if (!this.validSession(saved)) throw new ApiError('SESSION_STORAGE_ERROR', 'Saved session is incomplete.');
    this.replaceSession(saved);
    return saved;
  }
  async saveSession(session: StoredSession): Promise<void> {
    if (!this.validSession(session)) throw new ApiError('INVALID_RESPONSE', 'The server returned an invalid session.');
    // Never expose a partial access/refresh rotation: one persisted JSON record.
    await this.storage.write(session);
    this.replaceSession(session);
  }
  private validSession(value: StoredSession): boolean {
    return !!value && typeof value.accessToken === 'string' && !!value.accessToken &&
      typeof value.refreshToken === 'string' && !!value.refreshToken &&
      typeof value.userId === 'string' && !!value.userId;
  }
  private replaceSession(session: StoredSession) {
    if (this.session?.userId !== session.userId) this.accountScope++;
    this.session = session;
    this.generation++;
    this.pendingGets.clear();
  }
  private resetInMemory() {
    this.session = null;
    this.accountScope++;
    this.generation++;
    this.pendingGets.clear();
  }
  async clearSession(): Promise<void> {
    await this.storage.clear();
    this.resetInMemory();
  }
  async request<T>(method: HttpMethod, path: string, args: RequestArgs = {}): Promise<ApiResponse<T>> {
    if (args.signal?.aborted) throw new ApiError('CANCELLED', 'The request was cancelled.');
    const accountAtStart = this.session?.userId ?? null;
    const scopeAtStart = this.accountScope;
    const protectedEndpoint = args.auth !== false && !isPublicPath(path);
    if (await this.storage.isLogoutPending() && path !== '/auth/logout' && path !== '/auth/logout-all') {
      throw new ApiError('SIGN_OUT_PENDING', 'Sign-out is pending. Retry sign-out before continuing.');
    }
    if (protectedEndpoint && !this.session) throw new ApiError('UNAUTHORIZED', 'Please sign in.', 401);
    // Never share a GET between callers with independent cancellation, headers, or timeouts.
    const key = method === 'GET' && !args.signal && !args.headers && args.timeoutMs === undefined && !args.ifMatch
      ? JSON.stringify([this.generation, method, path, args.query ?? {}, protectedEndpoint]) : null;
    if (key && this.pendingGets.has(key)) return this.pendingGets.get(key)! as Promise<ApiResponse<T>>;
    const work = this.sendWithRefresh<T>(method, path, args, accountAtStart, protectedEndpoint);
    const guarded = work.then((result) => {
      if (this.accountScope !== scopeAtStart || (this.session?.userId ?? null) !== accountAtStart) {
        throw new ApiError('ACCOUNT_CHANGED', 'The signed-in account changed. Open this screen again.');
      }
      return result;
    });
    if (key) {
      this.pendingGets.set(key, guarded as Promise<ApiResponse<unknown>>);
      void guarded.finally(() => {
        if (this.pendingGets.get(key) === guarded) this.pendingGets.delete(key);
      }).catch(() => { /* prevent abandoned cleanup promise rejection */ });
    }
    return guarded;
  }
  private async sendWithRefresh<T>(method: HttpMethod, path: string, args: RequestArgs,
    accountId: string | null, protectedEndpoint: boolean): Promise<ApiResponse<T>> {
    const originalAccess = this.session?.accessToken;
    try { return await this.sendOnce<T>(method, path, args, protectedEndpoint); }
    catch (e) {
      if (!(e instanceof ApiError) || e.status !== 401 || !protectedEndpoint || this.session?.userId !== accountId) throw e;
      // An already-completed concurrent refresh should be reused, not rotated again.
      if (this.session?.accessToken === originalAccess && !(await this.refresh())) throw e;
      if (this.session?.userId !== accountId) throw new ApiError('ACCOUNT_CHANGED', 'Account changed during token renewal.');
      // Retry exactly once, including on mutating calls. The backend idempotency key is unchanged.
      return this.sendOnce<T>(method, path, args, protectedEndpoint);
    }
  }
  private async refresh(): Promise<boolean> {
    if (this.refreshPromise) return this.refreshPromise;
    this.refreshPromise = this.refreshNow().finally(() => { this.refreshPromise = null; });
    return this.refreshPromise;
  }
  private async refreshNow(): Promise<boolean> {
    const before = this.session;
    if (!before) return false;
    try {
      const response = await this.sendOnce<{ accessToken?: string; access_token?: string;
        refreshToken?: string; refresh_token?: string }>('POST', '/auth/refresh',
        { body: { refreshToken: before.refreshToken }, auth: false }, false);
      const accessToken = response.data?.accessToken ?? response.data?.access_token;
      const refreshToken = response.data?.refreshToken ?? response.data?.refresh_token;
      if (!accessToken || !refreshToken) throw new ApiError('INVALID_RESPONSE', 'Invalid token refresh response.');
      if (this.session?.userId !== before.userId || this.session?.refreshToken !== before.refreshToken) return false;
      await this.saveSession({ accessToken, refreshToken, userId: before.userId });
      return true;
    } catch (e) {
      // ONLY a definitive 401 from refresh indicates revocation. Never destroy
      // a valid offline session due to a timeout or server failure.
      if (e instanceof ApiError && e.status === 401 && this.session?.userId === before.userId) {
        await this.clearSession();
        this.onRevoked?.(before.userId);
        return false;
      }
      throw e;
    }
  }
  private async sendOnce<T>(method: HttpMethod, path: string, args: RequestArgs, auth: boolean): Promise<ApiResponse<T>> {
    const headers: Record<string, string> = { Accept: 'application/json', ...args.headers };
    if (auth && this.session) headers.Authorization = `Bearer ${this.session.accessToken}`;
    if (args.ifMatch) headers['If-Match'] = args.ifMatch;
    let body: BodyInit | undefined;
    if (args.body !== undefined) {
      if (typeof FormData !== 'undefined' && args.body instanceof FormData) body = args.body;
      else { body = JSON.stringify(args.body); headers['Content-Type'] = 'application/json'; }
    }
    let operationId: { userId: string; path: string; data: unknown } | null = null;
    if (method === 'POST' && args.idempotent !== false && (args.idempotent === true || needsIdempotency(path))) {
      if (!this.session || !this.operations) throw new ApiError('OPERATION_STORAGE_ERROR', 'Safe submission storage is unavailable.');
      const idempotencyKey = await this.operations.keyFor(this.session.userId, path, args.body);
      headers['Idempotency-Key'] = idempotencyKey;
      operationId = { userId: this.session.userId, path, data: args.body };
    }
    const controller = new AbortController();
    const parentSignal = args.signal;
    let timedOut = false;
    const abort = () => controller.abort();
    if (parentSignal?.aborted) abort();
    else parentSignal?.addEventListener('abort', abort, { once: true });
    // Timeout is a failure, not a safe signal to retry a mutation.
    const timer = setTimeout(() => { timedOut = true; abort(); }, args.timeoutMs ?? timeoutFor(path));
    try {
      let response: Response;
      try {
        if (controller.signal.aborted) throw new ApiError('CANCELLED', 'The request was cancelled.');
        response = await this.fetchFn(makeUrl(this.baseUrl, path, args.query), {
          method, headers, body, signal: controller.signal,
        });
      } catch (e) {
        console.error('[API FETCH ERROR]', method, path, e);
        if (controller.signal.aborted) {
          throw timedOut ? new ApiError('TIMEOUT', 'The request timed out.')
            : new ApiError('CANCELLED', 'The request was cancelled.');
        }
        if (e instanceof ApiError) throw e;
        const msg = e instanceof Error ? e.message : String(e);
        throw new ApiError('NETWORK_UNAVAILABLE', 'Cannot reach the NaiviSense server (' + msg + '). Check your connection.');
      }
      const raw = response.status === 204 ? '' : await response.text();
      let data: unknown = null;
      if (raw) {
        try { data = JSON.parse(raw); }
        catch { throw new ApiError('INVALID_RESPONSE', 'Server returned an invalid JSON response.', response.status); }
      }
      if (!response.ok) {
        const failure = (data && typeof data === 'object' && 'error' in data)
          ? (data as { error: { code?: string; message?: string } }).error : null;
        const error = new ApiError(failure?.code ?? 'HTTP_ERROR', failure?.message ?? `Server error (${response.status}).`, response.status);
        if (operationId && response.status >= 400 && response.status < 500 && error.code !== 'OPERATION_IN_PROGRESS') {
          await this.operations!.remove(operationId.userId, operationId.path, operationId.data);
        }
        throw error;
      }
      if (operationId) await this.operations!.remove(operationId.userId, operationId.path, operationId.data);
      return { data: data as T, headers: response.headers, status: response.status };
    } finally {
      clearTimeout(timer);
      parentSignal?.removeEventListener('abort', abort);
    }
  }
  async get<T>(path: string, query?: RequestArgs['query']): Promise<T> {
    const initial = await this.request<T>('GET', path, { query });
    if (!Array.isArray(initial.data) || query?.limit !== undefined || query?.offset !== undefined) return initial.data;
    const all = [...initial.data];
    let next = initial.headers.get('x-next-offset');
    let previous = -1;
    let pages = 0;
    while (next !== null) {
      const offset = Number(next);
      if (!/^\d+$/.test(next) || !Number.isSafeInteger(offset) || offset <= previous ||
          all.length >= 10000 || ++pages > 200) {
        throw new ApiError('PAGINATION_LIMIT', 'The backend returned an invalid or oversized list. Narrow the query.');
      }
      previous = offset;
      const page = await this.request<unknown[]>('GET', path, { query: { ...(query ?? {}), offset } });
      if (!Array.isArray(page.data)) throw new ApiError('INVALID_RESPONSE', 'Invalid paginated list.');
      all.push(...page.data);
      next = page.headers.get('x-next-offset');
    }
    return all as unknown as T;
  }
  async post<T>(path: string, data?: unknown, options: Omit<RequestArgs, 'body'> = {}): Promise<T> {
    return (await this.request<T>('POST', path, { ...options, body: data })).data;
  }
  async patch<T>(path: string, data?: unknown, options: Omit<RequestArgs, 'body'> = {}): Promise<T> {
    return (await this.request<T>('PATCH', path, { ...options, body: data })).data;
  }
  async put<T>(path: string, data?: unknown, options: Omit<RequestArgs, 'body'> = {}): Promise<T> {
    return (await this.request<T>('PUT', path, { ...options, body: data })).data;
  }
  async delete<T>(path: string, options: RequestArgs = {}): Promise<T> {
    return (await this.request<T>('DELETE', path, options)).data;
  }
}
