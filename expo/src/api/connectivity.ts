/** Public backend readiness check, never transports credentials or patient data. */
import { ApiError, normalizeUrl } from './client';
export async function checkBackendReady(apiBaseUrl: string, fetchFn: typeof fetch = fetch): Promise<void> {
  const base = normalizeUrl(apiBaseUrl);
  const endpoint = new URL(base);
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 5000);
  try {
    let response: Response;
    try {
      const safeFetch = (input: RequestInfo | URL, init?: RequestInit) => (fetchFn ?? globalThis.fetch).call(globalThis, input, init);
      response = await safeFetch(endpoint.origin + '/ready', {
        method: 'GET', headers: { Accept: 'application/json' }, signal: controller.signal,
      });
    } catch {
      throw new ApiError('BACKEND_UNREACHABLE', 'Cannot reach the NaiviSense server. Check the backend URL and network.');
    }
    if (!response.ok) throw new ApiError('BACKEND_UNREADY', `Backend is not ready (HTTP ${response.status}).`, response.status);
    let payload: unknown;
    try { payload = await response.json(); }
    catch { throw new ApiError('INVALID_RESPONSE', 'Backend readiness response is not valid JSON.'); }
    if (!payload || typeof payload !== 'object' || (payload as { status?: unknown }).status !== 'ready') {
      throw new ApiError('BACKEND_UNREADY', 'Backend has not reported readiness.');
    }
  } finally {
    clearTimeout(timer);
  }
}
