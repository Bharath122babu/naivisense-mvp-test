import { Platform } from 'react-native';
import * as SecureStore from 'expo-secure-store';
import * as Crypto from 'expo-crypto';
import { ApiClient, ApiError, normalizeUrl, type SessionStorage, type StoredSession } from './client';
import { PersistentOperations } from './operations';

const SESSION_KEY = 'naivisense_mobile_session_v1';
const PENDING_KEY = 'naivisense_mobile_logout_pending_v1';

const isWeb = Platform.OS === 'web' || typeof window !== 'undefined';

const read = async (key: string): Promise<string | null> => {
  if (isWeb && typeof window !== 'undefined' && window.localStorage) {
    try {
      return window.localStorage.getItem(key);
    } catch {
      return null;
    }
  }
  try {
    return await SecureStore.getItemAsync(key);
  } catch {
    return null;
  }
};

const write = async (key: string, value: string): Promise<void> => {
  if (isWeb && typeof window !== 'undefined' && window.localStorage) {
    try {
      window.localStorage.setItem(key, value);
      return;
    } catch {}
  }
  try {
    await SecureStore.setItemAsync(key, value);
  } catch {}
};

const remove = async (key: string): Promise<void> => {
  if (isWeb && typeof window !== 'undefined' && window.localStorage) {
    try {
      window.localStorage.removeItem(key);
      return;
    } catch {}
  }
  try {
    await SecureStore.deleteItemAsync(key);
  } catch {}
};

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

const hash = async (value: string): Promise<string> => {
  try {
    return await Crypto.digestStringAsync(Crypto.CryptoDigestAlgorithm.SHA256, value);
  } catch {
    if (typeof window !== 'undefined' && window.crypto?.subtle) {
      const buffer = new TextEncoder().encode(value);
      const hashBuffer = await window.crypto.subtle.digest('SHA-256', buffer);
      return Array.from(new Uint8Array(hashBuffer)).map(b => b.toString(16).padStart(2, '0')).join('');
    }
    return String(value.length);
  }
};

const nonce = (): string => {
  try {
    if (typeof Crypto.randomUUID === 'function') {
      return Crypto.randomUUID();
    }
  } catch {}
  if (typeof window !== 'undefined' && window.crypto?.randomUUID) {
    return window.crypto.randomUUID();
  }
  return Math.random().toString(36).substring(2) + Date.now().toString(36);
};

export const operations = new PersistentOperations({ read, write, remove }, {
  hash,
  nonce,
});

const isDev = typeof __DEV__ !== 'undefined' ? Boolean(__DEV__) : process.env.NODE_ENV !== 'production';
const configured = (process.env.EXPO_PUBLIC_API_BASE_URL || 'http://localhost:8000/api/v1').trim();
let configurationError: string | null = null;
let safeUrl = 'http://localhost:8000/api/v1';

try {
  if (!configured) throw new ApiError('CONFIG_ERROR', 'EXPO_PUBLIC_API_BASE_URL must be configured.');
  safeUrl = normalizeUrl(configured);
  const isLocal = safeUrl.startsWith('http://localhost') || safeUrl.startsWith('http://127.0.0.1') || safeUrl.startsWith('http://10.0.2.2');
  if (!isDev && !isLocal && !safeUrl.startsWith('https://')) {
    throw new ApiError('TLS_REQUIRED', 'Release builds require an HTTPS API URL.');
  }
} catch (e) {
  configurationError = e instanceof Error ? e.message : 'Invalid API configuration.';
  safeUrl = 'https://unconfigured.invalid/api/v1';
}

// In web browsers, ensure loopback origin matches the window's exact hostname
if (isWeb && typeof window !== 'undefined' && window.location?.hostname) {
  const browserHost = window.location.hostname;
  if ((browserHost === 'localhost' || browserHost === '127.0.0.1') &&
      (safeUrl.includes('localhost') || safeUrl.includes('127.0.0.1'))) {
    safeUrl = safeUrl.replace(/localhost|127\.0\.0\.1/, browserHost);
  }
}

const isLocalhost = safeUrl.startsWith('http://localhost') || safeUrl.startsWith('http://127.0.0.1') || safeUrl.startsWith('http://10.0.2.2');

// Protect every request, including anonymous login, password recovery and deep links.
export const api = new ApiClient({
  baseUrl: safeUrl,
  requireHttps: !isDev && !isLocalhost,
  storage: sessionStorage,
  operations,
});
export const apiConfigError: string | null = configurationError;
export const isApiConfigured = configurationError === null;
