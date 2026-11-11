import React, { useState } from 'react';
import {
  ActivityIndicator,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
  type KeyboardTypeOptions,
  type StyleProp,
  type TextStyle,
  type ViewStyle,
} from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { color, round, shadow, space, typography } from '../theme/tokens';
import { Icon, type IconName } from './Icons';

/** Screen container with safe-area support and responsive max-width */
export function Screen({
  children,
  refreshControl,
  inset = true,
  style,
}: {
  children: React.ReactNode;
  refreshControl?: React.ReactElement;
  inset?: boolean;
  style?: StyleProp<ViewStyle>;
}) {
  return (
    <SafeAreaView style={[styles.root, style]} edges={inset ? ['top', 'left', 'right'] : ['left', 'right']}>
      <ScrollView
        contentContainerStyle={styles.scrollContent}
        keyboardShouldPersistTaps="handled"
        refreshControl={refreshControl}
        showsVerticalScrollIndicator={false}
      >
        <View style={styles.responsiveInner}>{children}</View>
      </ScrollView>
    </SafeAreaView>
  );
}

/** Professional App Header with back navigation and actions */
export function AppHeader({
  title,
  subtitle,
  onBack,
  rightAction,
}: {
  title: string;
  subtitle?: string;
  onBack?: () => void;
  rightAction?: React.ReactNode;
}) {
  return (
    <View style={styles.appHeader}>
      <View style={styles.appHeaderLeft}>
        {onBack ? (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Go back"
            onPress={onBack}
            style={({ pressed }) => [styles.backButton, pressed && styles.pressedState]}
          >
            <Icon name="arrow-left" size={20} color={color.ink} />
          </Pressable>
        ) : null}
        <View style={{ flex: 1 }}>
          <Text accessibilityRole="header" style={styles.appHeaderTitle} numberOfLines={1}>
            {title}
          </Text>
          {subtitle ? (
            <Text style={styles.appHeaderSubtitle} numberOfLines={1}>
              {subtitle}
            </Text>
          ) : null}
        </View>
      </View>
      {rightAction ? <View style={styles.appHeaderRight}>{rightAction}</View> : null}
    </View>
  );
}

/** Page header / hero heading */
export function Heading({
  eyebrow,
  title,
  description,
  badge,
}: {
  eyebrow?: string;
  title: string;
  description?: string;
  badge?: React.ReactNode;
}) {
  return (
    <View style={styles.headingContainer}>
      <View style={styles.headingTopRow}>
        {eyebrow ? <Text style={styles.eyebrow}>{eyebrow.toUpperCase()}</Text> : null}
        {badge}
      </View>
      <Text accessibilityRole="header" style={styles.title}>
        {title}
      </Text>
      {description ? <Text style={styles.body}>{description}</Text> : null}
    </View>
  );
}

/** Section heading with count chip and optional trailing action */
export function SectionHeading({
  children,
  count,
  actionLabel,
  onAction,
  style,
}: {
  children: React.ReactNode;
  count?: number;
  actionLabel?: string;
  onAction?: () => void;
  style?: StyleProp<ViewStyle>;
}) {
  return (
    <View style={[styles.sectionHeading, style]}>
      <View style={styles.sectionHeadingLeft}>
        <Text accessibilityRole="header" style={styles.sectionTitle}>
          {children}
        </Text>
        {typeof count === 'number' ? (
          <View style={styles.countBadge}>
            <Text style={styles.countText}>{count}</Text>
          </View>
        ) : null}
      </View>
      {actionLabel && onAction ? (
        <Pressable
          accessibilityRole="button"
          onPress={onAction}
          style={({ pressed }) => [styles.sectionActionBtn, pressed && styles.pressedState]}
        >
          <Text style={styles.sectionActionText}>{actionLabel}</Text>
          <Icon name="chevron-right" size={14} color={color.primary} />
        </Pressable>
      ) : null}
    </View>
  );
}

