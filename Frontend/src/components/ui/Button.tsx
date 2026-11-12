import React, { useState } from 'react';
import {
  ActivityIndicator,
  Animated,
  Pressable,
  StyleSheet,
  Text,
  View,
  type StyleProp,
  type TextStyle,
  type ViewStyle,
} from 'react-native';
import { usePressScale } from '../../motion/hooks';
import { colors, componentDimensions } from '../../theme/tokens';
import { Icon, type IconName } from '../Icons';
import {
  resolveButtonGeometry,
  type ButtonSize,
  type ButtonVariant,
} from './specs';
import { styles } from './styles';

export interface ButtonProps {
  label: string;
  onPress: () => void;
  variant?: ButtonVariant;
  size?: ButtonSize;
  loading?: boolean;
  busy?: boolean;
  disabled?: boolean;
  successConfirmed?: boolean;
  leadingIcon?: IconName;
  trailingIcon?: IconName;
  fullWidth?: boolean;
  accessibilityLabel?: string;
  accessibilityHint?: string;
  style?: StyleProp<ViewStyle>;
}

/**
 * Reusable Button system across NaiviSense.
 * Supports primary (Clinical Teal), secondary, outline, ghost, and destructive variants
 * with tactile GPU press scaling, layout-stable loading state, and duplicate-submit protection.
 */
export function Button({
  label,
  onPress,
  variant = 'primary',
  size = 'medium',
  loading = false,
  busy = false,
  disabled = false,
  successConfirmed = false,
  leadingIcon,
  trailingIcon,
  fullWidth = true,
  accessibilityLabel,
  accessibilityHint,
  style,
}: ButtonProps) {
  const [focused, setFocused] = useState(false);

  const isLoading = Boolean(loading || busy);
  const inactive = Boolean(disabled || isLoading);
  const { onPressIn, onPressOut, animatedStyle, prefersReducedMotion } = usePressScale(
    'button',
    inactive
  );
  const geometry = resolveButtonGeometry(size);

  let containerVariantStyle: ViewStyle = styles.button;
  let textVariantStyle: TextStyle = styles.buttonText;
  let contentColor: string = colors.accentForeground;

  switch (variant) {
    case 'secondary':
      containerVariantStyle = styles.buttonSecondary;
      textVariantStyle = styles.buttonSecondaryText;
      contentColor = colors.primary;
      break;
    case 'outline':
      containerVariantStyle = styles.buttonOutline;
      textVariantStyle = styles.buttonOutlineText;
      contentColor = colors.primary;
      break;
    case 'ghost':
      containerVariantStyle = styles.buttonGhost;
      textVariantStyle = styles.buttonGhostText;
      contentColor = colors.primary;
      break;
    case 'destructive':
      containerVariantStyle = styles.buttonDanger;
      textVariantStyle = styles.buttonDangerText;
      contentColor = colors.errorForeground;
      break;
    case 'primary':
    default:
      containerVariantStyle = styles.button;
      textVariantStyle = styles.buttonText;
      contentColor = colors.accentForeground;
      break;
  }

  const sizeStyle: ViewStyle =
    size === 'small'
      ? styles.buttonCompact
      : size === 'large'
        ? styles.buttonLarge
        : {};

  const sizeTextStyle: TextStyle =
    size === 'small'
      ? styles.buttonTextCompact
      : size === 'large'
        ? styles.buttonTextLarge
        : {};

  const flattenedStyle = StyleSheet.flatten(style);
  const wrapperFlex =
    flattenedStyle && typeof flattenedStyle.flex === 'number'
      ? { flex: flattenedStyle.flex }
      : undefined;

  const resolvedLeadingIcon = successConfirmed && !isLoading ? 'check-circle' : leadingIcon;

  return (
    <Animated.View
      style={[
        !fullWidth && localStyles.inlineSelfStart,
        wrapperFlex,
        animatedStyle,
      ]}
    >
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={accessibilityLabel ?? label}
        accessibilityHint={accessibilityHint}
        accessibilityState={{ disabled: inactive, busy: isLoading }}
        disabled={inactive}
        hitSlop={
          geometry.hitSlopVertical > 0
            ? {
                top: geometry.hitSlopVertical,
                bottom: geometry.hitSlopVertical,
                left: 0,
                right: 0,
              }
            : undefined
        }
        onFocus={() => setFocused(true)}
        onBlur={() => setFocused(false)}
        onPressIn={onPressIn}
        onPressOut={onPressOut}
        onPress={() => {
          if (!inactive) {
            onPress();
          }
        }}
        style={({ pressed }) => [
          containerVariantStyle,
          sizeStyle,
          !fullWidth && localStyles.inlineSelfStart,
          focused && styles.buttonFocused,
          inactive && styles.buttonDisabled,
          pressed && !inactive && (prefersReducedMotion ? styles.pressedReducedMotion : styles.pressedState),
          style,
        ]}
      >
        <View style={localStyles.contentShell}>
          <View
            style={[styles.buttonInner, isLoading && localStyles.hiddenWhileLoading]}
            pointerEvents={isLoading ? 'none' : 'auto'}
          >
            {resolvedLeadingIcon ? (
              <Icon name={resolvedLeadingIcon} size={geometry.iconSize} color={contentColor} />
            ) : null}
            <Text style={[textVariantStyle, sizeTextStyle]} numberOfLines={1}>
              {label}
            </Text>
            {trailingIcon && !successConfirmed ? (
              <Icon name={trailingIcon} size={geometry.iconSize} color={contentColor} />
            ) : null}
          </View>
          {isLoading ? (
            <View style={localStyles.spinnerOverlay} pointerEvents="none">
              <ActivityIndicator color={contentColor} size="small" />
            </View>
          ) : null}
        </View>
      </Pressable>
    </Animated.View>
  );
}

