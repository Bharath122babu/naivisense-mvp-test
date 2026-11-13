import { Platform } from 'react-native';
import * as SecureStore from 'expo-secure-store';
import * as Crypto from 'expo-crypto';

export type DraftStatus =
  | 'LOCAL_ONLY'
  | 'PENDING_SYNC'
  | 'SYNCING'
  | 'SYNCED'
  | 'CONFLICT'
  | 'FAILED'
  | 'CANCELLED';

export type DraftEntityType =
  | 'session_notes'
  | 'assessment'
  | 'parent_alert'
  | 'clinical_observation'
  | 'home_plan'
  | 'diet_plan'
  | 'child_enrollment'
  | 'concern_draft';

export interface LocalDraft<T = Record<string, unknown>> {
  localDraftId: string;
  accountId: string;
  centerId: string;
  childId?: string | null;
  entityType: DraftEntityType;
  entityKey: string;
  localVersion: number;
  createdAt: string;
  updatedAt: string;
  lastSyncAttemptAt?: string | null;
  status: DraftStatus;
  intendedOperation: 'create' | 'update' | 'patch';
  sourceRecordVersion?: string | null;
  payload: T;
  serverSnapshot?: Record<string, unknown> | null;
  serverVersion?: string | null;
  errorMessage?: string | null;
  idempotencyKey: string;
}

export interface DraftMetadata {
  localDraftId: string;
  accountId: string;
  centerId: string;
  childId?: string | null;
  entityType: DraftEntityType;
  entityKey: string;
  localVersion: number;
  createdAt: string;
  updatedAt: string;
  status: DraftStatus;
  sourceRecordVersion?: string | null;
  serverVersion?: string | null;
  errorMessage?: string | null;
}

const isWeb = Platform.OS === 'web' || typeof window !== 'undefined';
const DRAFT_INDEX_PREFIX = 'ns_draft_idx_v1_';
const DRAFT_PAYLOAD_PREFIX = 'ns_draft_pay_v1_';
const DEVICE_KEY_NAME = 'ns_device_encryption_key_v1';

// -------------------------------------------------------------
// Encryption Helpers (AES-GCM-256 for Web/Capacitor WebView)
// -------------------------------------------------------------
async function getOrCreateEncryptionKey(): Promise<CryptoKey | string> {
  if (isWeb && typeof window !== 'undefined' && window.crypto?.subtle) {
    let raw = window.sessionStorage?.getItem(DEVICE_KEY_NAME);
    if (!raw) {
      const generated = window.crypto.getRandomValues(new Uint8Array(32));
      raw = Array.from(generated).map((b) => b.toString(16).padStart(2, '0')).join('');
      try {
        window.sessionStorage?.setItem(DEVICE_KEY_NAME, raw);
      } catch {}
    }
    const keyBytes = new Uint8Array(raw.match(/.{1,2}/g)?.map((byte) => parseInt(byte, 16)) || []);
    return await window.crypto.subtle.importKey(
      'raw',
      keyBytes,
      { name: 'AES-GCM' },
      false,
      ['encrypt', 'decrypt']
    );
  }
  return 'native-keystore';
}

async function encryptPayload(data: unknown): Promise<string> {
  const jsonString = JSON.stringify(data);
  if (isWeb && typeof window !== 'undefined' && window.crypto?.subtle) {
    const key = (await getOrCreateEncryptionKey()) as CryptoKey;
    const iv = window.crypto.getRandomValues(new Uint8Array(12));
    const encoded = new TextEncoder().encode(jsonString);
    const cipherBuffer = await window.crypto.subtle.encrypt(
      { name: 'AES-GCM', iv },
      key,
      encoded
    );
    const cipherBytes = new Uint8Array(cipherBuffer);
    const combined = new Uint8Array(iv.length + cipherBytes.length);
    combined.set(iv);
    combined.set(cipherBytes, iv.length);
    return Array.from(combined).map((b) => b.toString(16).padStart(2, '0')).join('');
  }
  // Native fallback via base64 / SecureStore
  return jsonString;
}

