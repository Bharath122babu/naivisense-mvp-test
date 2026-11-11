/** Confine session-bound media links to the configured backend origin. */
export function backendMediaUri(apiBase: string, signedPath: unknown): string | null {
  if (typeof signedPath !== 'string' || signedPath.length > 2048) return null;
  try {
    const root = new URL(apiBase);
    const url = new URL(signedPath, root.origin);
    if (url.origin !== root.origin || !/^\/api\/v1\/media\/(photos|documents)\/[a-f0-9]{24,64}\.[a-z0-9]+$/.test(url.pathname)) return null;
    if (!url.searchParams.has('signature') || !url.searchParams.has('expires')) return null;
    return url.toString();
  } catch { return null; }
}
