import React from 'react';
import {
  Animated,
  Pressable,
  StyleSheet,
  Text,
  View,
  type StyleProp,
  type ViewStyle,
} from 'react-native';
import { usePressScale } from '../../motion/hooks';
import {
  borders,
  colors,
  layout,
  radius,
  shadow,
  space,
  typographyStyles,
} from '../../theme/tokens';
import { Icon, type IconName } from '../Icons';
import { StatusBadge, Tag, type Tone } from './BadgeAndIdentity';
import {
  resolveStatusBadgeSpec,
  type CardVariant,
  type ClinicalStatus,
} from './specs';
import { styles } from './styles';

export type SurfaceLevel = 'canvas' | 'base' | 'secondary' | 'softTeal' | 'elevated';

export interface SurfaceProps {
  children: React.ReactNode;
  level?: SurfaceLevel;
  bordered?: boolean;
  padding?: 'none' | 'compact' | 'default';
  style?: StyleProp<ViewStyle>;
}

/** Foundational Surface container separating elevation/surface tone cleanly */
export function Surface({
  children,
  level = 'base',
  bordered = true,
  padding = 'default',
  style,
}: SurfaceProps) {
  const levelStyle: ViewStyle =
    level === 'canvas'
      ? { backgroundColor: colors.background }
      : level === 'secondary'
        ? { backgroundColor: colors.surfaceSecondary }
        : level === 'softTeal'
          ? { backgroundColor: colors.surfaceSoftTeal }
          : level === 'elevated'
            ? { backgroundColor: colors.surfaceElevated, ...shadow.md }
            : { backgroundColor: colors.surface, ...shadow.sm };

  const padStyle: ViewStyle =
    padding === 'none'
      ? { padding: 0 }
      : padding === 'compact'
        ? { padding: layout.cardPaddingCompact }
        : { padding: layout.cardPadding };

  return (
    <View
      style={[
        localStyles.surfaceBase,
        levelStyle,
        bordered && { borderWidth: borders.thin, borderColor: colors.border },
        padStyle,
        style,
      ]}
    >
      {children}
    </View>
  );
}

export interface CardProps {
  variant?: CardVariant;
  children?: React.ReactNode;
  title?: string;
  subtitle?: string;
  description?: string;
  eyebrow?: string;
  leading?: React.ReactNode;
  leadingIcon?: IconName;
  trailing?: React.ReactNode;
  footer?: React.ReactNode;
  onPress?: () => void;
  disabled?: boolean;
  padding?: 'none' | 'compact' | 'default';
  // Metric variant props
  metricValue?: string | number;
  metricUnit?: string;
  metricDelta?: string;
  deltaTone?: Tone;
  // Status variant props
  status?: ClinicalStatus | string;
  statusLabel?: string;
  // Clinical accent option
  clinicalCategoryAccent?: boolean;
  accessibilityLabel?: string;
  style?: StyleProp<ViewStyle>;
}

/**
 * Unified NaiviSense Card System.
 * Supports standard, interactive, metric, information, clinical, and status cards
 * with clean light surfaces, subtle borders, restrained elevation, and consistent radius.
 */