/**
 * Backward-compatible Action button preserving existing screen props.
 */
export interface ActionProps {
  label: string;
  onPress: () => void;
  busy?: boolean;
  disabled?: boolean;
  secondary?: boolean;
  danger?: boolean;
  outline?: boolean;
  ghost?: boolean;
  compact?: boolean;
  icon?: IconName;
  trailingIcon?: IconName;
  accessibilityLabel?: string;
  style?: StyleProp<ViewStyle>;
}

export function Action({
  label,
  onPress,
  busy,
  disabled,
  secondary,
  danger,
  outline,
  ghost,
  compact,
  icon,
  trailingIcon,
  accessibilityLabel,
  style,
}: ActionProps) {
  const variant: ButtonVariant = danger
    ? 'destructive'
    : secondary
      ? 'secondary'
      : outline
        ? 'outline'
        : ghost
          ? 'ghost'
          : 'primary';

  return (
    <Button
      label={label}
      onPress={onPress}
      variant={variant}
      size={compact ? 'small' : 'medium'}
      loading={busy}
      disabled={disabled}
      leadingIcon={icon}
      trailingIcon={trailingIcon}
      accessibilityLabel={accessibilityLabel}
      style={style}
    />
  );
}

export type IconButtonVariant =
  | 'standard'
  | 'circular'
  | 'compact'
  | 'destructive'
  | 'ghost'
  | 'filled'
  | 'tinted';

export interface IconButtonProps {
  name: IconName;
  onPress: () => void;
  accessibilityLabel: string;
  accessibilityHint?: string;
  size?: number;
  color?: string;
  variant?: IconButtonVariant;
  disabled?: boolean;
  loading?: boolean;
  style?: StyleProp<ViewStyle>;
}

/**
 * Accessible IconButton system supporting standard, circular, compact, destructive,
 * ghost, filled, and tinted variants with >= 44px touch targets.
 */
export function IconButton({
  name,
  onPress,
  accessibilityLabel,
  accessibilityHint,
  size = componentDimensions.iconSize.md,
  color: customColor,
  variant = 'ghost',
  disabled = false,
  loading = false,
  style,
}: IconButtonProps) {
  const [focused, setFocused] = useState(false);
  const inactive = Boolean(disabled || loading);
  const { onPressIn, onPressOut, animatedStyle, prefersReducedMotion } = usePressScale(
    'button',
    inactive
  );

  const iconColor =
    customColor ?? (variant === 'destructive' ? colors.error : colors.textSecondary);

  const variantStyle =
    variant === 'circular'
      ? styles.iconButtonCircular
      : variant === 'standard' || variant === 'filled'
        ? styles.iconButtonFilled
        : variant === 'tinted'
          ? styles.iconButtonTinted
          : variant === 'destructive'
            ? styles.iconButtonDestructive
            : undefined;

  const isCompact = variant === 'compact';

  return (
    <Animated.View style={animatedStyle}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={accessibilityLabel}
        accessibilityHint={accessibilityHint}
        accessibilityState={{ disabled: inactive, busy: loading }}
        disabled={inactive}
        hitSlop={isCompact ? { top: 4, bottom: 4, left: 4, right: 4 } : undefined}
        onFocus={() => setFocused(true)}
        onBlur={() => setFocused(false)}
        onPressIn={onPressIn}
        onPressOut={onPressOut}
        onPress={() => {
          if (!inactive) {
            onPress();
          }
        }}
        style={({ pressed }) => [
          styles.iconButton,
          isCompact && styles.iconButtonCompact,
          variantStyle,
          focused && styles.buttonFocused,
          inactive && styles.buttonDisabled,
          pressed && !inactive && (prefersReducedMotion ? styles.pressedReducedMotion : styles.pressedState),
          style,
        ]}
      >
        {loading ? (
          <ActivityIndicator color={iconColor} size="small" />
        ) : (
          <Icon name={name} size={isCompact ? 16 : size} color={iconColor} />
        )}
      </Pressable>
    </Animated.View>
  );
}

const localStyles = StyleSheet.create({
  inlineSelfStart: {
    alignSelf: 'flex-start',
  },
  contentShell: {
    position: 'relative',
    justifyContent: 'center',
    alignItems: 'center',
  },
  hiddenWhileLoading: {
    opacity: 0,
  },
  spinnerOverlay: {
    position: 'absolute',
    top: 0,
    right: 0,
    bottom: 0,
    left: 0,
    justifyContent: 'center',
    alignItems: 'center',
  },
});
