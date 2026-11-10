/** Accept only same-origin FastAPI private video streams; never forward bearer credentials to a CDN. */
export function privateVideoUrl(apiBase: string, raw: unknown): string {
  if (typeof raw !== 'string' || !raw.startsWith('/api/v1/media/videos/') || raw.length > 512 || /[?#\\]/.test(raw)) {
    throw Error('The backend returned an invalid protected video path.');
  }
  const base = new URL(apiBase);
  if (base.pathname !== '/api/v1' || !['https:','http:'].includes(base.protocol)) throw Error('Invalid API configuration.');
  const target = new URL(raw, base.origin);
  if (target.origin !== base.origin || !/^\/api\/v1\/media\/videos\/[a-zA-Z0-9_-]{10,128}\.[a-zA-Z0-9]{2,8}$/.test(target.pathname) ||
      target.username || target.password || target.search || target.hash || target.pathname !== raw) {
    throw Error('The backend returned an unsafe protected video path.');
  }
  return target.toString();
}
export interface PrivateVideoMetadata {id:string;title:string;uri:string}
export function parsePrivateVideoMetadata(apiBase:string, expectedId:string, value:unknown):PrivateVideoMetadata {
  if (!/^[a-f\d]{24}$/i.test(expectedId) || !value || typeof value !== 'object' || Array.isArray(value)) {
    throw Error('Invalid protected video metadata.');
  }
  const data = value as Record<string,unknown>;
  if (data._id !== expectedId && data.id !== expectedId) throw Error('Protected video identifier mismatch.');
  const title = typeof data.title === 'string' && data.title.trim() ? data.title.trim().slice(0,200) : 'Protected video';
  return {id:expectedId,title,uri:privateVideoUrl(apiBase,data.url)};
}
