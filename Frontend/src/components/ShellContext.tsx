import React, { createContext, useContext } from 'react';

export interface ShellHeaderOverride {
  title: string;
  subtitle?: string;
  eyebrow?: string;
  onBack?: () => void;
  rightAction?: React.ReactNode;
}

export interface ShellLayoutValue {
  insideShell: boolean;
  hasTopHeader: boolean;
  hasBottomNav: boolean;
  isTablet: boolean;
  registerHeaderOverride: (id: string, override: ShellHeaderOverride) => void;
  clearHeaderOverride: (id: string) => void;
}

const NOOP = () => {};

export const ShellLayoutContext = createContext<ShellLayoutValue>({
  insideShell: false,
  hasTopHeader: false,
  hasBottomNav: false,
  isTablet: false,
  registerHeaderOverride: NOOP,
  clearHeaderOverride: NOOP,
});

export function useShellLayout(): ShellLayoutValue {
  return useContext(ShellLayoutContext);
}
