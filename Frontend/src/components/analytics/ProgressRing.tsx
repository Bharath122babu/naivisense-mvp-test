import React from 'react';
import { StyleSheet, Text, View, type StyleProp, type ViewStyle } from 'react-native';
import Svg, { Circle } from 'react-native-svg';
import { useAnimatedNumericProgress } from '../../motion/hooks';
import { colors, motion, space, typography, typographyStyles } from '../../theme/tokens';
import type { DashboardTone } from '../dashboards/helpers';

export interface ProgressRingProps {
  percentage: number | null | undefined;
  label: string;
  caption?: string;
  tone?: DashboardTone;
  size?: number;
  strokeWidth?: number;
  style?: StyleProp<ViewStyle>;
}

const TONE_COLOR_MAP: Record<DashboardTone, string> = {
  blue: colors.primary,
  teal: colors.accent,
  green: colors.success,
  amber: colors.warning,
  red: colors.error,
  neutral: colors.textMuted,
  purple: colors.clinicalCategory,
};

/**
 * Crisp clinical SVG progress ring for genuine percentages (adherence, completion,
 * or normalized composite scores). Displays "—" instead of a fabricated 0% when null.
 */
export function ProgressRing({
  percentage,
  label,
  caption,
  tone = 'teal',
  size = 84,
  strokeWidth = 7,
  style,
}: ProgressRingProps) {
  const hasValue = typeof percentage === 'number' && Number.isFinite(percentage);
  const clamped = hasValue ? Math.min(100, Math.max(0, Math.round(percentage))) : 0;
  const animatedPct = useAnimatedNumericProgress(hasValue ? clamped : 0, {
    durationMs: motion.duration.chart,
    initialFromZero: true,
  });

  const half = size / 2;
  const r = Math.max(8, half - strokeWidth / 2 - 1);
  const circumference = 2 * Math.PI * r;
  const renderedPct = hasValue ? animatedPct : 0;
  const strokeDashoffset = hasValue ? circumference * (1 - renderedPct / 100) : circumference;
  const strokeColor = hasValue ? TONE_COLOR_MAP[tone] : colors.borderStrong;

  return (
    <View
      accessibilityRole="progressbar"
      accessibilityLabel={label}
      accessibilityValue={hasValue ? { min: 0, max: 100, now: clamped } : undefined}
      style={[localStyles.root, style]}
    >
      <View style={[localStyles.ringWrap, { width: size, height: size }]}>
        <Svg width={size} height={size} viewBox={`0 0 ${size} ${size}`}>
          <Circle
            cx={half}
            cy={half}
            r={r}
            stroke={colors.surfaceSecondary}
            strokeWidth={strokeWidth}
            fill="none"
          />
          {hasValue && clamped > 0 ? (
            <Circle
              cx={half}
              cy={half}
              r={r}
              stroke={strokeColor}
              strokeWidth={strokeWidth}
              fill="none"
              strokeDasharray={`${circumference} ${circumference}`}
              strokeDashoffset={strokeDashoffset}
              strokeLinecap="round"
              transform={`rotate(-90 ${half} ${half})`}
            />
          ) : null}
        </Svg>
        <View style={localStyles.centerOverlay} pointerEvents="none">
          <Text
            style={[
              localStyles.valueText,
              size < 74 && localStyles.valueTextCompact,
              !hasValue && localStyles.valueMuted,
            ]}
          >
            {hasValue ? `${clamped}%` : '—'}
          </Text>
        </View>
      </View>

      <Text style={localStyles.label} numberOfLines={2}>
        {label}
      </Text>
      {caption ? (
        <Text style={localStyles.caption} numberOfLines={2}>
          {caption}
        </Text>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  root: {
    alignItems: 'center',
    gap: 4,
    flex: 1,
    minWidth: 88,
  },
  ringWrap: {
    position: 'relative',
    alignItems: 'center',
    justifyContent: 'center',
  },
  centerOverlay: {
    position: 'absolute',
    inset: 0,
    alignItems: 'center',
    justifyContent: 'center',
  },
  valueText: {
    ...typographyStyles.numericData,
    fontSize: typography.size.titleSm,
    color: colors.primary,
  },
  valueTextCompact: {
    fontSize: typography.size.body,
  },
  valueMuted: {
    color: colors.textMuted,
  },
  label: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
    textAlign: 'center',
    marginTop: 2,
  },
  caption: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
    textAlign: 'center',
    paddingHorizontal: space.xxs,
  },
});
