import React, { useEffect, useId, useRef } from 'react';
import {
  ActivityIndicator,
  KeyboardAvoidingView,
  Modal,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  useWindowDimensions,
  View,
  type DimensionValue,
  type StyleProp,
  type ViewStyle,
} from 'react-native';
import { useIsFocused } from 'expo-router';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useReducedMotion } from '../../theme/ThemeProvider';
import { useShellLayout } from '../ShellContext';
import {
  borders,
  colors,
  componentDimensions,
  layout,
  radius,
  shadow,
  space,
  typography,
  typographyStyles,
  zIndex,
} from '../../theme/tokens';
import { Icon, type IconName } from '../Icons';
import { Action, Button, IconButton } from './Button';
import { Panel } from './Card';
import { styles } from './styles';

/** Screen container with safe-area support, keyboard avoidance on iOS, and responsive max-width */
export function Screen({
  children,
  refreshControl,
  inset = true,
  style,
  contentStyle,
}: {
  children: React.ReactNode;
  refreshControl?: React.ReactElement;
  inset?: boolean;
  style?: StyleProp<ViewStyle>;
  contentStyle?: StyleProp<ViewStyle>;
}) {
  const { insideShell, hasTopHeader, isTablet } = useShellLayout();
  const applyTopInset = inset && !(insideShell && hasTopHeader);
  const edges: readonly ('top' | 'left' | 'right')[] = applyTopInset
    ? ['top', 'left', 'right']
    : ['left', 'right'];

  return (
    <SafeAreaView style={[styles.root, style]} edges={edges}>
      <KeyboardAvoidingView
        style={{ flex: 1 }}
        behavior={Platform.OS === 'ios' ? 'padding' : undefined}
      >
        <ScrollView
          contentContainerStyle={[
            styles.scrollContent,
            insideShell && styles.scrollContentShell,
            isTablet && styles.scrollContentTablet,
            contentStyle,
          ]}
          keyboardShouldPersistTaps="handled"
          refreshControl={refreshControl}
          showsVerticalScrollIndicator={false}
        >
          <View style={styles.responsiveInner}>{children}</View>
        </ScrollView>
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}

/** PageHeader / AppHeader with back navigation, subtitle, and trailing actions */
export interface PageHeaderProps {
  title: string;
  subtitle?: string;
  eyebrow?: string;
  onBack?: () => void;
  rightAction?: React.ReactNode;
  style?: StyleProp<ViewStyle>;
}

function ShellHeaderSync({
  title,
  subtitle,
  eyebrow,
  onBack,
  rightAction,
}: Omit<PageHeaderProps, 'style'>) {
  const isFocused = useIsFocused();
  const { registerHeaderOverride, clearHeaderOverride } = useShellLayout();
  const id = useId();
  const onBackRef = useRef(onBack);
  onBackRef.current = onBack;
  const hasBack = Boolean(onBack);

  useEffect(() => {
    if (!isFocused) {
      clearHeaderOverride(id);
      return;
    }
    registerHeaderOverride(id, {
      title,
      subtitle,
      eyebrow,
      onBack: hasBack ? () => onBackRef.current?.() : undefined,
      rightAction,
    });
  }, [
    id,
    isFocused,
    title,
    subtitle,
    eyebrow,
    hasBack,
    rightAction,
    registerHeaderOverride,
    clearHeaderOverride,
  ]);

  useEffect(() => {
    return () => {
      clearHeaderOverride(id);
    };
  }, [id, clearHeaderOverride]);

  return null;
}

export function PageHeader({
  title,
  subtitle,
  eyebrow,
  onBack,
  rightAction,
  style,
}: PageHeaderProps) {
  const { insideShell, hasTopHeader } = useShellLayout();

  if (insideShell && hasTopHeader) {
    return (
      <ShellHeaderSync
        title={title}
        subtitle={subtitle}
        eyebrow={eyebrow}
        onBack={onBack}
        rightAction={rightAction}
      />
    );
  }

  return (
    <View style={[styles.appHeader, style]}>
      <View style={styles.appHeaderLeft}>
        {onBack ? (
          <IconButton
            name="arrow-left"
            variant="circular"
            accessibilityLabel="Go back"
            onPress={onBack}
            color={colors.textPrimary}
          />
        ) : null}
        <View style={{ flex: 1 }}>
          {eyebrow ? <Text style={styles.eyebrow}>{eyebrow.toUpperCase()}</Text> : null}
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

export const AppHeader = PageHeader;

/** Page hero heading preserving existing API */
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

/** SectionHeader / SectionHeading with count badge, optional subtitle, and trailing action */
export interface SectionHeaderProps {
  children?: React.ReactNode;
  title?: string;
  subtitle?: string;
  count?: number;
  actionLabel?: string;
  onAction?: () => void;
  style?: StyleProp<ViewStyle>;
}

export function SectionHeader({
  children,
  title,
  subtitle,
  count,
  actionLabel,
  onAction,
  style,
}: SectionHeaderProps) {
  const prefersReducedMotion = useReducedMotion();
  const display = title ?? children;

  return (
    <View style={[styles.sectionHeading, style]}>
      <View style={styles.sectionHeadingLeft}>
        <View style={{ flexShrink: 1 }}>
          <View style={{ flexDirection: 'row', alignItems: 'center', gap: layout.itemGap }}>
            <Text accessibilityRole="header" style={styles.sectionTitle}>
              {display}
            </Text>
            {typeof count === 'number' ? (
              <View style={styles.countBadge}>
                <Text style={styles.countText}>{count}</Text>
              </View>
            ) : null}
          </View>
          {subtitle ? <Text style={styles.sectionSubtitle}>{subtitle}</Text> : null}
        </View>
      </View>
      {actionLabel && onAction ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={actionLabel}
          onPress={onAction}
          style={({ pressed }) => [
            styles.sectionActionBtn,
            pressed && (prefersReducedMotion ? styles.pressedReducedMotion : styles.pressedState),
          ]}
        >
          <Text style={styles.sectionActionText}>{actionLabel}</Text>
          <Icon name="chevron-right" size={componentDimensions.iconSize.xs} color={colors.accent} />
        </Pressable>
      ) : null}
    </View>
  );
}

export const SectionHeading = SectionHeader;

/** Key-value clinical item */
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
        {icon ? <Icon name={icon} size={12} color={colors.textSecondary} /> : null}
        <Text style={styles.label}>{label}</Text>
      </View>
      <Text style={styles.value}>{value || 'Not provided'}</Text>
      {note ? <Text style={styles.small}>{note}</Text> : null}
    </View>
  );
}