/** Card panel with refined clinical elevation and clean border */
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
  const panelStyle = [
    styles.panel,
    variant === 'elevated' && styles.panelElevated,
    variant === 'subtle' && styles.panelSubtle,
    variant === 'primary' && styles.panelPrimary,
    style,
  ];

  if (onPress) {
    return (
      <Pressable
        accessibilityRole="button"
        onPress={onPress}
        style={({ pressed }) => [...panelStyle, pressed && styles.pressedState]}
      >
        {children}
      </Pressable>
    );
  }
  return <View style={panelStyle}>{children}</View>;
}

/** Clean key-value item with clinical typography */
export function Labeled({
  label,
  value,
  note,
  icon,
}: {
  label: string;
  value: React.ReactNode;
  note?: string;
  icon?: IconName;
}) {
  return (
    <View style={styles.labeledContainer}>
      <View style={styles.labeledHeader}>
        {icon ? <Icon name={icon} size={12} color={color.inkMuted} /> : null}
        <Text style={styles.label}>{label}</Text>
      </View>
      <Text style={styles.value}>{value || 'Not provided'}</Text>
      {note ? <Text style={styles.small}>{note}</Text> : null}
    </View>
  );
}

export type Tone = 'blue' | 'green' | 'teal' | 'red' | 'amber' | 'neutral' | 'purple';

/** Status Badge / Tag */
export function Tag({
  children,
  tone = 'blue',
  size = 'regular',
}: {
  children: React.ReactNode;
  tone?: Tone;
  size?: 'compact' | 'regular';
}) {
  const bgMap: Record<Tone, string> = {
    blue: color.primaryPale,
    green: color.successPale,
    teal: color.tealPale,
    red: color.dangerPale,
    amber: color.warningPale,
    neutral: color.bgSubtle,
    purple: '#F3E8FF',
  };
  const fgMap: Record<Tone, string> = {
    blue: color.primary,
    green: color.success,
    teal: color.teal,
    red: color.danger,
    amber: color.warning,
    neutral: color.inkSecondary,
    purple: '#7E22CE',
  };
  const borderMap: Record<Tone, string> = {
    blue: color.primaryBorder,
    green: color.successBorder,
    teal: color.tealBorder,
    red: color.dangerBorder,
    amber: color.warningBorder,
    neutral: color.divider,
    purple: '#E9D5FF',
  };

  return (
    <View
      style={[
        styles.tagRoot,
        {
          backgroundColor: bgMap[tone],
          borderColor: borderMap[tone],
          paddingVertical: size === 'compact' ? 3 : 5,
          paddingHorizontal: size === 'compact' ? 8 : 11,
        },
      ]}
    >
      <Text
        style={[
          styles.tagText,
          { color: fgMap[tone], fontSize: size === 'compact' ? 10 : 11 },
        ]}
      >
        {children}
      </Text>
    </View>
  );
}

/** Interactive action button with primary, secondary, outline, danger and icon variants */
export function Action({
  label,
  onPress,
  busy,
  disabled,
  secondary,
  danger,
  outline,
  compact,
  icon,
  style,
}: {
  label: string;
  onPress: () => void;
  busy?: boolean;
  disabled?: boolean;
  secondary?: boolean;
  danger?: boolean;
  outline?: boolean;
  compact?: boolean;
  icon?: IconName;
  style?: StyleProp<ViewStyle>;
}) {
  const inactive = disabled || busy;

  let btnStyle: ViewStyle = styles.button;
  let textStyle: TextStyle = styles.buttonText;
  let spinnerColor = '#FFFFFF';
  let iconColor = '#FFFFFF';

  if (secondary) {
    btnStyle = styles.buttonSecondary;
    textStyle = styles.buttonSecondaryText;
    spinnerColor = color.primary;
    iconColor = color.primary;
  } else if (outline) {
    btnStyle = styles.buttonOutline;
    textStyle = styles.buttonOutlineText;
    spinnerColor = color.primary;
    iconColor = color.primary;
  } else if (danger) {
    btnStyle = styles.buttonDanger;
    textStyle = styles.buttonDangerText;
    spinnerColor = '#FFFFFF';
    iconColor = '#FFFFFF';
  }

  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled: inactive, busy: !!busy }}
      disabled={inactive}
      onPress={onPress}
      style={({ pressed }) => [
        btnStyle,
        compact && styles.buttonCompact,
        inactive && styles.buttonDisabled,
        pressed && styles.pressedState,
        style,
      ]}
    >
      {busy ? (
        <ActivityIndicator color={spinnerColor} size="small" />
      ) : (
        <View style={styles.buttonInner}>
          {icon ? <Icon name={icon} size={compact ? 15 : 18} color={iconColor} /> : null}
          <Text style={[textStyle, compact && styles.buttonTextCompact]}>{label}</Text>
        </View>
      )}
    </Pressable>
  );
}

