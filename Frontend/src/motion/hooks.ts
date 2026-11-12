import { useEffect, useMemo, useRef, useState } from 'react';
import { Animated, Easing, type ViewStyle } from 'react-native';
import { useReducedMotion } from '../theme/ThemeProvider';
import { motion } from '../theme/tokens';
import {
  clampPercentage,
  resolveNumericCountTransition,
  resolvePressMotionSpec,
  resolveProgressTransition,
  resolvePulseLoopSpec,
  resolveScreenEntranceSpec,
} from './specs';

const EASING_STANDARD = Easing.bezier(...motion.easing.bezier.standard);
const EASING_DECELERATE = Easing.bezier(...motion.easing.bezier.decelerate);

/**
 * Tactile press scale for primary actions and interactive cards.
 * Uses native-driver transform only and disables scaling under reduced motion or disabled state.
 */
export function usePressScale(kind: 'button' | 'card', disabled = false) {
  const prefersReducedMotion = useReducedMotion();
  const scaleAnim = useRef(new Animated.Value(1)).current;
  const spec = useMemo(
    () => resolvePressMotionSpec(kind, disabled, prefersReducedMotion),
    [kind, disabled, prefersReducedMotion]
  );

  useEffect(() => {
    if (!spec.animateTransform) {
      scaleAnim.stopAnimation();
      scaleAnim.setValue(1);
    }
  }, [spec.animateTransform, scaleAnim]);

  useEffect(() => {
    return () => {
      scaleAnim.stopAnimation();
    };
  }, [scaleAnim]);

  const onPressIn = () => {
    if (!spec.animateTransform) return;
    Animated.timing(scaleAnim, {
      toValue: spec.scale,
      duration: spec.pressDuration,
      easing: EASING_STANDARD,
      useNativeDriver: true,
    }).start();
  };

  const onPressOut = () => {
    if (!spec.animateTransform) return;
    Animated.timing(scaleAnim, {
      toValue: 1,
      duration: spec.releaseDuration,
      easing: EASING_DECELERATE,
      useNativeDriver: true,
    }).start();
  };

  const animatedStyle: Animated.WithAnimatedValue<ViewStyle> | undefined = spec.animateTransform
    ? { transform: [{ scale: scaleAnim }] }
    : undefined;

  return { scaleAnim, onPressIn, onPressOut, animatedStyle, prefersReducedMotion };
}

/**
 * Restrained one-shot entrance transition for screen bodies and newly revealed sections.
 * Never replays on minor state re-renders and zeroes translation under reduced motion.
 */
export function useScreenEntrance(enabled = true) {
  const prefersReducedMotion = useReducedMotion();
  const spec = useMemo(
    () => resolveScreenEntranceSpec(prefersReducedMotion || !enabled),
    [prefersReducedMotion, enabled]
  );
  const opacityAnim = useRef(new Animated.Value(spec.initialOpacity)).current;
  const translateYAnim = useRef(new Animated.Value(spec.translateY)).current;
  const hasPlayedRef = useRef(false);

  useEffect(() => {
    if (prefersReducedMotion || !enabled) {
      opacityAnim.stopAnimation();
      translateYAnim.stopAnimation();
      opacityAnim.setValue(1);
      translateYAnim.setValue(0);
      hasPlayedRef.current = true;
      return;
    }

    if (hasPlayedRef.current) {
      opacityAnim.setValue(1);
      translateYAnim.setValue(0);
      return;
    }
    hasPlayedRef.current = true;

    opacityAnim.setValue(0);
    translateYAnim.setValue(spec.translateY);

    const anim = Animated.parallel([
      Animated.timing(opacityAnim, {
        toValue: 1,
        duration: spec.duration,
        easing: EASING_DECELERATE,
        useNativeDriver: true,
      }),
      Animated.timing(translateYAnim, {
        toValue: 0,
        duration: spec.duration,
        easing: EASING_DECELERATE,
        useNativeDriver: true,
      }),
    ]);

    anim.start(({ finished }) => {
      if (!finished) {
        opacityAnim.setValue(1);
        translateYAnim.setValue(0);
      }
    });
    return () => {
      anim.stop();
      opacityAnim.setValue(1);
      translateYAnim.setValue(0);
    };
  }, [enabled, prefersReducedMotion, spec.duration, spec.translateY, opacityAnim, translateYAnim]);

  const animatedStyle: Animated.WithAnimatedValue<ViewStyle> = prefersReducedMotion
    ? {}
    : {
        opacity: opacityAnim,
        transform: [{ translateY: translateYAnim }],
      };

  return { opacityAnim, translateYAnim, animatedStyle, prefersReducedMotion };
}