/** Clean Hairline / Section Divider with optional inline text label */
export function Divider({
  orientation = 'horizontal',
  label,
  spacing = 'md',
  style,
}: {
  orientation?: 'horizontal' | 'vertical';
  label?: string;
  spacing?: 'none' | 'sm' | 'md' | 'lg';
  style?: StyleProp<ViewStyle>;
}) {
  const marginVal =
    spacing === 'none'
      ? 0
      : spacing === 'sm'
        ? space.sm
        : spacing === 'lg'
          ? space.lg
          : space.md;

  if (orientation === 'vertical') {
    return (
      <View
        style={[
          localStyles.dividerVertical,
          { marginHorizontal: marginVal },
          style,
        ]}
      />
    );
  }

  if (label) {
    return (
      <View style={[localStyles.dividerLabelRow, { marginVertical: marginVal }, style]}>
        <View style={localStyles.dividerLine} />
        <Text style={localStyles.dividerLabelText}>{label}</Text>
        <View style={localStyles.dividerLine} />
      </View>
    );
  }

  return (
    <View
      style={[
        localStyles.dividerLine,
        { marginVertical: marginVal },
        style,
      ]}
    />
  );
}

/** Accessible Clinical Progress Indicator (deterministic static bar) */
export function ProgressIndicator({
  value,
  max = 100,
  label,
  valueText,
  showPercentage = true,
  tone = 'teal',
  style,
}: {
  value: number;
  max?: number;
  label?: string;
  valueText?: string;
  showPercentage?: boolean;
  tone?: 'primary' | 'teal' | 'success' | 'warning' | 'error';
  style?: StyleProp<ViewStyle>;
}) {
  const safeMax = max > 0 ? max : 100;
  const clamped = Math.max(0, Math.min(value, safeMax));
  const pct = Math.round((clamped / safeMax) * 100);

  const fillColor =
    tone === 'primary'
      ? colors.primary
      : tone === 'success'
        ? colors.success
        : tone === 'warning'
          ? colors.warning
          : tone === 'error'
            ? colors.error
            : colors.accent;

  return (
    <View
      accessibilityRole="progressbar"
      accessibilityLabel={label ?? 'Progress'}
      accessibilityValue={{ min: 0, max: safeMax, now: clamped, text: valueText ?? `${pct}%` }}
      style={[localStyles.progressRoot, style]}
    >
      {label || showPercentage || valueText ? (
        <View style={localStyles.progressHeader}>
          {label ? <Text style={localStyles.progressLabel}>{label}</Text> : <View />}
          {valueText || showPercentage ? (
            <Text style={localStyles.progressValue}>{valueText ?? `${pct}%`}</Text>
          ) : null}
        </View>
      ) : null}
      <View style={localStyles.progressTrack}>
        <View
          style={[
            localStyles.progressFill,
            { width: `${pct}%`, backgroundColor: fillColor },
          ]}
        />
      </View>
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
    info: { bg: colors.infoPale, border: colors.infoBorder, text: colors.info },
    warning: { bg: colors.warningPale, border: colors.warningBorder, text: colors.warning },
    teal: { bg: colors.surfaceSoftTeal, border: colors.accentBorder, text: colors.accent },
  }[tone];

  return (
    <View
      accessibilityRole="text"
      style={[styles.noticeBanner, { backgroundColor: colorMap.bg, borderColor: colorMap.border }]}
    >
      <Icon name={iconMap[tone]} size={18} color={colorMap.text} />
      <View style={{ flex: 1 }}>
        {title ? <Text style={[styles.noticeTitle, { color: colorMap.text }]}>{title}</Text> : null}
        <Text style={styles.noticeMessage}>{message}</Text>
      </View>
    </View>
  );
}

