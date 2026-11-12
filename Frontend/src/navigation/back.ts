import { useCallback } from 'react';
import { usePathname, useRouter, type Href } from 'expo-router';
import { useAuth } from '../auth/AuthProvider';
import type { Role } from '../data/domain';
import { resolveSafeBackHref } from './config';

export interface BackCapableRouter {
  canGoBack?: () => boolean;
  back: () => void;
  replace: (href: Href) => void;
}

/**
 * Navigates back safely across Native, Web, and Capacitor.
 * If browser/deep-link cold start has no router back stack (`!router.canGoBack()`),
 * replaces cleanly to the parent workflow route instead of no-oping.
 */
export function safeBack(
  router: BackCapableRouter,
  pathname: string,
  role?: Role,
  explicitFallback?: string
): void {
  if (typeof router.canGoBack === 'function' && router.canGoBack()) {
    router.back();
    return;
  }
  const target = explicitFallback || resolveSafeBackHref(pathname, role);
  router.replace(target as Href);
}

/**
 * Hook returning a memoized back navigation callback bound to the current route and role.
 */
export function useSafeBack(explicitFallback?: string): () => void {
  const router = useRouter();
  const pathname = usePathname();
  const { state } = useAuth();
  const role = state.user?.role;

  return useCallback(() => {
    safeBack(router, pathname, role, explicitFallback);
  }, [router, pathname, role, explicitFallback]);
}