async function decryptPayload(cipherHex: string): Promise<any> {
  if (isWeb && typeof window !== 'undefined' && window.crypto?.subtle) {
    const key = (await getOrCreateEncryptionKey()) as CryptoKey;
    const combined = new Uint8Array(cipherHex.match(/.{1,2}/g)?.map((byte) => parseInt(byte, 16)) || []);
    const iv = combined.slice(0, 12);
    const ciphertext = combined.slice(12);
    const decryptedBuffer = await window.crypto.subtle.decrypt(
      { name: 'AES-GCM', iv },
      key,
      ciphertext
    );
    const jsonString = new TextDecoder().decode(decryptedBuffer);
    return JSON.parse(jsonString);
  }
  return JSON.parse(cipherHex);
}

// -------------------------------------------------------------
// Storage Primitives
// -------------------------------------------------------------
const storage = {
  async read(key: string): Promise<string | null> {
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
  },

  async write(key: string, value: string): Promise<void> {
    if (isWeb && typeof window !== 'undefined' && window.localStorage) {
      try {
        window.localStorage.setItem(key, value);
        return;
      } catch {}
    }
    try {
      await SecureStore.setItemAsync(key, value);
    } catch {}
  },

  async remove(key: string): Promise<void> {
    if (isWeb && typeof window !== 'undefined' && window.localStorage) {
      try {
        window.localStorage.removeItem(key);
        return;
      } catch {}
    }
    try {
      await SecureStore.deleteItemAsync(key);
    } catch {}
  },
};

// -------------------------------------------------------------
// Central Local Draft Store
// -------------------------------------------------------------
export class LocalDraftStore {
  private generateId(): string {
    try {
      if (typeof Crypto.randomUUID === 'function') {
        return Crypto.randomUUID();
      }
    } catch {}
    return 'draft_' + Math.random().toString(36).slice(2) + Date.now().toString(36);
  }

  private indexKey(userId: string): string {
    return `${DRAFT_INDEX_PREFIX}${userId}`;
  }

  private payloadKey(draftId: string): string {
    return `${DRAFT_PAYLOAD_PREFIX}${draftId}`;
  }

  private async getIndex(userId: string): Promise<DraftMetadata[]> {
    const raw = await storage.read(this.indexKey(userId));
    if (!raw) return [];
    try {
      const parsed = JSON.parse(raw);
      return Array.isArray(parsed) ? parsed : [];
    } catch {
      return [];
    }
  }

  private async saveIndex(userId: string, index: DraftMetadata[]): Promise<void> {
    await storage.write(this.indexKey(userId), JSON.stringify(index));
  }

  /**
   * Save or update a local draft.
   * Encrypts the payload and updates the user index.
   */
  async saveDraft<T = Record<string, unknown>>(params: {
    accountId: string;
    centerId: string;
    childId?: string | null;
    entityType: DraftEntityType;
    entityKey: string;
    payload: T;
    intendedOperation?: 'create' | 'update' | 'patch';
    sourceRecordVersion?: string | null;
    status?: DraftStatus;
    localDraftId?: string;
  }): Promise<LocalDraft<T>> {
    const {
      accountId,
      centerId,
      childId,
      entityType,
      entityKey,
      payload,
      intendedOperation = 'update',
      sourceRecordVersion = null,
      status = 'PENDING_SYNC',
    } = params;

    const index = await this.getIndex(accountId);
    const existingMeta = index.find(
      (m) => (params.localDraftId && m.localDraftId === params.localDraftId) || m.entityKey === entityKey
    );

    const now = new Date().toISOString();
    const draftId = existingMeta?.localDraftId || params.localDraftId || this.generateId();
    const localVersion = (existingMeta?.localVersion || 0) + 1;

    // Encrypt payload before saving
    const encryptedPayload = await encryptPayload(payload);
    await storage.write(this.payloadKey(draftId), encryptedPayload);

    const meta: DraftMetadata = {
      localDraftId: draftId,
      accountId,
      centerId,
      childId: childId || null,
      entityType,
      entityKey,
      localVersion,
      createdAt: existingMeta?.createdAt || now,
      updatedAt: now,
      status,
      sourceRecordVersion: sourceRecordVersion ?? existingMeta?.sourceRecordVersion ?? null,
      serverVersion: existingMeta?.serverVersion ?? null,
      errorMessage: null,
    };

    const nextIndex = index.filter((m) => m.localDraftId !== draftId);
    nextIndex.unshift(meta);
    await this.saveIndex(accountId, nextIndex);

    return {
      ...meta,
      intendedOperation,
      payload,
      idempotencyKey: this.generateId(),
    };
  }