/** EmptyState / Empty component with vector icon and optional CTA */
export function EmptyState({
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
        <Icon name={icon} size={componentDimensions.iconSize.xl} color={colors.primary} />
      </View>
      <Text style={styles.emptyTitle}>{title}</Text>
      {detail ? <Text style={styles.emptyDetail}>{detail}</Text> : null}
      {actionLabel && onAction ? (
        <Action label={actionLabel} onPress={onAction} compact secondary style={{ marginTop: space.md }} />
      ) : null}
    </Panel>
  );
}

export const Empty = EmptyState;

/** Standardised LoadingIndicator */
export function LoadingIndicator({
  message = 'Loading care records…',
  size = 'large',
  inline = false,
  style,
}: {
  message?: string;
  size?: 'small' | 'large';
  inline?: boolean;
  style?: StyleProp<ViewStyle>;
}) {
  return (
    <View
      accessibilityRole="progressbar"
      accessibilityLabel={message}
      style={[
        inline ? localStyles.loadingInline : styles.loadingContainer,
        style,
      ]}
    >
      <ActivityIndicator color={colors.accent} size={size} />
      {message ? <Text style={styles.loadingText}>{message}</Text> : null}
    </View>
  );
}

/** Standardised ErrorState Card */
export function ErrorState({
  title = 'Could not load records',
  message,
  onRetry,
  retryLabel = 'Try again',
  style,
}: {
  title?: string;
  message: string;
  onRetry?: () => void;
  retryLabel?: string;
  style?: StyleProp<ViewStyle>;
}) {
  return (
    <Panel style={[styles.errorPanel, style]}>
      <View style={styles.errorHeader}>
        <Icon name="alert-circle" size={componentDimensions.iconSize.md} color={colors.error} />
        <Text style={styles.errorTitle}>{title}</Text>
      </View>
      <Text style={styles.errorDetail}>{message}</Text>
      {onRetry ? <Action label={retryLabel} onPress={onRetry} secondary compact icon="refresh" /> : null}
    </Panel>
  );
}

/** Loading and error state container composing LoadingIndicator and ErrorState */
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
    return <LoadingIndicator />;
  }
  if (error) {
    return <ErrorState message={error} onRetry={retry} />;
  }
  return <>{children}</>;
}

/** Non-animated SkeletonPlaceholder primitive (no animation dependency required) */
export function SkeletonPlaceholder({
  variant = 'rect',
  width = '100%',
  height = 14,
  style,
}: {
  variant?: 'text' | 'rect' | 'circle' | 'card';
  width?: DimensionValue;
  height?: number;
  style?: StyleProp<ViewStyle>;
}) {
  if (variant === 'card') {
    return (
      <View style={[styles.skeletonCard, style]}>
        <View style={styles.skeletonLineShort} />
        <View style={styles.skeletonLineLong} />
      </View>
    );
  }
  const circleSize = height;
  return (
    <View
      style={[
        {
          width: variant === 'circle' ? circleSize : width,
          height,
          borderRadius: variant === 'circle' ? radius.full : radius.xs,
          backgroundColor: colors.surfaceSecondary,
        },
        style,
      ]}
    />
  );
}

