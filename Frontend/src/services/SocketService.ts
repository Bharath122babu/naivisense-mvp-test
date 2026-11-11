import { AppState, type AppStateStatus, Platform } from 'react-native';
import { io, Socket } from 'socket.io-client';

export type SocketEventHandlerFn = (data: any) => void;

class SocketService {
  private socket: Socket | null = null;
  private connectedUserId: string | null = null;
  private connectedToken: string | null = null;
  private generation = 0;
  private readonly listeners = new Map<string, Set<SocketEventHandlerFn>>();
  private appStateSubscription: { remove: () => void } | null = null;
  private lastSavedConfig: { baseUrl: string; token: string; userId: string } | null = null;

  constructor() {
    this.setupAppStateListener();
  }

  private setupAppStateListener() {
    this.appStateSubscription = AppState.addEventListener('change', (nextState: AppStateStatus) => {
      if (nextState === 'active') {
        if (this.lastSavedConfig && (!this.socket || !this.socket.connected)) {
          void this.connect(this.lastSavedConfig);
        }
      } else if (nextState === 'background') {
        // Pause socket in background to conserve mobile battery & data
        if (this.socket && Platform.OS !== 'web') {
          this.socket.disconnect();
        }
      }
    });
  }

  get isConnected(): boolean {
    return Boolean(this.socket?.connected);
  }

  async connect(config: { baseUrl: string; token: string; userId: string }): Promise<void> {
    const { baseUrl, token, userId } = config;
    this.lastSavedConfig = config;

    if (
      this.socket &&
      this.socket.connected &&
      this.connectedUserId === userId &&
      this.connectedToken === token
    ) {
      return;
    }

    this.disconnect();
    const currentGeneration = ++this.generation;

    // Derive base origin (e.g., http://localhost:8000 from http://localhost:8000/api/v1)
    const socketUrl = baseUrl.replace(/\/api\/v1\/?$/, '');

    return new Promise<void>((resolve, reject) => {
      const isWeb = Platform.OS === 'web' || typeof window !== 'undefined';
      const candidate: Socket = io(socketUrl, {
        transports: ['websocket'],
        autoConnect: false,
        forceNew: true,
        reconnection: true,
        reconnectionAttempts: Infinity,
        reconnectionDelay: 1000,
        reconnectionDelayMax: 30000,
        timeout: 10000,
        auth: isWeb ? {} : { token },
      });

      this.socket = candidate;

      const isCurrent = () => currentGeneration === this.generation && this.socket === candidate;

      candidate.on('connect', () => {
        if (!isCurrent()) {
          candidate.disconnect();
          return;
        }

        this.connectedUserId = userId;
        this.connectedToken = token;
        candidate.emit('joinRoom', userId);

        this.dispatch('connectionRestored', null);
        resolve();
      });

      candidate.on('disconnect', (reason: string) => {
        if (!isCurrent()) return;
        this.connectedUserId = null;
        this.connectedToken = null;
        if (reason === 'io server disconnect') {
          this.dispatch('authenticationRequired', null);
        }
      });

      candidate.on('reconnect', () => {
        if (!isCurrent()) return;
        candidate.emit('joinRoom', userId);
        this.dispatch('connectionRestored', null);
      });

      candidate.on('connect_error', (err: Error) => {
        if (!isCurrent()) return;
        this.connectedUserId = null;
        this.connectedToken = null;
        this.dispatch('authenticationRequired', null);
        // Do not reject promise on subsequent reconnect errors once started
      });

      // Bind all registered listeners to the new candidate socket
      for (const [event] of this.listeners.entries()) {
        if (event !== 'connectionRestored' && event !== 'authenticationRequired') {
          candidate.on(event, (data: any) => {
            if (isCurrent()) {
              this.dispatch(event, data);
            }
          });
        }
      }

      candidate.connect();
    });
  }

  refreshCredentials(token: string): void {
    if (!this.socket) return;
    this.connectedToken = token;
    const isWeb = Platform.OS === 'web' || typeof window !== 'undefined';
    (this.socket.auth as any) = isWeb ? {} : { token };
    this.socket.disconnect();
    this.socket.connect();
  }

  disconnect(): void {
    this.generation++;
    this.connectedUserId = null;
    this.connectedToken = null;

    const old = this.socket;
    this.socket = null;
    if (old) {
      old.removeAllListeners();
      old.disconnect();
    }
  }

  emit(event: string, data: any): void {
    if (!this.socket || !this.socket.connected) return;
    this.socket.emit(event, data);
  }

  on(event: string, callback: SocketEventHandlerFn): () => void {
    if (!this.listeners.has(event)) {
      this.listeners.set(event, new Set());
      if (this.socket && event !== 'connectionRestored' && event !== 'authenticationRequired') {
        const currentGen = this.generation;
        this.socket.on(event, (data: any) => {
          if (currentGen === this.generation) {
            this.dispatch(event, data);
          }
        });
      }
    }
    this.listeners.get(event)!.add(callback);

    return () => {
      this.off(event, callback);
    };
  }

  off(event: string, callback?: SocketEventHandlerFn): void {
    const handlers = this.listeners.get(event);
    if (!handlers) return;

    if (callback) {
      handlers.delete(callback);
      if (handlers.size === 0) {
        this.listeners.delete(event);
        if (this.socket) {
          this.socket.off(event);
        }
      }
    } else {
      this.listeners.delete(event);
      if (this.socket) {
        this.socket.off(event);
      }
    }
  }

  private dispatch(event: string, data: any): void {
    const handlers = this.listeners.get(event);
    if (handlers) {
      handlers.forEach((fn) => {
        try {
          fn(data);
        } catch (e) {
          console.error(`[SocketService] Error in ${event} handler:`, e);
        }
      });
    }
  }

  dispose(): void {
    this.appStateSubscription?.remove();
    this.appStateSubscription = null;
    this.lastSavedConfig = null;
    this.disconnect();
    this.listeners.clear();
  }
}

export const socketService = new SocketService();