/** Standalone Icon Button for toolbars and quick actions */
export function IconButton({
  name,
  onPress,
  accessibilityLabel,
  size = 20,
  color: iconColor = color.inkSecondary,
  variant = 'ghost',
}: {
  name: IconName;
  onPress: () => void;
  accessibilityLabel: string;
  size?: number;
  color?: string;
  variant?: 'ghost' | 'filled' | 'tinted';
}) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={accessibilityLabel}
      onPress={onPress}
      style={({ pressed }) => [
        styles.iconButton,
        variant === 'filled' && styles.iconButtonFilled,
        variant === 'tinted' && styles.iconButtonTinted,
        pressed && styles.pressedState,
      ]}
    >
      <Icon name={name} size={size} color={iconColor} />
    </Pressable>
  );
}

/** Text Input with active focus ring, error message, and label */
export function Input({
  label,
  value,
  onChange,
  placeholder,
  secure,
  keyboardType,
  multiline,
  autoCapitalize = 'sentences',
  hint,
  error,
  icon,
  editable = true,
}: {
  label: string;
  value: string;
  onChange: (value: string) => void;
  placeholder?: string;
  secure?: boolean;
  keyboardType?: KeyboardTypeOptions;
  multiline?: boolean;
  autoCapitalize?: 'none' | 'sentences' | 'words' | 'characters';
  hint?: string;
  error?: string | null;
  icon?: IconName;
  editable?: boolean;
}) {
  const [isFocused, setIsFocused] = useState(false);

  return (
    <View style={styles.inputContainer}>
      <View style={styles.inputLabelRow}>
        <Text style={styles.fieldLabel}>{label}</Text>
        {hint ? <Text style={styles.inputHint}>{hint}</Text> : null}
      </View>
      <View
        style={[
          styles.inputWrapper,
          isFocused && styles.inputWrapperFocused,
          Boolean(error) && styles.inputWrapperError,
          multiline && styles.inputWrapperMultiline,
        ]}
      >
        {icon ? (
          <View style={styles.inputLeadingIcon}>
            <Icon name={icon} size={18} color={isFocused ? color.primary : color.inkSubtle} />
          </View>
        ) : null}
        <TextInput
          accessibilityLabel={label}
          editable={editable}
          value={value}
          onChangeText={onChange}
          onFocus={() => setIsFocused(true)}
          onBlur={() => setIsFocused(false)}
          placeholder={placeholder}
          placeholderTextColor={color.inkSubtle}
          secureTextEntry={secure}
          keyboardType={keyboardType}
          multiline={multiline}
          autoCapitalize={autoCapitalize}
          autoCorrect={!secure}
          style={[styles.input, multiline && styles.inputMultiline]}
        />
      </View>
      {error ? (
        <View style={styles.inputErrorRow}>
          <Icon name="alert-circle" size={13} color={color.danger} />
          <Text accessibilityRole="alert" style={styles.inputErrorText}>
            {error}
          </Text>
        </View>
      ) : null}
    </View>
  );
}

