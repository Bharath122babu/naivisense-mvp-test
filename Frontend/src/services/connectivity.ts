import { useEffect, useState } from 'react';
import { AppState, type AppStateStatus, Platform } from 'react-native';
import { checkBackendReady } from '../api/connectivity';

export interface ConnectivityState {
  online: boolean;
  networkConnected: boolean;
  serverAvailable: boolean;
  syncing: boolean;
  lastCheckedAt: number | null;
}

type ConnectivityListener = (state: ConnectivityState) => void;

class CentralConnectivityService {
  private state: ConnectivityState = {
    online: true,
    networkConnected: true,
    serverAvailable: true,
    syncing: false,
    lastCheckedAt: null,
  };

  private listeners = new Set<ConnectivityListener>();
  private appStateSubscription: { remove: () => void } | null = null;
  private intervalTimer: ReturnType<typeof setInterval> | null = null;
  private inFlightCheck: Promise<ConnectivityState> | null = null;
  private apiBaseUrl: string = 'http://localhost:8000/api/v1';

  constructor() {
    this.setupListeners();
    // Default check interval: 30 seconds (conservative, non-aggressive)
    this.intervalTimer = setInterval(() => {
      void this.checkNow();
    }, 30000);
  }

  setApiBaseUrl(url: string) {
    this.apiBaseUrl = url;
  }

  private setupListeners() {
    if (typeof window !== 'undefined' && window.addEventListener) {
      window.addEventListener('online', this.handleNetworkOnline);
      window.addEventListener('offline', this.handleNetworkOffline);
    }

    this.appStateSubscription = AppState.addEventListener('change', (nextState: AppStateStatus) => {
      if (nextState === 'active') {
        void this.checkNow();
      }
    });
  }

  private handleNetworkOnline = () => {
    this.updateState({ networkConnected: true });
    // Immediate verification of actual backend availability
    void this.checkNow();
  };

  private handleNetworkOffline = () => {
    this.updateState({
      networkConnected: false,
      serverAvailable: false,
      online: false,
    });
  };

  private updateState(partial: Partial<ConnectivityState>) {
    const next = { ...this.state, ...partial };
    // Device is considered fully online only if both network and backend are verified
    next.online = next.networkConnected && next.serverAvailable;
    this.state = next;
    this.notify();
  }

  private notify() {
    for (const listener of this.listeners) {
      try {
        listener(this.state);
      } catch {}
    }
  }

  getState(): ConnectivityState {
    return { ...this.state };
  }

  setSyncing(syncing: boolean) {
    this.updateState({ syncing });
  }

  async checkNow(): Promise<ConnectivityState> {
    if (this.inFlightCheck) return this.inFlightCheck;

    this.inFlightCheck = (async () => {
      let isServerUp = false;
      const isNetworkUp =
        typeof navigator !== 'undefined' && 'onLine' in navigator ? Boolean(navigator.onLine) : true;

      if (isNetworkUp) {
        try {
          await checkBackendReady(this.apiBaseUrl);
          isServerUp = true;
        } catch {
          isServerUp = false;
        }
      }

      this.updateState({
        networkConnected: isNetworkUp,
        serverAvailable: isServerUp,
        lastCheckedAt: Date.now(),
      });

      return this.getState();
    })().finally(() => {
      this.inFlightCheck = null;
    });

    return this.inFlightCheck;
  }

  subscribe(listener: ConnectivityListener): () => void {
    this.listeners.add(listener);
    listener(this.getState());
    return () => {
      this.listeners.delete(listener);
    };
  }

  destroy() {
    if (this.intervalTimer) {
      clearInterval(this.intervalTimer);
      this.intervalTimer = null;
    }
    if (typeof window !== 'undefined' && window.removeEventListener) {
      window.removeEventListener('online', this.handleNetworkOnline);
      window.removeEventListener('offline', this.handleNetworkOffline);
    }
    if (this.appStateSubscription) {
      this.appStateSubscription.remove();
      this.appStateSubscription = null;
    }
    this.listeners.clear();
  }
}

export const connectivity = new CentralConnectivityService();

/** React hook for live network and backend readiness */
export function useConnectivity(): ConnectivityState {
  const [state, setState] = useState<ConnectivityState>(() => connectivity.getState());

  useEffect(() => {
    return connectivity.subscribe(setState);
  }, []);

  return state;
}
