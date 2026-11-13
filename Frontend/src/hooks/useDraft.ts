import { useState, useEffect, useCallback, useMemo } from 'react';
import { useAuth } from '../auth/AuthProvider';
import {
  localDraftStore,
  type LocalDraft,
  type DraftEntityType,
  type DraftStatus,
} from '../services/localDraftStore';
import { syncEngine } from '../services/syncEngine';
import { connectivity } from '../services/connectivity';

export interface UseDraftOptions<T> {
  entityType: DraftEntityType;
  entityKey: string;
  childId?: string | null;
  initialPayload?: T;
  sourceRecordVersion?: string | null;
  autoSync?: boolean;
}

export function useDraft<T = Record<string, unknown>>({
  entityType,
  entityKey,
  childId,
  initialPayload,
  sourceRecordVersion,
  autoSync = true,
}: UseDraftOptions<T>) {
  const { state: authState } = useAuth();
  const userId = authState.user?._id;
  const centerId = authState.user?.center_id || userId;

  const [draft, setDraft] = useState<LocalDraft<T> | null>(null);
  const [isSaving, setIsSaving] = useState(false);
  const [loading, setLoading] = useState(true);

  // Load draft on mount
  useEffect(() => {
    let active = true;
    (async () => {
      if (!userId) {
        setLoading(false);
        return;
      }
      try {
        const existing = await localDraftStore.getDraft<T>(userId, entityKey);
        if (active) {
          if (existing) {
            setDraft(existing);
          } else if (initialPayload) {
            setDraft({
              localDraftId: 'pending_' + Date.now(),
              accountId: userId,
              centerId: centerId || '',
              childId: childId || null,
              entityType,
              entityKey,
              localVersion: 0,
              createdAt: new Date().toISOString(),
              updatedAt: new Date().toISOString(),
              status: 'LOCAL_ONLY',
              intendedOperation: 'update',
              payload: initialPayload,
              idempotencyKey: 'idemp_' + Date.now(),
            });
          }
        }
      } finally {
        if (active) setLoading(false);
      }
    })();
    return () => {
      active = false;
    };
  }, [userId, centerId, entityKey, entityType, childId, initialPayload]);

  // Save draft locally and queue or trigger sync
  const saveDraft = useCallback(
    async (payload: T, intendedOperation: 'create' | 'update' | 'patch' = 'update') => {
      if (!userId || !centerId) return;
      setIsSaving(true);
      try {
        const saved = await localDraftStore.saveDraft<T>({
          accountId: userId,
          centerId,
          childId: childId || null,
          entityType,
          entityKey,
          payload,
          intendedOperation,
          sourceRecordVersion: sourceRecordVersion || draft?.sourceRecordVersion,
          status: 'PENDING_SYNC',
          localDraftId: draft?.localDraftId,
        });

        setDraft(saved);

        // If online and autoSync is enabled, trigger immediate sync
        const conn = connectivity.getState();
        if (autoSync && conn.online && conn.serverAvailable) {
          void syncEngine.syncDraft(userId, centerId, saved.localDraftId).then((success) => {
            if (success) {
              setDraft((prev) => (prev ? { ...prev, status: 'SYNCED' } : null));
            }
          });
        }
      } finally {
        setIsSaving(false);
      }
    },
    [userId, centerId, childId, entityType, entityKey, sourceRecordVersion, draft?.sourceRecordVersion, draft?.localDraftId, autoSync]
  );

  // Discard draft
  const discardDraft = useCallback(async () => {
    if (!userId || !draft) return;
    await syncEngine.discardDraft(userId, draft.localDraftId);
    setDraft(null);
  }, [userId, draft]);

  // Explicit sync now
  const syncNow = useCallback(async (): Promise<boolean> => {
    if (!userId || !centerId || !draft) return false;
    const success = await syncEngine.syncDraft(userId, centerId, draft.localDraftId);
    if (success) {
      setDraft((prev) => (prev ? { ...prev, status: 'SYNCED' } : null));
    }
    return success;
  }, [userId, centerId, draft]);

  // User-facing feedback text
  const lastSavedText = useMemo(() => {
    if (!draft) return '';
    switch (draft.status) {
      case 'SYNCED':
        return 'Synchronised with server';
      case 'SYNCING':
        return 'Synchronising...';
      case 'PENDING_SYNC':
        return 'Saved on this device — Waiting for connection';
      case 'CONFLICT':
        return 'Changes need your review (Server Conflict)';
      case 'FAILED':
        return 'Sync failed — Saved locally on this device';
      case 'LOCAL_ONLY':
      default:
        return 'Saved on this device';
    }
  }, [draft]);

  return {
    draft,
    status: draft?.status || ('LOCAL_ONLY' as DraftStatus),
    isSaving,
    loading,
    saveDraft,
    discardDraft,
    syncNow,
    lastSavedText,
    hasConflict: draft?.status === 'CONFLICT',
  };
}