/** Search field with search icon and clear action */
export function SearchField({
  value,
  onChange,
  placeholder = 'Search records…',
}: {
  value: string;
  onChange: (query: string) => void;
  placeholder?: string;
}) {
  return (
    <View style={styles.searchContainer}>
      <Icon name="search" size={18} color={color.inkMuted} />
      <TextInput
        value={value}
        onChangeText={onChange}
        placeholder={placeholder}
        placeholderTextColor={color.inkSubtle}
        style={styles.searchInput}
        autoCapitalize="none"
        autoCorrect={false}
      />
      {value ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Clear search"
          onPress={() => onChange('')}
          style={styles.clearSearchBtn}
        >
          <Icon name="x" size={14} color={color.inkMuted} />
        </Pressable>
      ) : null}
    </View>
  );
}

/** Clinical Notice / Disclaimer Banner */
export function NoticeBanner({
  tone = 'info',
  title,
  message,
}: {
  tone?: 'info' | 'warning' | 'teal';
  title?: string;
  message: string;
}) {
  const iconMap: Record<'info' | 'warning' | 'teal', IconName> = {
    info: 'info',
    warning: 'alert-triangle',
    teal: 'shield',
  };
  const colorMap = {
    info: { bg: color.infoPale, border: color.infoBorder, text: color.info },
    warning: { bg: color.warningPale, border: color.warningBorder, text: color.warning },
    teal: { bg: color.tealPale, border: color.tealBorder, text: color.teal },
  }[tone];

  return (
    <View style={[styles.noticeBanner, { backgroundColor: colorMap.bg, borderColor: colorMap.border }]}>
      <Icon name={iconMap[tone]} size={18} color={colorMap.text} />
      <View style={{ flex: 1 }}>
        {title ? <Text style={[styles.noticeTitle, { color: colorMap.text }]}>{title}</Text> : null}
        <Text style={styles.noticeMessage}>{message}</Text>
      </View>
    </View>
  );
}

/** Empty state component with vector icon and action button */
export function Empty({
  title,
  detail,
  icon = 'info',
  actionLabel,
  onAction,
}: {
  title: string;
  detail?: string;
  icon?: IconName;
  actionLabel?: string;
  onAction?: () => void;
}) {
  return (
    <Panel style={styles.emptyContainer}>
      <View style={styles.emptyIconCircle}>
        <Icon name={icon} size={28} color={color.primary} />
      </View>
      <Text style={styles.emptyTitle}>{title}</Text>
      {detail ? <Text style={styles.emptyDetail}>{detail}</Text> : null}
      {actionLabel && onAction ? (
        <Action label={actionLabel} onPress={onAction} compact secondary style={{ marginTop: space.md }} />
      ) : null}
    </Panel>
  );
}

/** Loading and error container */
export function LoadState({
  loading,
  error,
  retry,
  children,
}: {
  loading: boolean;
  error: string | null;
  retry: () => void;
  children: React.ReactNode;
}) {
  if (loading) {
    return (
      <View style={styles.loadingContainer}>
        <ActivityIndicator color={color.primary} size="large" />
        <Text style={styles.loadingText}>Loading care records…</Text>
      </View>
    );
  }
  if (error) {
    return (
      <Panel style={styles.errorPanel}>
        <View style={styles.errorHeader}>
          <Icon name="alert-circle" size={20} color={color.danger} />
          <Text style={styles.errorTitle}>Could not load records</Text>
        </View>
        <Text style={styles.errorDetail}>{error}</Text>
        <Action label="Try again" onPress={retry} secondary compact icon="refresh" />
      </Panel>
    );
  }
  return <>{children}</>;
}

/** Shimmer-like placeholder skeleton */
export function LoadingSkeleton({ count = 3 }: { count?: number }) {
  return (
    <View style={{ gap: space.md, marginVertical: space.sm }}>
      {Array.from({ length: count }).map((_, i) => (
        <View key={i} style={styles.skeletonCard}>
          <View style={styles.skeletonLineShort} />
          <View style={styles.skeletonLineLong} />
        </View>
      ))}
    </View>
  );
}