export function Card({
  variant = 'standard',
  children,
  title,
  subtitle,
  description,
  eyebrow,
  leading,
  leadingIcon,
  trailing,
  footer,
  onPress,
  disabled = false,
  padding = 'default',
  metricValue,
  metricUnit,
  metricDelta,
  deltaTone = 'teal',
  status,
  statusLabel,
  clinicalCategoryAccent = false,
  accessibilityLabel,
  style,
}: CardProps) {
  const { onPressIn, onPressOut, animatedStyle, prefersReducedMotion } = usePressScale(
    'card',
    Boolean(disabled || !onPress)
  );

  const statusSpec = status ? resolveStatusBadgeSpec(status) : null;
  const clinicalAccentColor = clinicalCategoryAccent
    ? colors.clinicalCategory
    : colors.accent;

  const variantContainerStyle: ViewStyle = (() => {
    switch (variant) {
      case 'information':
        return {
          backgroundColor: colors.surfaceSecondary,
          borderColor: colors.primaryBorder,
          ...shadow.none,
        };
      case 'clinical':
        return {
          backgroundColor: colors.surface,
          borderColor: colors.border,
          borderLeftWidth: 3,
          borderLeftColor: clinicalAccentColor,
        };
      case 'status':
        return {
          backgroundColor: colors.surface,
          borderColor: statusSpec?.borderColor ?? colors.border,
          borderLeftWidth: 3,
          borderLeftColor: statusSpec?.textColor ?? colors.primary,
        };
      case 'metric':
      case 'interactive':
      case 'standard':
      default:
        return {};
    }
  })();

  const paddingStyle: ViewStyle =
    padding === 'none'
      ? { padding: 0 }
      : padding === 'compact'
        ? { padding: layout.cardPaddingCompact }
        : {};

  const resolvedLeading =
    leading ??
    (leadingIcon ? (
      <View
        style={[
          localStyles.leadingIconBox,
          variant === 'clinical' && {
            backgroundColor: clinicalCategoryAccent
              ? colors.clinicalCategoryPale
              : colors.surfaceSoftTeal,
          },
          variant === 'information' && { backgroundColor: colors.surface },
          variant === 'status' && statusSpec && { backgroundColor: statusSpec.backgroundColor },
        ]}
      >
        <Icon
          name={leadingIcon}
          size={18}
          color={
            variant === 'status' && statusSpec
              ? statusSpec.textColor
              : variant === 'clinical'
                ? clinicalAccentColor
                : colors.primary
          }
        />
      </View>
    ) : null);

  const hasHeader = Boolean(
    eyebrow || title || subtitle || resolvedLeading || trailing || (variant === 'status' && status) || variant === 'interactive'
  );

  const bodyContent = (
    <>
      {hasHeader ? (
        <View style={localStyles.headerRow}>
          {resolvedLeading}
          <View style={localStyles.headerTextCol}>
            {eyebrow ? (
              <Text
                style={[
                  localStyles.eyebrow,
                  variant === 'clinical' && { color: clinicalAccentColor },
                ]}
                numberOfLines={1}
              >
                {eyebrow.toUpperCase()}
              </Text>
            ) : null}
            {title ? (
              <Text style={localStyles.cardTitle} numberOfLines={2}>
                {title}
              </Text>
            ) : null}
            {subtitle ? (
              <Text style={localStyles.cardSubtitle} numberOfLines={2}>
                {subtitle}
              </Text>
            ) : null}
          </View>
          {variant === 'status' && status && !trailing ? (
            <StatusBadge status={status} label={statusLabel} size="compact" />
          ) : null}
          {trailing}
          {variant === 'interactive' && !trailing && onPress ? (
            <Icon name="chevron-right" size={18} color={colors.textSecondary} />
          ) : null}
        </View>
      ) : null}

      {variant === 'metric' && metricValue !== undefined ? (
        <View style={[localStyles.metricRow, hasHeader && { marginTop: space.sm }]}>
          <Text style={localStyles.metricValue}>{metricValue}</Text>
          {metricUnit ? <Text style={localStyles.metricUnit}>{metricUnit}</Text> : null}
          {metricDelta ? (
            <View style={localStyles.metricDeltaWrap}>
              <Tag tone={deltaTone} size="compact">
                {metricDelta}
              </Tag>
            </View>
          ) : null}
        </View>
      ) : null}

      {description ? (
        <Text style={[localStyles.description, hasHeader && { marginTop: space.sm }]}>
          {description}
        </Text>
      ) : null}

      {children ? (
        <View style={hasHeader || description || metricValue !== undefined ? { marginTop: space.sm } : undefined}>
          {children}
        </View>
      ) : null}

      {footer ? <View style={localStyles.footer}>{footer}</View> : null}
    </>
  );

  if (onPress) {
    const flattenedStyle = StyleSheet.flatten(style);
    const wrapperFlex =
      flattenedStyle && typeof flattenedStyle.flex === 'number'
        ? { flex: flattenedStyle.flex }
        : undefined;

    return (
      <Animated.View style={[wrapperFlex, animatedStyle]}>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={accessibilityLabel ?? title}
          accessibilityState={{ disabled }}
          disabled={disabled}
          onPressIn={onPressIn}
          onPressOut={onPressOut}
          onPress={onPress}
          style={({ pressed }) => [
            styles.panel,
            variantContainerStyle,
            paddingStyle,
            disabled && { opacity: 0.55 },
            pressed &&
              !disabled &&
              (prefersReducedMotion
                ? localStyles.interactivePressedReduced
                : localStyles.interactivePressed),
            style,
          ]}
        >
          {bodyContent}
        </Pressable>
      </Animated.View>
    );
  }

  return (
    <View style={[styles.panel, variantContainerStyle, paddingStyle, style]}>
      {bodyContent}
    </View>
  );
}

