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
  const [reduced, setReduced] = useState(false);

  useEffect(() => {
    let active = true;

    if (typeof AccessibilityInfo?.isReduceMotionEnabled === 'function') {
      AccessibilityInfo.isReduceMotionEnabled()
        .then((enabled) => {
          if (active && typeof enabled === 'boolean') {
            setReduced(enabled);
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
              setReduced(enabled);
            }
          })
        : undefined;

    return () => {
      active = false;
      subscription?.remove?.();
    };
  }, []);

  return reduced;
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