/** Clean record row with vector chevron */
export function RecordRow({
  title,
  description,
  right,
  onPress,
  icon,
}: {
  title: string;
  description?: string;
  right?: string;
  onPress?: () => void;
  icon?: IconName;
}) {
  const inside = (
    <View style={styles.row}>
      {icon ? (
        <View style={styles.rowIconContainer}>
          <Icon name={icon} size={18} color={color.primary} />
        </View>
      ) : null}
      <View style={{ flex: 1, paddingRight: space.sm }}>
        <Text style={styles.rowTitle} numberOfLines={2}>
          {title || 'Unnamed'}
        </Text>
        {description ? (
          <Text style={styles.rowDescription} numberOfLines={2}>
            {description}
          </Text>
        ) : null}
      </View>
      {right ? <Text style={styles.rowRightText}>{right}</Text> : null}
      {onPress ? <Icon name="chevron-right" size={16} color={color.inkMuted} /> : null}
    </View>
  );

  return onPress ? (
    <Pressable
      onPress={onPress}
      accessibilityRole="button"
      style={({ pressed }) => [pressed && styles.pressedState]}
    >
      {inside}
    </Pressable>
  ) : (
    inside
  );
}

/** Accessible inline error alert */
export function InlineError({ message }: { message: string | null }) {
  if (!message) return null;
  return (
    <View accessibilityRole="alert" style={styles.inlineErrorRow}>
      <Icon name="alert-circle" size={16} color={color.danger} />
      <Text style={styles.inlineErrorText}>{message}</Text>
    </View>
  );
}