/**
 * Smooth native-driver progress value (0..1) that preserves previous progress on updates
 * rather than restarting from zero.
 */
export function useAnimatedProgress(
  targetPct: number,
  options?: { durationMs?: number; initialFrom?: 'current' | 'zero' }
) {
  const prefersReducedMotion = useReducedMotion();
  const durationMs = options?.durationMs ?? motion.duration.chart;
  const initialFrom = options?.initialFrom ?? 'current';
  const clampedTarget = clampPercentage(targetPct);
  const startPct = initialFrom === 'zero' && !prefersReducedMotion ? 0 : clampedTarget;
  const progressAnim = useRef(new Animated.Value(startPct / 100)).current;
  const prevPctRef = useRef<number>(startPct);

  useEffect(() => {
    const spec = resolveProgressTransition(
      prevPctRef.current,
      clampedTarget,
      prefersReducedMotion,
      durationMs
    );
    prevPctRef.current = spec.to;

    if (spec.duration === 0) {
      progressAnim.stopAnimation();
      progressAnim.setValue(spec.to / 100);
      return;
    }

    const anim = Animated.timing(progressAnim, {
      toValue: spec.to / 100,
      duration: spec.duration,
      easing: EASING_DECELERATE,
      useNativeDriver: true,
    });
    anim.start();
    return () => {
      anim.stop();
    };
  }, [clampedTarget, durationMs, prefersReducedMotion, progressAnim]);

  return { progressAnim, clampedTarget, prefersReducedMotion };
}

/**
 * Smoothly interpolates numeric progress (0..100) for SVG stroke animations that need numeric values.
 * Cleans up listener and stops animation on unmount or reduced motion.
 */
export function useAnimatedNumericProgress(
  targetPct: number,
  options?: { durationMs?: number; initialFromZero?: boolean }
): number {
  const prefersReducedMotion = useReducedMotion();
  const durationMs = options?.durationMs ?? motion.duration.chart;
  const clamped = clampPercentage(targetPct);
  const startVal = options?.initialFromZero && !prefersReducedMotion ? 0 : clamped;

  const animValue = useRef(new Animated.Value(startVal)).current;
  const prevTargetRef = useRef<number>(startVal);
  const [displayPct, setDisplayPct] = useState<number>(startVal);

  useEffect(() => {
    const listenerId = animValue.addListener(({ value }) => {
      setDisplayPct(value);
    });
    return () => {
      animValue.removeListener(listenerId);
      animValue.stopAnimation();
    };
  }, [animValue]);

  useEffect(() => {
    const spec = resolveProgressTransition(
      prevTargetRef.current,
      clamped,
      prefersReducedMotion,
      durationMs
    );
    prevTargetRef.current = spec.to;

    if (spec.duration === 0) {
      animValue.stopAnimation();
      animValue.setValue(spec.to);
      setDisplayPct(spec.to);
      return;
    }

    const anim = Animated.timing(animValue, {
      toValue: spec.to,
      duration: spec.duration,
      easing: EASING_DECELERATE,
      useNativeDriver: false,
    });
    anim.start();
    return () => {
      anim.stop();
    };
  }, [clamped, durationMs, prefersReducedMotion, animValue]);

  return displayPct;
}

/**
 * Calm numeric counter for aggregate dashboard summary counts ONLY
 * (never used on sensitive decimal clinical diagnostic scores).
 */