/** Multi-card loading skeleton preserving existing `LoadingSkeleton` export */
export function LoadingSkeleton({ count = 3 }: { count?: number }) {
  return (
    <View style={{ gap: space.md, marginVertical: space.sm }}>
      {Array.from({ length: count }).map((_, i) => (
        <SkeletonPlaceholder key={i} variant="card" />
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
  const prefersReducedMotion = useReducedMotion();
  const inside = (
    <View style={styles.row}>
      {icon ? (
        <View style={styles.rowIconContainer}>
          <Icon name={icon} size={18} color={colors.primary} />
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
      {onPress ? <Icon name="chevron-right" size={componentDimensions.iconSize.sm} color={colors.textSecondary} /> : null}
    </View>
  );

  return onPress ? (
    <Pressable
      onPress={onPress}
      accessibilityRole="button"
      style={({ pressed }) => [
        pressed && (prefersReducedMotion ? styles.pressedReducedMotion : styles.pressedState),
      ]}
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
      <Icon name="alert-circle" size={componentDimensions.iconSize.sm} color={colors.error} />
      <Text style={styles.inlineErrorText}>{message}</Text>
    </View>
  );
}

/** Reusable BottomSheet / Responsive Modal Container */
export interface BottomSheetProps {
  visible: boolean;
  onClose: () => void;
  title?: string;
  subtitle?: string;
  children: React.ReactNode;
  footer?: React.ReactNode;
  maxHeightPct?: number;
}

export function BottomSheet({
  visible,
  onClose,
  title,
  subtitle,
  children,
  footer,
  maxHeightPct = 84,
}: BottomSheetProps) {
  const { width, height } = useWindowDimensions();
  const isTabletOrDesktop = width >= layout.tabletBreakpoint;

  return (
    <Modal
      visible={visible}
      transparent
      animationType="none"
      onRequestClose={onClose}
      statusBarTranslucent
    >
      <View
        style={[
          localStyles.modalBackdrop,
          isTabletOrDesktop ? localStyles.modalCenter : localStyles.modalBottom,
        ]}
      >
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Close dialog"
          style={StyleSheet.absoluteFill}
          onPress={onClose}
        />
        <View
          accessibilityViewIsModal
          style={[
            localStyles.sheetContainer,
            isTabletOrDesktop ? localStyles.sheetDesktop : localStyles.sheetMobile,
            { maxHeight: Math.round((height * maxHeightPct) / 100) },
          ]}
        >
          {!isTabletOrDesktop ? <View style={localStyles.sheetHandle} /> : null}
          {title || subtitle ? (
            <View style={localStyles.sheetHeader}>
              <View style={{ flex: 1 }}>
                {title ? (
                  <Text accessibilityRole="header" style={typographyStyles.sectionTitle}>
                    {title}
                  </Text>
                ) : null}
                {subtitle ? <Text style={localStyles.sheetSubtitle}>{subtitle}</Text> : null}
              </View>
              <IconButton
                name="x"
                variant="compact"
                accessibilityLabel="Close sheet"
                onPress={onClose}
                color={colors.textSecondary}
              />
            </View>
          ) : null}

          <ScrollView
            keyboardShouldPersistTaps="handled"
            showsVerticalScrollIndicator={false}
            contentContainerStyle={localStyles.sheetBody}
          >
            {children}
          </ScrollView>

          {footer ? (
            <SafeAreaView edges={['bottom']} style={localStyles.sheetFooter}>
              {footer}
            </SafeAreaView>
          ) : (
            <SafeAreaView edges={['bottom']} />
          )}
        </View>
      </View>
    </Modal>
  );
}

/** Reusable Accessible Confirmation Dialog */
export interface ConfirmationDialogProps {
  visible: boolean;
  title: string;
  message: string;
  confirmLabel?: string;
  cancelLabel?: string;
  destructive?: boolean;
  loading?: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}

export function ConfirmationDialog({
  visible,
  title,
  message,
  confirmLabel = 'Confirm',
  cancelLabel = 'Cancel',
  destructive = false,
  loading = false,
  onConfirm,
  onCancel,
}: ConfirmationDialogProps) {
  return (
    <Modal
      visible={visible}
      transparent
      animationType="none"
      onRequestClose={() => {
        if (!loading) onCancel();
      }}
      statusBarTranslucent
    >
      <View style={[localStyles.modalBackdrop, localStyles.modalCenter]}>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Dismiss confirmation"
          style={StyleSheet.absoluteFill}
          onPress={() => {
            if (!loading) onCancel();
          }}
        />
        <View accessibilityViewIsModal style={localStyles.dialogCard}>
          <View style={localStyles.dialogHeader}>
            <View
              style={[
                localStyles.dialogIconCircle,
                { backgroundColor: destructive ? colors.errorPale : colors.surfaceSecondary },
              ]}
            >
              <Icon
                name={destructive ? 'alert-triangle' : 'info'}
                size={20}
                color={destructive ? colors.error : colors.primary}
              />
            </View>
            <View style={{ flex: 1 }}>
              <Text accessibilityRole="header" style={typographyStyles.sectionTitle}>
                {title}
              </Text>
            </View>
          </View>
          <Text style={localStyles.dialogMessage}>{message}</Text>
          <View style={localStyles.dialogActions}>
            <View style={{ flex: 1 }}>
              <Button
                label={cancelLabel}
                variant="outline"
                size="medium"
                disabled={loading}
                onPress={onCancel}
              />
            </View>
            <View style={{ flex: 1 }}>
              <Button
                label={confirmLabel}
                variant={destructive ? 'destructive' : 'primary'}
                size="medium"
                loading={loading}
                onPress={onConfirm}
              />
            </View>
          </View>
        </View>
      </View>
    </Modal>
  );
}

const localStyles = StyleSheet.create({
  dividerLine: {
    height: borders.thin,
    backgroundColor: colors.borderSubtle,
    flex: 1,
  },
  dividerVertical: {
    width: borders.thin,
    alignSelf: 'stretch',
    backgroundColor: colors.borderSubtle,
  },
  dividerLabelRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
  },
  dividerLabelText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
  },
  progressRoot: {
    width: '100%',
  },
  progressHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: 6,
  },
  progressLabel: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    fontWeight: typography.weight.medium,
  },
  progressValue: {
    ...typographyStyles.clinicalData,
    fontSize: typography.size.small,
    color: colors.primary,
  },
  progressTrack: {
    height: 8,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceSecondary,
    overflow: 'hidden',
  },
  progressFill: {
    height: '100%',
    borderRadius: radius.full,
  },
  loadingInline: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: space.sm,
  },
  modalBackdrop: {
    flex: 1,
    backgroundColor: colors.scrim,
    zIndex: zIndex.modal,
    paddingHorizontal: layout.screenPaddingHorizontal,
  },
  modalBottom: {
    justifyContent: 'flex-end',
    paddingHorizontal: 0,
  },
  modalCenter: {
    justifyContent: 'center',
    alignItems: 'center',
  },
  sheetContainer: {
    backgroundColor: colors.surfaceElevated,
    borderColor: colors.border,
    borderWidth: borders.thin,
    width: '100%',
    ...shadow.lg,
  },
  sheetMobile: {
    borderTopLeftRadius: radius.sheet,
    borderTopRightRadius: radius.sheet,
    borderBottomWidth: 0,
    paddingTop: space.sm,
  },
  sheetDesktop: {
    maxWidth: 520,
    borderRadius: radius.dialog,
    paddingTop: space.md,
  },
  sheetHandle: {
    width: 40,
    height: 4,
    borderRadius: radius.full,
    backgroundColor: colors.borderStrong,
    alignSelf: 'center',
    marginBottom: space.sm,
  },
  sheetHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    paddingHorizontal: layout.cardPadding,
    paddingBottom: space.md,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  sheetSubtitle: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  sheetBody: {
    paddingHorizontal: layout.cardPadding,
    paddingVertical: layout.cardPadding,
  },
  sheetFooter: {
    paddingHorizontal: layout.cardPadding,
    paddingTop: space.sm,
    paddingBottom: space.md,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  dialogCard: {
    backgroundColor: colors.surfaceElevated,
    borderRadius: radius.dialog,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: layout.cardPadding,
    width: '100%',
    maxWidth: 420,
    ...shadow.lg,
  },
  dialogHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    marginBottom: space.md,
  },
  dialogIconCircle: {
    width: 40,
    height: 40,
    borderRadius: radius.full,
    justifyContent: 'center',
    alignItems: 'center',
  },
  dialogMessage: {
    ...typographyStyles.body,
    color: colors.textSecondary,
    marginBottom: layout.sectionSpacing,
  },
  dialogActions: {
    flexDirection: 'row',
    gap: space.md,
  },
});