export const styles = StyleSheet.create({
  root: {
    flex: 1,
    backgroundColor: color.bg,
  },
  scrollContent: {
    paddingHorizontal: space.lg,
    paddingTop: space.md,
    paddingBottom: 96,
    width: '100%',
    alignItems: 'center',
  },
  responsiveInner: {
    width: '100%',
    maxWidth: 880,
  },
  pressedState: {
    opacity: 0.75,
  },

  // App Header
  appHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingVertical: space.md,
    marginBottom: space.sm,
  },
  appHeaderLeft: {
    flexDirection: 'row',
    alignItems: 'center',
    flex: 1,
    gap: space.md,
  },
  appHeaderRight: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  backButton: {
    width: 40,
    height: 40,
    borderRadius: round.full,
    backgroundColor: color.surface,
    borderWidth: 1,
    borderColor: color.divider,
    justifyContent: 'center',
    alignItems: 'center',
  },
  appHeaderTitle: {
    fontSize: typography.size.titleMd,
    fontWeight: typography.weight.bold,
    color: color.ink,
    letterSpacing: -0.2,
  },
  appHeaderSubtitle: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    marginTop: 1,
  },

  // Heading
  headingContainer: {
    marginBottom: space.xl,
    marginTop: space.xs,
  },
  headingTopRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    marginBottom: space.xs,
  },
  eyebrow: {
    color: color.teal,
    fontWeight: typography.weight.bold,
    fontSize: typography.size.tiny,
    letterSpacing: 1.1,
  },
  title: {
    fontSize: typography.size.titleXl,
    color: color.ink,
    fontWeight: typography.weight.heavy,
    lineHeight: 32,
    letterSpacing: -0.4,
  },
  body: {
    color: color.inkSecondary,
    fontSize: typography.size.body,
    lineHeight: 22,
    marginTop: space.xs,
  },
  small: {
    color: color.inkMuted,
    fontSize: typography.size.small,
    lineHeight: 18,
    marginTop: 2,
  },

  // Section Heading
  sectionHeading: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    marginTop: space.lg,
    marginBottom: space.md,
  },
  sectionHeadingLeft: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  sectionTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
    letterSpacing: -0.2,
  },
  countBadge: {
    backgroundColor: color.primaryPale,
    paddingHorizontal: 8,
    paddingVertical: 2,
    borderRadius: round.full,
  },
  countText: {
    color: color.primary,
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
  },
  sectionActionBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
  },
  sectionActionText: {
    color: color.primary,
    fontSize: typography.size.small,
    fontWeight: typography.weight.semibold,
  },

  // Panel
  panel: {
    backgroundColor: color.surface,
    borderRadius: round.lg,
    borderColor: color.border,
    borderWidth: 1,
    padding: space.lg,
    marginBottom: space.md,
    ...shadow.sm,
  },
  panelElevated: {
    ...shadow.md,
    borderColor: 'transparent',
  },
  panelSubtle: {
    backgroundColor: color.bgSubtle,
    borderColor: color.divider,
    shadowOpacity: 0,
    elevation: 0,
  },
  panelPrimary: {
    backgroundColor: color.primaryDeep,
    borderColor: color.primary,
  },

  // Labeled
  labeledContainer: {
    marginBottom: space.md,
  },
  labeledHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 5,
    marginBottom: 4,
  },
  label: {
    fontSize: typography.size.tiny,
    color: color.inkMuted,
    fontWeight: typography.weight.bold,
    textTransform: 'uppercase',
    letterSpacing: 0.5,
  },
  value: {
    fontSize: typography.size.callout,
    color: color.ink,
    lineHeight: 22,
    fontWeight: typography.weight.medium,
  },

  // Tag
  tagRoot: {
    borderWidth: 1,
    borderRadius: round.full,
    alignSelf: 'flex-start',
  },
  tagText: {
    fontWeight: typography.weight.bold,
    letterSpacing: 0.2,
  },

  // Buttons
  button: {
    backgroundColor: color.primary,
    borderRadius: round.md,
    minHeight: 48,
    paddingHorizontal: space.xl,
    justifyContent: 'center',
    alignItems: 'center',
    marginTop: space.xs,
    ...shadow.sm,
  },
  buttonSecondary: {
    backgroundColor: color.primaryPale,
    borderColor: color.primaryBorder,
    borderWidth: 1,
    shadowOpacity: 0,
    elevation: 0,
  },
  buttonOutline: {
    backgroundColor: 'transparent',
    borderColor: color.primary,
    borderWidth: 1.5,
    shadowOpacity: 0,
    elevation: 0,
  },
  buttonDanger: {
    backgroundColor: color.danger,
    shadowOpacity: 0,
    elevation: 0,
  },
  buttonCompact: {
    minHeight: 38,
    paddingHorizontal: space.md,
  },
  buttonDisabled: {
    opacity: 0.5,
  },
  buttonInner: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: space.sm,
  },
  buttonText: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.bold,
    color: color.inkInverse,
  },
  buttonSecondaryText: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.bold,
    color: color.primary,
  },
  buttonOutlineText: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.bold,
    color: color.primary,
  },
  buttonDangerText: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.bold,
    color: color.inkInverse,
  },
  buttonTextCompact: {
    fontSize: typography.size.small,
  },

  // Icon Button
  iconButton: {
    width: 44,
    height: 44,
    borderRadius: round.md,
    justifyContent: 'center',
    alignItems: 'center',
  },
  iconButtonFilled: {
    backgroundColor: color.surface,
    borderWidth: 1,
    borderColor: color.divider,
    ...shadow.sm,
  },
  iconButtonTinted: {
    backgroundColor: color.primaryPale,
  },

  // Inputs
  inputContainer: {
    marginBottom: space.lg,
  },
  inputLabelRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: 6,
  },
  fieldLabel: {
    color: color.ink,
    fontWeight: typography.weight.bold,
    fontSize: typography.size.sub,
  },
  inputHint: {
    color: color.inkMuted,
    fontSize: typography.size.tiny,
  },
  inputWrapper: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: color.surface,
    borderWidth: 1,
    borderColor: color.border,
    borderRadius: round.md,
    minHeight: 48,
    paddingHorizontal: space.md,
  },
  inputWrapperFocused: {
    borderColor: color.primary,
    backgroundColor: color.surface,
    ...shadow.sm,
  },
  inputWrapperError: {
    borderColor: color.danger,
    backgroundColor: color.dangerPale,
  },
  inputWrapperMultiline: {
    alignItems: 'flex-start',
    paddingVertical: space.sm,
  },
  inputLeadingIcon: {
    marginRight: space.sm,
  },
  input: {
    flex: 1,
    color: color.ink,
    fontSize: typography.size.callout,
    minHeight: 44,
  },
  inputMultiline: {
    minHeight: 96,
    textAlignVertical: 'top',
  },
  inputErrorRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
    marginTop: 5,
  },
  inputErrorText: {
    color: color.danger,
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
  },

  // Search
  searchContainer: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: color.surface,
    borderRadius: round.lg,
    borderWidth: 1,
    borderColor: color.border,
    paddingHorizontal: space.md,
    minHeight: 46,
    marginBottom: space.md,
    gap: space.sm,
    ...shadow.sm,
  },
  searchInput: {
    flex: 1,
    color: color.ink,
    fontSize: typography.size.body,
    minHeight: 44,
  },
  clearSearchBtn: {
    padding: space.xs,
  },

  // Notice Banner
  noticeBanner: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.md,
    padding: space.md,
    borderRadius: round.md,
    borderWidth: 1,
    marginBottom: space.md,
  },
  noticeTitle: {
    fontSize: typography.size.sub,
    fontWeight: typography.weight.bold,
    marginBottom: 2,
  },
  noticeMessage: {
    fontSize: typography.size.small,
    color: color.inkSecondary,
    lineHeight: 18,
  },

  // Empty State
  emptyContainer: {
    alignItems: 'center',
    paddingVertical: space.xxxl,
    paddingHorizontal: space.xl,
  },
  emptyIconCircle: {
    width: 60,
    height: 60,
    borderRadius: round.full,
    backgroundColor: color.primaryPale,
    justifyContent: 'center',
    alignItems: 'center',
    marginBottom: space.md,
  },
  emptyTitle: {
    fontWeight: typography.weight.bold,
    fontSize: typography.size.titleSm,
    color: color.ink,
    textAlign: 'center',
  },
  emptyDetail: {
    color: color.inkMuted,
    fontSize: typography.size.body,
    textAlign: 'center',
    marginTop: 6,
    lineHeight: 20,
    maxWidth: 420,
  },

  // Loading & Error
  loadingContainer: {
    padding: space.xxxl,
    alignItems: 'center',
    gap: space.md,
  },
  loadingText: {
    color: color.inkMuted,
    fontSize: typography.size.body,
  },
  errorPanel: {
    borderColor: color.dangerBorder,
    backgroundColor: color.dangerPale,
  },
  errorHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    marginBottom: space.xs,
  },
  errorTitle: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.bold,
    color: color.danger,
  },
  errorDetail: {
    color: color.inkSecondary,
    fontSize: typography.size.small,
    lineHeight: 20,
    marginBottom: space.md,
  },

  // Skeleton
  skeletonCard: {
    backgroundColor: color.surface,
    borderRadius: round.md,
    borderWidth: 1,
    borderColor: color.border,
    padding: space.lg,
    gap: space.sm,
  },
  skeletonLineShort: {
    width: '40%',
    height: 14,
    backgroundColor: color.bgSubtle,
    borderRadius: round.xs,
  },
  skeletonLineLong: {
    width: '85%',
    height: 12,
    backgroundColor: color.bgSubtle,
    borderRadius: round.xs,
  },

  // Record Row
  row: {
    paddingVertical: space.md,
    flexDirection: 'row',
    alignItems: 'center',
    borderBottomColor: color.divider,
    borderBottomWidth: StyleSheet.hairlineWidth,
  },
  rowIconContainer: {
    width: 36,
    height: 36,
    borderRadius: round.sm,
    backgroundColor: color.primaryPale,
    justifyContent: 'center',
    alignItems: 'center',
    marginRight: space.md,
  },
  rowTitle: {
    color: color.ink,
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    marginBottom: 2,
  },
  rowDescription: {
    color: color.inkMuted,
    fontSize: typography.size.small,
    lineHeight: 18,
  },
  rowRightText: {
    color: color.primary,
    fontWeight: typography.weight.semibold,
    fontSize: typography.size.small,
    maxWidth: 110,
    textAlign: 'right',
    marginRight: space.sm,
  },

  // Inline Error
  inlineErrorRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    marginBottom: space.md,
  },
  inlineErrorText: {
    color: color.danger,
    fontSize: typography.size.small,
    lineHeight: 18,
    flex: 1,
  },
});
