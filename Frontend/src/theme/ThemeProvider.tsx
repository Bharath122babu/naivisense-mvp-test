import React, { createContext, useContext, useEffect, useMemo, useState } from 'react';
import { AccessibilityInfo } from 'react-native';
import { lightTheme, motion, type DesignTheme } from './tokens';

export interface ThemeContextValue {
  theme: DesignTheme;
  fontsLoaded: boolean;
  prefersReducedMotion: boolean;
  getMotionDuration: (durationMs: number) => number;
}

const ThemeContext = createContext<ThemeContextValue>({
  theme: lightTheme,
  fontsLoaded: false,
  prefersReducedMotion: false,
  getMotionDuration: (durationMs: number) => durationMs,
});

export function useReducedMotion(): boolean {
  const [osReduced, setOsReduced] = useState(false);
  const [webReduced, setWebReduced] = useState<boolean>(() => {
    if (typeof window !== 'undefined' && typeof window.matchMedia === 'function') {
      try {
        return Boolean(window.matchMedia('(prefers-reduced-motion: reduce)').matches);
      } catch {
        return false;
      }
    }
    return false;
  });

  useEffect(() => {
    let active = true;

    if (typeof AccessibilityInfo?.isReduceMotionEnabled === 'function') {
      AccessibilityInfo.isReduceMotionEnabled()
        .then((enabled) => {
          if (active && typeof enabled === 'boolean') {
            setOsReduced(enabled);
          }
        })
        .catch(() => {
          // Safe fallback: leave false when OS accessibility query is unsupported
        });
    }

    const subscription =
      typeof AccessibilityInfo?.addEventListener === 'function'
        ? AccessibilityInfo.addEventListener('reduceMotionChanged', (enabled) => {
            if (active && typeof enabled === 'boolean') {
              setOsReduced(enabled);
            }
          })
        : undefined;

    let mediaQuery: MediaQueryList | null = null;
    const handleMediaChange = (event?: MediaQueryListEvent) => {
      if (!active) return;
      if (typeof event?.matches === 'boolean') {
        setWebReduced(event.matches);
      } else if (mediaQuery) {
        setWebReduced(Boolean(mediaQuery.matches));
      }
    };

    if (typeof window !== 'undefined' && typeof window.matchMedia === 'function') {
      try {
        mediaQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
        setWebReduced(Boolean(mediaQuery.matches));
        if (typeof mediaQuery.addEventListener === 'function') {
          mediaQuery.addEventListener('change', handleMediaChange);
        } else if (typeof mediaQuery.addListener === 'function') {
          mediaQuery.addListener(handleMediaChange);
        }
      } catch {
        mediaQuery = null;
      }
    }

    return () => {
      active = false;
      subscription?.remove?.();
      if (mediaQuery) {
        if (typeof mediaQuery.removeEventListener === 'function') {
          mediaQuery.removeEventListener('change', handleMediaChange);
        } else if (typeof mediaQuery.removeListener === 'function') {
          mediaQuery.removeListener(handleMediaChange);
        }
      }
    };
  }, []);

  return osReduced || webReduced;
}

export function ThemeProvider({
  children,
  theme: providedTheme = lightTheme,
  fontsLoaded = false,
}: {
  children: React.ReactNode;
  theme?: DesignTheme;
  fontsLoaded?: boolean;
}) {
  const prefersReducedMotion = useReducedMotion();

  const value = useMemo<ThemeContextValue>(
    () => ({
      theme: providedTheme,
      fontsLoaded,
      prefersReducedMotion,
      getMotionDuration: (durationMs: number) =>
        motion.resolveDuration(durationMs, prefersReducedMotion),
    }),
    [providedTheme, fontsLoaded, prefersReducedMotion]
  );

  return <ThemeContext.Provider value={value}>{children}</ThemeContext.Provider>;
}

export function useTheme(): ThemeContextValue {
  return useContext(ThemeContext);
}
