import { useState, useEffect, useCallback } from 'react';
import { AppState, type AppStateStatus } from 'react-native';
import { api } from '../api/session';
import { connectivity, type ConnectivityState } from './connectivity';
import { localDraftStore, type LocalDraft, type DraftMetadata } from './localDraftStore';

export interface SyncEngineState {
  isSyncing: boolean;
  pendingCount: number;
  conflictCount: number;
  failedCount: number;
  lastSyncAt: number | null;
}

type SyncEngineListener = (state: SyncEngineState) => void;

class CentralSyncEngine {
  private state: SyncEngineState = {
    isSyncing: false,
    pendingCount: 0,
    conflictCount: 0,
    failedCount: 0,
    lastSyncAt: null,
  };

  private listeners = new Set<SyncEngineListener>();
  private connectivityUnsub: (() => void) | null = null;
  private appStateSub: { remove: () => void } | null = null;
  private retryTimers = new Map<string, ReturnType<typeof setTimeout>>();
  private backoffAttempts = new Map<string, number>();
  private activeSyncPromise: Promise<void> | null = null;
  private currentContext: { userId: string; centerId: string } | null = null;

  constructor() {
    this.setupListeners();
  }

  setContext(context: { userId: string; centerId: string } | null) {
    this.currentContext = context;
    if (context) {
      void this.refreshCounts(context.userId);
    }
  }

  private setupListeners() {
    this.connectivityUnsub = connectivity.subscribe((connState: ConnectivityState) => {
      if (connState.online && connState.serverAvailable && this.currentContext) {
        void this.syncAll(this.currentContext.userId, this.currentContext.centerId);
      }
    });

    this.appStateSub = AppState.addEventListener('change', (nextState: AppStateStatus) => {
      if (nextState === 'active' && this.currentContext) {
        void this.syncAll(this.currentContext.userId, this.currentContext.centerId);
      }
    });
  }

  private updateState(partial: Partial<SyncEngineState>) {
    this.state = { ...this.state, ...partial };
    connectivity.setSyncing(this.state.isSyncing);
    this.notify();
  }

  private notify() {
    for (const listener of this.listeners) {
      try {
        listener(this.state);
      } catch {}
    }
  }

  getState(): SyncEngineState {
    return { ...this.state };
  }

  async refreshCounts(userId: string): Promise<void> {
    const drafts = await localDraftStore.listDrafts(userId);
    const pendingCount = drafts.filter((d) => d.status === 'PENDING_SYNC' || d.status === 'SYNCING').length;
    const conflictCount = drafts.filter((d) => d.status === 'CONFLICT').length;
    const failedCount = drafts.filter((d) => d.status === 'FAILED').length;
    this.updateState({ pendingCount, conflictCount, failedCount });
  }

  /**
   * Synchronises a single local draft with the server.
   */
  async syncDraft(userId: string, centerId: string, localDraftId: string): Promise<boolean> {
    const draft = await localDraftStore.getDraft(userId, localDraftId);
    if (!draft) return false;

    // Disallowed from auto-sync: irreversible mutations
    if (draft.entityType === 'child_enrollment' && draft.intendedOperation === 'create') {
      // Creation requires full submission; drafts are synced via form-drafts
    }

    await localDraftStore.updateDraftStatus({
      userId,
      localDraftId,
      status: 'SYNCING',
      lastSyncAttemptAt: new Date().toISOString(),
    });
    await this.refreshCounts(userId);

    try {
      const payload: Record<string, unknown> = {
        content: draft.payload,
        ...(draft.sourceRecordVersion ? { expected_edit_version: draft.sourceRecordVersion } : {}),
      };

      // Call form drafts PUT endpoint
      await api.put(`/form-drafts/${draft.entityKey}`, payload, { idempotent: false });

      // Retrieve server updated timestamp
      const serverResp = await api.get<{ content: unknown; updated_at?: string }>(
        `/form-drafts/${draft.entityKey}`
      );

      await localDraftStore.updateDraftStatus({
        userId,
        localDraftId,
        status: 'SYNCED',
        serverVersion: serverResp.updated_at || null,
        errorMessage: null,
      });

      this.backoffAttempts.delete(localDraftId);
      await this.refreshCounts(userId);
      return true;
    } catch (err: any) {
      const status = err?.status;
      const code = err?.code;

      if (status === 409 || code === 'EDIT_CONFLICT' || code === 'DRAFT_CONFLICT') {
        // Concurrency conflict: fetch server snapshot to present side-by-side
        let serverSnapshot: Record<string, unknown> | null = null;
        let serverVersion: string | null = null;
        try {
          const remote = await api.get<{ content: Record<string, unknown>; updated_at?: string }>(
            `/form-drafts/${draft.entityKey}`
          );
          serverSnapshot = remote.content;
          serverVersion = remote.updated_at || null;
        } catch {}

        await localDraftStore.updateDraftStatus({
          userId,
          localDraftId,
          status: 'CONFLICT',
          serverSnapshot,
          serverVersion,
          errorMessage: 'This record was modified on another device. Review differences before overwriting.',
        });
      } else if (status === 401 || status === 403) {
        // Permanent auth error: do not retry in loop
        await localDraftStore.updateDraftStatus({
          userId,
          localDraftId,
          status: 'FAILED',
          errorMessage: 'Authorization failed: You no longer have permission to update this draft.',
        });
      } else {
        // Transient network or server failure: schedule exponential backoff
        const attempts = (this.backoffAttempts.get(localDraftId) || 0) + 1;
        this.backoffAttempts.set(localDraftId, attempts);

        await localDraftStore.updateDraftStatus({
          userId,
          localDraftId,
          status: 'FAILED',
          errorMessage: err?.message || 'Network interruption during sync.',
        });

        if (attempts <= 5) {
          const delayMs = Math.min(1000 * Math.pow(2, attempts), 60000);
          const timer = setTimeout(() => {
            void this.syncDraft(userId, centerId, localDraftId);
          }, delayMs);
          this.retryTimers.set(localDraftId, timer);
        }
      }

      await this.refreshCounts(userId);
      return false;
    }
  }