export function useAnimatedCount(targetValue: number | null, enabled = true): number | null {
  const prefersReducedMotion = useReducedMotion();
  const prevValueRef = useRef<number | null>(null);
  const animValue = useRef(new Animated.Value(targetValue ?? 0)).current;
  const [displayValue, setDisplayValue] = useState<number | null>(targetValue);

  useEffect(() => {
    const listenerId = animValue.addListener(({ value }) => {
      setDisplayValue(Math.round(value));
    });
    return () => {
      animValue.removeListener(listenerId);
      animValue.stopAnimation();
    };
  }, [animValue]);

  useEffect(() => {
    if (targetValue === null || !Number.isFinite(targetValue)) {
      animValue.stopAnimation();
      prevValueRef.current = null;
      setDisplayValue(null);
      return;
    }

    const spec = resolveNumericCountTransition(
      prevValueRef.current,
      targetValue,
      prefersReducedMotion || !enabled
    );
    prevValueRef.current = spec.to;

    if (!spec.animate || spec.duration === 0) {
      animValue.stopAnimation();
      animValue.setValue(spec.to);
      setDisplayValue(spec.to);
      return;
    }

    animValue.setValue(spec.from);
    const anim = Animated.timing(animValue, {
      toValue: spec.to,
      duration: spec.duration,
      easing: EASING_DECELERATE,
      useNativeDriver: false,
    });
    anim.start();
    return () => {
      anim.stop();
    };
  }, [targetValue, enabled, prefersReducedMotion, animValue]);

  return displayValue;
}

/**
 * Restrained loading shimmer pulse loop for skeletons and gentle AI status cues.
 * Strictly stops when inactive, hidden, unmounted, or when reduced motion is enabled.
 */
export function usePulseOpacity(active: boolean, visible = true) {
  const prefersReducedMotion = useReducedMotion();
  const spec = useMemo(
    () => resolvePulseLoopSpec(active, visible, prefersReducedMotion),
    [active, visible, prefersReducedMotion]
  );
  const opacityAnim = useRef(new Animated.Value(spec.staticOpacity)).current;
  const loopRef = useRef<Animated.CompositeAnimation | null>(null);

  useEffect(() => {
    loopRef.current?.stop();
    loopRef.current = null;

    if (!spec.shouldAnimate) {
      opacityAnim.stopAnimation();
      opacityAnim.setValue(spec.staticOpacity);
      return;
    }

    opacityAnim.setValue(spec.maxOpacity);
    const sequence = Animated.sequence([
      Animated.timing(opacityAnim, {
        toValue: spec.minOpacity,
        duration: spec.halfCycleMs,
        easing: EASING_STANDARD,
        useNativeDriver: true,
      }),
      Animated.timing(opacityAnim, {
        toValue: spec.maxOpacity,
        duration: spec.halfCycleMs,
        easing: EASING_STANDARD,
        useNativeDriver: true,
      }),
    ]);

    const loop = Animated.loop(sequence);
    loopRef.current = loop;
    loop.start();

    return () => {
      loop.stop();
      opacityAnim.stopAnimation();
      loopRef.current = null;
    };
  }, [
    spec.shouldAnimate,
    spec.minOpacity,
    spec.maxOpacity,
    spec.halfCycleMs,
    spec.staticOpacity,
    opacityAnim,
  ]);

  return { opacityAnim, isAnimating: spec.shouldAnimate, prefersReducedMotion };
}

/**
 * Expand/collapse animation driver for clinical accordions and collapsible cards.
 */
export function useExpandableMotion(expanded: boolean) {
  const prefersReducedMotion = useReducedMotion();
  const anim = useRef(new Animated.Value(expanded ? 1 : 0)).current;

  useEffect(() => {
    const duration = motion.resolveDuration(motion.accordion.duration, prefersReducedMotion);
    if (duration === 0) {
      anim.stopAnimation();
      anim.setValue(expanded ? 1 : 0);
      return;
    }

    const timing = Animated.timing(anim, {
      toValue: expanded ? 1 : 0,
      duration,
      easing: EASING_STANDARD,
      useNativeDriver: true,
    });
    timing.start();
    return () => {
      timing.stop();
    };
  }, [expanded, prefersReducedMotion, anim]);

  const chevronRotate = anim.interpolate({
    inputRange: [0, 1],
    outputRange: ['0deg', `${motion.accordion.chevronDegrees}deg`],
  });

  const contentOpacity = anim.interpolate({
    inputRange: [0, 1],
    outputRange: [0.6, 1],
  });

  return { anim, chevronRotate, contentOpacity, prefersReducedMotion };
}