  /**
   * Retrieve a draft by ID or entityKey.
   */
  async getDraft<T = Record<string, unknown>>(
    userId: string,
    keyOrId: string
  ): Promise<LocalDraft<T> | null> {
    const index = await this.getIndex(userId);
    const meta = index.find((m) => m.localDraftId === keyOrId || m.entityKey === keyOrId);
    if (!meta) return null;

    const encrypted = await storage.read(this.payloadKey(meta.localDraftId));
    if (!encrypted) return null;

    try {
      const payload = (await decryptPayload(encrypted)) as T;
      return {
        ...meta,
        intendedOperation: 'update',
        payload,
        idempotencyKey: meta.localDraftId,
      };
    } catch {
      return null;
    }
  }

  /**
   * List all drafts for the authenticated user.
   */
  async listDrafts(
    userId: string,
    filter?: { status?: DraftStatus; entityType?: DraftEntityType; childId?: string }
  ): Promise<DraftMetadata[]> {
    let index = await this.getIndex(userId);

    // Filter out expired drafts (> 30 days old)
    const thirtyDaysAgo = Date.now() - 30 * 24 * 60 * 60 * 1000;
    const valid = index.filter((m) => {
      const updatedTime = new Date(m.updatedAt).getTime();
      return !Number.isNaN(updatedTime) && updatedTime > thirtyDaysAgo;
    });

    if (valid.length !== index.length) {
      await this.saveIndex(userId, valid);
      index = valid;
    }

    if (filter?.status) {
      index = index.filter((m) => m.status === filter.status);
    }
    if (filter?.entityType) {
      index = index.filter((m) => m.entityType === filter.entityType);
    }
    if (filter?.childId) {
      index = index.filter((m) => m.childId === filter.childId);
    }

    return index;
  }

  /**
   * Update status, server snapshot, or error on an existing draft.
   */
  async updateDraftStatus(params: {
    userId: string;
    localDraftId: string;
    status: DraftStatus;
    serverVersion?: string | null;
    serverSnapshot?: Record<string, unknown> | null;
    errorMessage?: string | null;
    lastSyncAttemptAt?: string;
  }): Promise<void> {
    const { userId, localDraftId, status, serverVersion, errorMessage } = params;
    const index = await this.getIndex(userId);
    const item = index.find((m) => m.localDraftId === localDraftId);
    if (!item) return;

    item.status = status;
    if (serverVersion !== undefined) item.serverVersion = serverVersion;
    if (errorMessage !== undefined) item.errorMessage = errorMessage;
    item.updatedAt = new Date().toISOString();

    await this.saveIndex(userId, index);
  }

  /**
   * Delete a local draft.
   */
  async deleteDraft(userId: string, localDraftId: string): Promise<void> {
    const index = await this.getIndex(userId);
    const nextIndex = index.filter((m) => m.localDraftId !== localDraftId);
    await this.saveIndex(userId, nextIndex);
    await storage.remove(this.payloadKey(localDraftId));
  }

  /**
   * Clear all drafts for a user (called upon logout or account switch).
   */
  async clearUserDrafts(userId: string): Promise<void> {
    const index = await this.getIndex(userId);
    for (const item of index) {
      await storage.remove(this.payloadKey(item.localDraftId));
    }
    await storage.remove(this.indexKey(userId));
  }
}

export const localDraftStore = new LocalDraftStore();