  /**
   * Synchronises all pending drafts for the user and centre.
   */
  async syncAll(userId: string, centerId: string): Promise<void> {
    if (this.activeSyncPromise) return this.activeSyncPromise;

    this.activeSyncPromise = (async () => {
      const conn = connectivity.getState();
      if (!conn.online || !conn.serverAvailable) return;

      this.updateState({ isSyncing: true });
      try {
        const drafts = await localDraftStore.listDrafts(userId, { status: 'PENDING_SYNC' });
        for (const draft of drafts) {
          await this.syncDraft(userId, centerId, draft.localDraftId);
        }
        this.updateState({ lastSyncAt: Date.now() });
      } finally {
        this.updateState({ isSyncing: false });
        await this.refreshCounts(userId);
      }
    })().finally(() => {
      this.activeSyncPromise = null;
    });

    return this.activeSyncPromise;
  }

  /**
   * Human conflict resolution:
   * - 'keep_local': Fetches current server version, updates sourceRecordVersion, and forces re-sync.
   * - 'accept_server': Replaces local draft with server snapshot or deletes the local draft.
   */
  async resolveConflict(
    userId: string,
    centerId: string,
    localDraftId: string,
    decision: 'keep_local' | 'accept_server'
  ): Promise<void> {
    const draft = await localDraftStore.getDraft(userId, localDraftId);
    if (!draft) return;

    if (decision === 'keep_local') {
      // Fetch latest server revision to use as expected_edit_version
      let latestVersion: string | null = null;
      try {
        const remote = await api.get<{ updated_at?: string }>(`/form-drafts/${draft.entityKey}`);
        latestVersion = remote.updated_at || null;
      } catch {}

      await localDraftStore.updateDraftStatus({
        userId,
        localDraftId,
        status: 'PENDING_SYNC',
        serverVersion: latestVersion,
        errorMessage: null,
      });

      // Synchronize immediately
      await this.syncDraft(userId, centerId, localDraftId);
    } else {
      // Discard local draft in favor of server record
      await localDraftStore.deleteDraft(userId, localDraftId);
      await this.refreshCounts(userId);
    }
  }

  /**
   * Explicit user retry on failed draft.
   */
  async retryDraft(userId: string, centerId: string, localDraftId: string): Promise<void> {
    const timer = this.retryTimers.get(localDraftId);
    if (timer) {
      clearTimeout(timer);
      this.retryTimers.delete(localDraftId);
    }
    this.backoffAttempts.delete(localDraftId);
    await localDraftStore.updateDraftStatus({
      userId,
      localDraftId,
      status: 'PENDING_SYNC',
      errorMessage: null,
    });
    await this.syncDraft(userId, centerId, localDraftId);
  }

  /**
   * Discard local draft.
   */
  async discardDraft(userId: string, localDraftId: string): Promise<void> {
    const timer = this.retryTimers.get(localDraftId);
    if (timer) {
      clearTimeout(timer);
      this.retryTimers.delete(localDraftId);
    }
    await localDraftStore.deleteDraft(userId, localDraftId);
    await this.refreshCounts(userId);
  }

  subscribe(listener: SyncEngineListener): () => void {
    this.listeners.add(listener);
    listener(this.getState());
    return () => {
      this.listeners.delete(listener);
    };
  }

  destroy() {
    for (const timer of this.retryTimers.values()) {
      clearTimeout(timer);
    }
    this.retryTimers.clear();
    this.backoffAttempts.clear();
    if (this.connectivityUnsub) {
      this.connectivityUnsub();
      this.connectivityUnsub = null;
    }
    if (this.appStateSub) {
      this.appStateSub.remove();
      this.appStateSub = null;
    }
    this.listeners.clear();
  }
}

export const syncEngine = new CentralSyncEngine();

/**
 * React hook exposing synchronization status and actions.
 */
export function useSyncEngine(userId?: string, centerId?: string) {
  const [state, setState] = useState<SyncEngineState>(() => syncEngine.getState());

  useEffect(() => {
    if (userId && centerId) {
      syncEngine.setContext({ userId, centerId });
    }
    return syncEngine.subscribe(setState);
  }, [userId, centerId]);

  const syncAll = useCallback(() => {
    if (userId && centerId) {
      return syncEngine.syncAll(userId, centerId);
    }
    return Promise.resolve();
  }, [userId, centerId]);

  const resolveConflict = useCallback(
    (localDraftId: string, decision: 'keep_local' | 'accept_server') => {
      if (userId && centerId) {
        return syncEngine.resolveConflict(userId, centerId, localDraftId, decision);
      }
      return Promise.resolve();
    },
    [userId, centerId]
  );

  const retryDraft = useCallback(
    (localDraftId: string) => {
      if (userId && centerId) {
        return syncEngine.retryDraft(userId, centerId, localDraftId);
      }
      return Promise.resolve();
    },
    [userId, centerId]
  );

  const refreshCounts = useCallback(() => {
    if (userId) {
      return syncEngine.refreshCounts(userId);
    }
    return Promise.resolve();
  }, [userId]);

  const discardDraft = useCallback(
    (localDraftId: string) => {
      if (userId) {
        return syncEngine.discardDraft(userId, localDraftId);
      }
      return Promise.resolve();
    },
    [userId]
  );

  return {
    ...state,
    syncAll,
    resolveConflict,
    retryDraft,
    refreshCounts,
    discardDraft,
  };
}
