import { useCallback, useEffect, useRef, useState } from 'react';
import { asMessage } from '../api/client';
import { useAuth } from '../auth/AuthProvider';
import { remoteIdentityScope } from '../lib/dataScope';
import { socketService } from '../services/SocketService';
export interface RemoteState<T> { data: T | null; loading: boolean; error: string | null; reload(): Promise<void> }
/** Remount on auth identity change to ensure no records leak between accounts. */
export function useRemote<T>(load: () => Promise<T>, deps: readonly unknown[] = []): RemoteState<T> {
  const { state } = useAuth();
  const scope = remoteIdentityScope(state.status, state.user?._id ?? state.user?.id, state.user?.center_id, state.user?.role);
  const scopedDeps = [...deps, scope];
  const [data, setData] = useState<T | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const mounted = useRef(true);
  const generation = useRef(0);
  const debounceTimer = useRef<any>(null);
  const settledDeps = useRef<readonly unknown[]>([...scopedDeps]);
  const dependenciesChanged = scopedDeps.length !== settledDeps.current.length ||
    scopedDeps.some((value, index) => !Object.is(value, settledDeps.current[index]));
  useEffect(() => { mounted.current = true; return () => { mounted.current = false; generation.current++; }; }, []);
  const reload = useCallback(async () => {
    const id = ++generation.current;
    setLoading(true); setError(null); setData(null);
    if (state.status !== 'authenticated') { setLoading(false); return; }
    try {
      const result = await load();
      if (mounted.current && id === generation.current) setData(result);
    } catch (e) {
      if (mounted.current && id === generation.current) setError(asMessage(e));
    } finally {
      if (mounted.current && id === generation.current) setLoading(false);
    }
  // Depend on stable primitive values only. Avoid inline objects/functions from render.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, scopedDeps);
  useEffect(() => {
    settledDeps.current = [...scopedDeps];
    void reload();
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [reload]);

  // Real-time synchronization: listen for server updates matching Flutter
  useEffect(() => {
    if (state.status !== 'authenticated') return;

    const onDataChanged = () => {
      if (debounceTimer.current) clearTimeout(debounceTimer.current);
      debounceTimer.current = setTimeout(() => {
        if (mounted.current) void reload();
      }, 1500);
    };

    const unsubDataChanged = socketService.on('dataChanged', onDataChanged);
    const unsubSessionUpdated = socketService.on('sessionUpdated', () => {
      if (mounted.current) void reload();
    });
    const unsubConnectionRestored = socketService.on('connectionRestored', () => {
      if (mounted.current) void reload();
    });

    return () => {
      if (debounceTimer.current) clearTimeout(debounceTimer.current);
      unsubDataChanged();
      unsubSessionUpdated();
      unsubConnectionRestored();
    };
  }, [state.status, reload]);
  // Mask old account/record data synchronously, before the new effect executes.
  return { data: dependenciesChanged ? null : data, loading: dependenciesChanged || loading,
    error: dependenciesChanged ? null : error, reload };
}
