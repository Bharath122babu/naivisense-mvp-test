import * as SecureStore from 'expo-secure-store';
import * as Crypto from 'expo-crypto';
import { ApiClient, ApiError, normalizeUrl, type SessionStorage, type StoredSession } from './client';
import { PersistentOperations } from './operations';

const SESSION_KEY = 'naivisense_mobile_session_v1';
const PENDING_KEY = 'naivisense_mobile_logout_pending_v1';
const read = (key: string) => SecureStore.getItemAsync(key);
const write = (key: string, value: string) => SecureStore.setItemAsync(key, value);
const remove = (key: string) => SecureStore.deleteItemAsync(key);
export const sessionStorage: SessionStorage = {
  async read() {
    const raw = await read(SESSION_KEY);
    if (raw === null) return null;
    let result: unknown;
    try { result = JSON.parse(raw); } catch { throw Error('Your saved session is damaged.'); }
    if (!result || typeof result !== 'object') throw Error('Your saved session is invalid.');
    return result as StoredSession;
  },
  write: async (value) => write(SESSION_KEY, JSON.stringify(value)),
  clear: async () => remove(SESSION_KEY),
  isLogoutPending: async () => (await read(PENDING_KEY)) === 'true',
  setLogoutPending: async (pending) => pending ? write(PENDING_KEY, 'true') : remove(PENDING_KEY),
};
export const operations = new PersistentOperations({ read, write, remove }, {
  hash: (value: string) => Crypto.digestStringAsync(Crypto.CryptoDigestAlgorithm.SHA256, value),
  nonce: () => Crypto.randomUUID(),
});

const configured = (process.env.EXPO_PUBLIC_API_BASE_URL || '').trim();
let configurationError: string | null = null;
let safeUrl = 'https://unconfigured.invalid/api/v1';
try {
  if (!configured) throw new ApiError('CONFIG_ERROR', 'EXPO_PUBLIC_API_BASE_URL must be configured.');
  safeUrl = normalizeUrl(configured);
  if (!__DEV__ && !safeUrl.startsWith('https://')) {
    throw new ApiError('TLS_REQUIRED', 'Release builds require an HTTPS API URL.');
  }
} catch (e) {
  configurationError = e instanceof Error ? e.message : 'Invalid API configuration.';
  safeUrl = 'https://unconfigured.invalid/api/v1';
}
// Protect every request, including anonymous login, password recovery and deep links.
export const api = new ApiClient({
  baseUrl: safeUrl,
  requireHttps: !__DEV__,
  storage: sessionStorage,
  operations,
});
export const apiConfigError: string | null = configurationError;
export const isApiConfigured = configurationError === null;