/** Backward-compatible Panel wrapper preserving existing `default | elevated | subtle | primary` variants */
export function Panel({
  children,
  style,
  onPress,
  variant = 'default',
}: {
  children: React.ReactNode;
  style?: StyleProp<ViewStyle>;
  onPress?: () => void;
  variant?: 'default' | 'elevated' | 'subtle' | 'primary';
}) {
  const { onPressIn, onPressOut, animatedStyle, prefersReducedMotion } = usePressScale(
    'card',
    !onPress
  );
  const panelStyle = [
    styles.panel,
    variant === 'elevated' && styles.panelElevated,
    variant === 'subtle' && styles.panelSubtle,
    variant === 'primary' && styles.panelPrimary,
    style,
  ];

  if (onPress) {
    const flattenedStyle = StyleSheet.flatten(style);
    const wrapperFlex =
      flattenedStyle && typeof flattenedStyle.flex === 'number'
        ? { flex: flattenedStyle.flex }
        : undefined;

    return (
      <Animated.View style={[wrapperFlex, animatedStyle]}>
        <Pressable
          accessibilityRole="button"
          onPressIn={onPressIn}
          onPressOut={onPressOut}
          onPress={onPress}
          style={({ pressed }) => [
            ...panelStyle,
            pressed && (prefersReducedMotion ? styles.pressedReducedMotion : styles.pressedState),
          ]}
        >
          {children}
        </Pressable>
      </Animated.View>
    );
  }
  return <View style={panelStyle}>{children}</View>;
}

const localStyles = StyleSheet.create({
  surfaceBase: {
    borderRadius: radius.card,
  },
  headerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
  },
  headerTextCol: {
    flex: 1,
    minWidth: 0,
  },
  leadingIconBox: {
    width: 38,
    height: 38,
    borderRadius: radius.sm,
    backgroundColor: colors.surfaceSecondary,
    justifyContent: 'center',
    alignItems: 'center',
  },
  eyebrow: {
    ...typographyStyles.label,
    fontSize: 10,
    color: colors.accent,
    marginBottom: 2,
  },
  cardTitle: {
    ...typographyStyles.cardTitle,
  },
  cardSubtitle: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  description: {
    ...typographyStyles.bodySecondary,
  },
  metricRow: {
    flexDirection: 'row',
    alignItems: 'baseline',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  metricValue: {
    ...typographyStyles.numericData,
    fontSize: 24,
    lineHeight: 30,
  },
  metricUnit: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  metricDeltaWrap: {
    marginLeft: 'auto',
  },
  footer: {
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  interactivePressed: {
    backgroundColor: colors.background,
    borderColor: colors.primaryBorder,
  },
  interactivePressedReduced: {
    backgroundColor: colors.background,
  },
});
