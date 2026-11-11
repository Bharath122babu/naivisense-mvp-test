import React, { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import { api, apiConfigError, isApiConfigured, sessionStorage } from '../api/session';
import { ApiError, asMessage, type StoredSession } from '../api/client';
import { assertValidUser, type User } from '../data/domain';
import { socketService } from '../services/SocketService';

export type AuthStatus = 'boot' | 'authenticated' | 'unauthenticated' | 'unavailable' | 'signOutPending';
export interface AuthState { status: AuthStatus; user: User | null; error: string | null; busy: boolean }
interface AuthContextValue {
  state: AuthState;
  login(phone: string, password: string): Promise<void>;
  logout(): Promise<void>;
  retryLogout(): Promise<void>;
  restore(): Promise<void>;
  changePassword(current: string, next: string): Promise<void>;
  acceptInvitation(token: string, password: string): Promise<void>;
  updateUser(user: User): void;
}
const AuthContext = createContext<AuthContextValue | null>(null);
const initial: AuthState = { status: 'boot', user: null, error: null, busy: false };
interface AuthResult { user: User; accessToken?: string; refreshToken?: string;
  access_token?: string; refresh_token?: string; cookieSession?: boolean }
function sessionFromResponse(payload: AuthResult): StoredSession {
  const accessToken = payload.accessToken ?? payload.access_token;
  const refreshToken = payload.refreshToken ?? payload.refresh_token;
  const userId = assertValidUser(payload.user)._id ?? payload.user.id;
  if (!accessToken || !refreshToken || !userId || payload.cookieSession) {
    throw new ApiError('INVALID_RESPONSE', 'Mobile sign-in requires bearer tokens and a valid user.');
  }
  return { accessToken, refreshToken, userId };
}
export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [state, setState] = useState<AuthState>(initial);
  const restore = useCallback(async () => {
    if (!isApiConfigured) {
      setState({ status: 'unavailable', user: null, busy: false,
        error: apiConfigError || 'Set EXPO_PUBLIC_API_BASE_URL to your reachable FastAPI /api/v1 URL.' });
      return;
    }
    const isDev = typeof __DEV__ !== 'undefined' ? Boolean(__DEV__) : process.env.NODE_ENV !== 'production';
    const isLocal = api.baseUrl.startsWith('http://localhost') || api.baseUrl.startsWith('http://127.0.0.1') || api.baseUrl.startsWith('http://10.0.2.2');
    if (!isDev && !isLocal && !api.baseUrl.startsWith('https://')) {
      setState({ status: 'unavailable', user: null, busy: false,
        error: 'Mobile release builds require an HTTPS backend URL.' });
      return;
    }
    setState(s => ({ ...s, status: 'boot', error: null }));
    try {
      if (await sessionStorage.isLogoutPending()) {
        // Loading a pending session is for *retrying the same logout only*.
        await api.loadSession(true);
        setState({ status: 'signOutPending', user: null, busy: false, error: null });
        return;
      }
      const saved = await api.loadSession();
      if (!saved) {
        setState({ status: 'unauthenticated', user: null, busy: false, error: null });
        return;
      }
      const user = assertValidUser(await api.get<unknown>('/auth/me'));
      if ((user._id ?? user.id) !== saved.userId) throw new ApiError('ACCOUNT_CHANGED', 'Stored identity does not match the server.');
      setState({ status: 'authenticated', user, busy: false, error: null });
    } catch (e) {
      if (e instanceof ApiError && e.code === 'SIGN_OUT_PENDING') {
        setState({ status: 'signOutPending', user: null, busy: false, error: null });
      } else if (e instanceof ApiError && e.code === 'UNAUTHORIZED') {
        try { await api.clearSession(); }
        catch { setState({ status: 'unavailable', user: null, busy: false,
          error: 'Saved session could not be cleared. Please restart the app.' }); return; }
        setState({ status: 'unauthenticated', user: null, busy: false, error: null });
      } else {
        setState({ status: 'unavailable', user: null, busy: false, error: asMessage(e) });
      }
    }
  }, []);
  useEffect(() => {
    api.setRevokedHandler(() => setState({ status: 'unauthenticated', user: null, error: null, busy: false }));
    void restore();
    return () => { api.setRevokedHandler(undefined); };
  }, [restore]);

  // Maintain real-time socket connection parity with Flutter
  useEffect(() => {
    if (state.status === 'authenticated' && state.user) {
      void (async () => {
        try {
          const saved = await api.loadSession();
          if (saved && saved.accessToken) {
            await socketService.connect({
              baseUrl: api.baseUrl,
              token: saved.accessToken,
              userId: state.user!._id ?? state.user!.id,
            });
          }
        } catch {}
      })();
    } else {
      socketService.disconnect();
    }
  }, [state.status, state.user]);

  const setBusy = (busy: boolean) => setState(s => ({ ...s, busy, error: busy ? null : s.error }));
  const login = useCallback(async (phone: string, password: string) => {
    if (await sessionStorage.isLogoutPending()) throw new ApiError('SIGN_OUT_PENDING', 'Complete the pending sign-out first.');
    setBusy(true);
    try {
      const payload = await api.post<AuthResult>('/auth/login', { phone, password }, { auth: false });
      const saved = sessionFromResponse(payload);
      const verifiedUser = assertValidUser(payload.user);
      await api.saveSession(saved);
      setState({ status: 'authenticated', user: verifiedUser, busy: false, error: null });
    } catch (e) {
      setState({ status: 'unauthenticated', user: null, busy: false, error: asMessage(e) });
      throw e;
    }
  }, []);
  const retryLogout = useCallback(async () => {
    setBusy(true);
    try {
      if (!api.isSignedIn) {
        const saved = await api.loadSession(true);
        // No stored credentials means there is no server session to revoke.
        // Clear the local pending flag instead of trapping a never-signed-in
        // device in a permanent sign-out pending state.
        if (!saved) {
          await sessionStorage.setLogoutPending(false);
          setState({ status: 'unauthenticated', user: null, busy: false, error: null });
          return;
        }
      }
      try { await api.post('/auth/logout', undefined, { idempotent: false }); }
      catch (e) { if (!(e instanceof ApiError && e.status === 401)) throw e; }
      await api.clearSession();
      await sessionStorage.setLogoutPending(false);
      setState({ status: 'unauthenticated', user: null, busy: false, error: null });
    } catch (e) {
      setState({ status: 'signOutPending', user: null, busy: false, error: asMessage(e) });
      throw e;
    }
  }, []);
  const logout = useCallback(async () => {
    await sessionStorage.setLogoutPending(true);
    setState(s => ({ ...s, status: 'signOutPending', busy: true, error: null }));
    return retryLogout();
  }, [retryLogout]);
  const replaceFromAuth = async (payload: AuthResult) => {
    const saved = sessionFromResponse(payload);
    const verifiedUser = assertValidUser(payload.user);
    await api.saveSession(saved);
    setState({ status: 'authenticated', user: verifiedUser, busy: false, error: null });
  };
  const changePassword = useCallback(async (current: string, next: string) => {
    setBusy(true);
    try {
      const payload = await api.post<AuthResult>('/auth/change-password', { current_password: current, new_password: next });
      await replaceFromAuth(payload);
    } catch (e) { setBusy(false); throw e; }
  }, []);
  const acceptInvitation = useCallback(async (token: string, password: string) => {
    setBusy(true);
    try {
      const payload = await api.post<AuthResult>('/auth/accept-invite', { token, password }, { auth: false });
      await replaceFromAuth(payload);
    } catch (e) { setBusy(false); throw e; }
  }, []);
  const updateUser = useCallback((user: User) => setState(s => ({ ...s, user: assertValidUser(user) })), []);
  const value = useMemo<AuthContextValue>(() => ({ state, login, logout, retryLogout, restore, changePassword, acceptInvitation, updateUser }),
    [state, login, logout, retryLogout, restore, changePassword, acceptInvitation, updateUser]);
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}
export function useAuth(): AuthContextValue {
  const context = useContext(AuthContext);
  if (!context) throw new Error('useAuth requires AuthProvider');
  return context;
}
