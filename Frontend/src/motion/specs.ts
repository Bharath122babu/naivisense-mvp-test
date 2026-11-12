import { motion } from '../theme/tokens';

/**
 * Pure TypeScript motion specification resolvers.
 * Kept free of React Native runtime imports so all motion contracts
 * stay verifiable in Node contract tests as well as Native, Web, and Capacitor.
 */

export interface ScreenEntranceSpec {
  duration: number;
  translateY: number;
  initialOpacity: number;
}

export function resolveScreenEntranceSpec(prefersReducedMotion: boolean): ScreenEntranceSpec {
  if (prefersReducedMotion) {
    return {
      duration: 0,
      translateY: 0,
      initialOpacity: 1,
    };
  }
  return {
    duration: motion.screen.enterDuration,
    translateY: motion.screen.translateY,
    initialOpacity: 0,
  };
}

export interface PressMotionSpec {
  scale: number;
  pressDuration: number;
  releaseDuration: number;
  animateTransform: boolean;
}

export function resolvePressMotionSpec(
  kind: 'button' | 'card',
  disabled: boolean,
  prefersReducedMotion: boolean
): PressMotionSpec {
  if (disabled || prefersReducedMotion) {
    return {
      scale: 1,
      pressDuration: 0,
      releaseDuration: 0,
      animateTransform: false,
    };
  }
  const source = kind === 'card' ? motion.card : motion.button;
  return {
    scale: source.pressScale,
    pressDuration: source.pressDuration,
    releaseDuration: source.releaseDuration,
    animateTransform: true,
  };
}

export function clampPercentage(value: number): number {
  if (!Number.isFinite(value)) return 0;
  return Math.max(0, Math.min(100, value));
}

export interface ProgressTransitionSpec {
  from: number;
  to: number;
  duration: number;
  changed: boolean;
}

export function resolveProgressTransition(
  previousPct: number,
  nextPct: number,
  prefersReducedMotion: boolean,
  durationMs: number = motion.duration.chart
): ProgressTransitionSpec {
  const from = clampPercentage(previousPct);
  const to = clampPercentage(nextPct);
  const changed = Math.abs(to - from) > 0.001;
  return {
    from,
    to,
    duration: prefersReducedMotion || !changed ? 0 : Math.max(0, durationMs),
    changed,
  };
}

export interface NumericCountTransitionSpec {
  from: number;
  to: number;
  duration: number;
  animate: boolean;
}

export function resolveNumericCountTransition(
  previousValue: number | null,
  nextValue: number | null,
  prefersReducedMotion: boolean
): NumericCountTransitionSpec {
  if (nextValue === null || !Number.isFinite(nextValue)) {
    return { from: 0, to: 0, duration: 0, animate: false };
  }
  const target = Math.round(nextValue);
  if (prefersReducedMotion) {
    return { from: target, to: target, duration: 0, animate: false };
  }
  const from = previousValue !== null && Number.isFinite(previousValue) ? Math.round(previousValue) : 0;
  if (from === target) {
    return { from: target, to: target, duration: 0, animate: false };
  }
  return {
    from,
    to: target,
    duration: 320,
    animate: true,
  };
}

export interface PulseLoopSpec {
  shouldAnimate: boolean;
  minOpacity: number;
  maxOpacity: number;
  halfCycleMs: number;
  staticOpacity: number;
}

export function resolvePulseLoopSpec(
  active: boolean,
  visible: boolean,
  prefersReducedMotion: boolean
): PulseLoopSpec {
  const shouldAnimate = Boolean(active && visible && !prefersReducedMotion);
  return {
    shouldAnimate,
    minOpacity: motion.loading.pulseMinOpacity,
    maxOpacity: motion.loading.pulseMaxOpacity,
    halfCycleMs: Math.round(motion.loading.pulseDuration / 2),
    staticOpacity: 1,
  };
}

export interface ModalMotionSpec {
  enterDuration: number;
  exitDuration: number;
  sheetOffsetY: number;
  dialogScale: number;
}

export function resolveModalMotionSpec(
  variant: 'sheet' | 'dialog',
  isTabletOrDesktop: boolean,
  prefersReducedMotion: boolean
): ModalMotionSpec {
  if (prefersReducedMotion) {
    return {
      enterDuration: 0,
      exitDuration: 0,
      sheetOffsetY: 0,
      dialogScale: 1,
    };
  }
  const useScale = variant === 'dialog' || isTabletOrDesktop;
  return {
    enterDuration: motion.modal.enterDuration,
    exitDuration: motion.modal.exitDuration,
    sheetOffsetY: useScale ? 0 : motion.modal.sheetOffsetY,
    dialogScale: useScale ? motion.modal.dialogScale : 1,
  };
}

export function resolveStackTransitionMode(
  platformOs: string,
  prefersReducedMotion: boolean
): 'none' | 'fade' | 'slide_from_right' {
  if (prefersReducedMotion) return 'none';
  if (platformOs === 'web') return 'fade';
  return 'slide_from_right';
}
