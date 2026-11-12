import { StyleSheet } from 'react-native';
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
} from '../../theme/tokens';

export const styles = StyleSheet.create({
  root: {
    flex: 1,
    backgroundColor: colors.background,
  },
  scrollContent: {
    paddingHorizontal: layout.screenPaddingHorizontal,
    paddingTop: layout.screenPaddingVertical,
    paddingBottom: space.xxxl,
    width: '100%',
    alignItems: 'center',
  },
  scrollContentTablet: {
    paddingHorizontal: space.xxl,
    paddingTop: space.xl,
  },
  scrollContentShell: {
    paddingTop: space.lg,
    paddingBottom: space.xxxl,
  },
  responsiveInner: {
    width: '100%',
    maxWidth: layout.maxWidth,
  },
  pressedState: {
    opacity: 0.78,
  },
  pressedReducedMotion: {
    opacity: 0.9,
  },

  // App Header & Page Header
  appHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingVertical: space.md,
    marginBottom: space.sm,
    minHeight: layout.headerHeight,
  },
  appHeaderLeft: {
    flexDirection: 'row',
    alignItems: 'center',
    flex: 1,
    gap: layout.componentGap,
  },
  appHeaderRight: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: layout.itemGap,
  },
  backButton: {
    width: componentDimensions.backButtonSize,
    height: componentDimensions.backButtonSize,
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    justifyContent: 'center',
    alignItems: 'center',
  },
  appHeaderTitle: {
    ...typographyStyles.sectionTitle,
    fontSize: typography.size.titleMd,
    fontWeight: typography.weight.bold,
  },
  appHeaderSubtitle: {
    ...typographyStyles.caption,
    marginTop: space.xxs,
  },

  // Heading
  headingContainer: {
    marginBottom: layout.sectionSpacing,
    marginTop: space.xs,
  },
  headingTopRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    marginBottom: space.xs,
  },
  eyebrow: {
    ...typographyStyles.label,
    color: colors.accent,
    letterSpacing: 1.0,
  },
  title: {
    ...typographyStyles.pageTitle,
  },
  body: {
    ...typographyStyles.body,
    color: colors.textSecondary,
    marginTop: space.xs,
  },
  small: {
    ...typographyStyles.caption,
    marginTop: space.xxs,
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
    gap: layout.itemGap,
    flex: 1,
  },
  sectionTitle: {
    ...typographyStyles.sectionTitle,
  },
  sectionSubtitle: {
    ...typographyStyles.caption,
    marginTop: space.xxs,
  },
  countBadge: {
    backgroundColor: colors.surfaceSecondary,
    paddingHorizontal: space.sm,
    paddingVertical: space.xxs,
    borderRadius: radius.badge,
  },
  countText: {
    fontFamily: typography.fontFamily.bold,
    color: colors.primary,
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
  },
  sectionActionBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    minHeight: componentDimensions.iconButtonSize.sm,
  },
  sectionActionText: {
    fontFamily: typography.fontFamily.semibold,
    color: colors.accent,
    fontSize: typography.size.small,
    fontWeight: typography.weight.semibold,
  },

  // Panel / Card System
  panel: {
    backgroundColor: colors.surface,
    borderRadius: radius.card,
    borderColor: colors.border,
    borderWidth: borders.thin,
    padding: layout.cardPadding,
    marginBottom: layout.componentGap,
    ...shadow.sm,
  },
  panelElevated: {
    ...shadow.md,
    borderColor: colors.borderSubtle,
  },
  panelSubtle: {
    backgroundColor: colors.surfaceSecondary,
    borderColor: colors.border,
    ...shadow.none,
  },
  panelPrimary: {
    backgroundColor: colors.primary,
    borderColor: colors.primaryDeep,
  },

  // Labeled
  labeledContainer: {
    marginBottom: space.md,
  },
  labeledHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 5,
    marginBottom: space.xs,
  },
  label: {
    ...typographyStyles.label,
  },
  value: {
    ...typographyStyles.clinicalData,
    fontSize: typography.size.callout,
    lineHeight: typography.lineHeight.callout,
  },

  // Tag & Status Badge
  tagRoot: {
    borderWidth: borders.thin,
    borderRadius: radius.badge,
    alignSelf: 'flex-start',
    flexDirection: 'row',
    alignItems: 'center',
    gap: 5,
  },
  tagText: {
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
    letterSpacing: 0.2,
  },

  // Buttons
  button: {
    backgroundColor: colors.accent,
    borderRadius: radius.button,
    minHeight: componentDimensions.buttonHeight.default,
    paddingHorizontal: space.xl,
    justifyContent: 'center',
    alignItems: 'center',
    marginTop: space.xs,
    ...shadow.sm,
  },
  buttonSecondary: {
    backgroundColor: colors.surfaceSecondary,
    borderColor: colors.primaryBorder,
    borderWidth: borders.thin,
    borderRadius: radius.button,
    minHeight: componentDimensions.buttonHeight.default,
    paddingHorizontal: space.xl,
    justifyContent: 'center',
    alignItems: 'center',
    marginTop: space.xs,
    ...shadow.none,
  },
  buttonOutline: {
    backgroundColor: colors.surface,
    borderColor: colors.primary,
    borderWidth: borders.medium,
    borderRadius: radius.button,
    minHeight: componentDimensions.buttonHeight.default,
    paddingHorizontal: space.xl,
    justifyContent: 'center',
    alignItems: 'center',
    marginTop: space.xs,
    ...shadow.none,
  },
  buttonGhost: {
    backgroundColor: 'transparent',
    borderColor: 'transparent',
    borderWidth: borders.none,
    borderRadius: radius.button,
    minHeight: componentDimensions.buttonHeight.default,
    paddingHorizontal: space.md,
    justifyContent: 'center',
    alignItems: 'center',
    marginTop: space.xs,
    ...shadow.none,
  },
  buttonDanger: {
    backgroundColor: colors.error,
    borderRadius: radius.button,
    minHeight: componentDimensions.buttonHeight.default,
    paddingHorizontal: space.xl,
    justifyContent: 'center',
    alignItems: 'center',
    marginTop: space.xs,
    ...shadow.none,
  },
  buttonCompact: {
    minHeight: componentDimensions.buttonHeight.compact,
    paddingHorizontal: space.md,
  },
  buttonLarge: {
    minHeight: componentDimensions.buttonHeight.large,
    paddingHorizontal: space.xxl,
  },
  buttonDisabled: {
    opacity: 0.48,
  },
  buttonFocused: {
    borderColor: colors.primaryDeep,
    borderWidth: borders.thick,
  },
  buttonInner: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: layout.itemGap,
  },
  buttonText: {
    ...typographyStyles.button,
    color: colors.accentForeground,
  },
  buttonSecondaryText: {
    ...typographyStyles.button,
    color: colors.primary,
  },
  buttonOutlineText: {
    ...typographyStyles.button,
    color: colors.primary,
  },
  buttonGhostText: {
    ...typographyStyles.button,
    color: colors.primary,
  },
  buttonDangerText: {
    ...typographyStyles.button,
    color: colors.errorForeground,
  },
  buttonTextCompact: {
    ...typographyStyles.buttonCompact,
  },
  buttonTextLarge: {
    ...typographyStyles.button,
    fontSize: typography.size.callout,
  },

  // Icon Button
  iconButton: {
    width: componentDimensions.iconButtonSize.md,
    height: componentDimensions.iconButtonSize.md,
    borderRadius: radius.button,
    justifyContent: 'center',
    alignItems: 'center',
  },
  iconButtonCircular: {
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    ...shadow.sm,
  },
  iconButtonCompact: {
    width: componentDimensions.iconButtonSize.sm,
    height: componentDimensions.iconButtonSize.sm,
  },
  iconButtonFilled: {
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    ...shadow.sm,
  },
  iconButtonTinted: {
    backgroundColor: colors.surfaceSecondary,
  },
  iconButtonDestructive: {
    backgroundColor: colors.errorPale,
    borderWidth: borders.thin,
    borderColor: colors.errorBorder,
  },

  // Inputs
  inputContainer: {
    marginBottom: layout.formFieldGap,
  },
  inputLabelRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: layout.formLabelGap,
  },
  fieldLabel: {
    fontFamily: typography.fontFamily.semibold,
    color: colors.textPrimary,
    fontWeight: typography.weight.semibold,
    fontSize: typography.size.sub,
  },
  fieldRequiredMark: {
    color: colors.error,
    fontWeight: typography.weight.bold,
  },
  inputHint: {
    fontFamily: typography.fontFamily.regular,
    color: colors.textSecondary,
    fontSize: typography.size.tiny,
  },
  inputWrapper: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    borderRadius: radius.input,
    minHeight: componentDimensions.inputHeight.default,
    paddingHorizontal: space.md,
  },
  inputWrapperFocused: {
    borderColor: colors.accent,
    borderWidth: borders.medium,
    backgroundColor: colors.surface,
    ...shadow.sm,
  },
  inputWrapperError: {
    borderColor: colors.error,
    backgroundColor: colors.errorPale,
  },
  inputWrapperDisabled: {
    backgroundColor: colors.surfaceMuted,
    borderColor: colors.borderSubtle,
  },
  inputWrapperMultiline: {
    alignItems: 'flex-start',
    paddingVertical: space.sm,
  },
  inputLeadingIcon: {
    marginRight: space.sm,
  },
  inputTrailingAction: {
    marginLeft: space.xs,
    justifyContent: 'center',
    alignItems: 'center',
    minWidth: 36,
    minHeight: 36,
  },
  input: {
    flex: 1,
    fontFamily: typography.fontFamily.regular,
    color: colors.textPrimary,
    fontSize: typography.size.callout,
    minHeight: layout.minTouchTarget,
  },
  inputDisabledText: {
    color: colors.textSecondary,
  },
  inputMultiline: {
    minHeight: componentDimensions.inputHeight.multiline,
    textAlignVertical: 'top',
  },
  inputHelperText: {
    ...typographyStyles.caption,
    marginTop: 5,
  },
  inputErrorRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    marginTop: 5,
  },
  inputErrorText: {
    fontFamily: typography.fontFamily.medium,
    color: colors.error,
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
    flex: 1,
  },

  // Search
  searchContainer: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.surface,
    borderRadius: radius.input,
    borderWidth: borders.thin,
    borderColor: colors.border,
    paddingHorizontal: space.md,
    minHeight: componentDimensions.inputHeight.search,
    marginBottom: layout.componentGap,
    gap: layout.itemGap,
    ...shadow.sm,
  },
  searchContainerFocused: {
    borderColor: colors.accent,
    borderWidth: borders.medium,
  },
  searchInput: {
    flex: 1,
    fontFamily: typography.fontFamily.regular,
    color: colors.textPrimary,
    fontSize: typography.size.body,
    minHeight: layout.minTouchTarget,
  },
  clearSearchBtn: {
    padding: space.xs,
    minWidth: 36,
    minHeight: 36,
    justifyContent: 'center',
    alignItems: 'center',
  },

  // Notice Banner
  noticeBanner: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: layout.componentGap,
    padding: layout.cardPaddingCompact,
    borderRadius: radius.button,
    borderWidth: borders.thin,
    marginBottom: layout.componentGap,
  },
  noticeTitle: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: typography.size.sub,
    fontWeight: typography.weight.semibold,
    marginBottom: space.xxs,
  },
  noticeMessage: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
  },

  // Empty State
  emptyContainer: {
    alignItems: 'center',
    paddingVertical: space.xxxl,
    paddingHorizontal: space.xl,
  },
  emptyIconCircle: {
    width: componentDimensions.emptyIconSize,
    height: componentDimensions.emptyIconSize,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceSecondary,
    justifyContent: 'center',
    alignItems: 'center',
    marginBottom: space.md,
  },
  emptyTitle: {
    ...typographyStyles.cardTitle,
    textAlign: 'center',
  },
  emptyDetail: {
    ...typographyStyles.bodySecondary,
    textAlign: 'center',
    marginTop: 6,
    maxWidth: 420,
  },

  // Loading & Error
  loadingContainer: {
    padding: space.xxxl,
    alignItems: 'center',
    gap: layout.componentGap,
  },
  loadingText: {
    ...typographyStyles.bodySecondary,
  },
  errorPanel: {
    borderColor: colors.errorBorder,
    backgroundColor: colors.errorPale,
  },
  errorHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: layout.itemGap,
    marginBottom: space.xs,
  },
  errorTitle: {
    ...typographyStyles.cardTitle,
    color: colors.error,
  },
  errorDetail: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    marginBottom: space.md,
  },

  // Skeleton
  skeletonCard: {
    backgroundColor: colors.surface,
    borderRadius: radius.card,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: layout.cardPadding,
    gap: layout.itemGap,
  },
  skeletonLineShort: {
    width: '40%',
    height: 14,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.xs,
  },
  skeletonLineLong: {
    width: '85%',
    height: 12,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.xs,
  },

  // Record Row
  row: {
    paddingVertical: space.md,
    flexDirection: 'row',
    alignItems: 'center',
    borderBottomColor: colors.borderSubtle,
    borderBottomWidth: borders.hairline,
  },
  rowIconContainer: {
    width: componentDimensions.rowIconContainerSize,
    height: componentDimensions.rowIconContainerSize,
    borderRadius: radius.sm,
    backgroundColor: colors.surfaceSecondary,
    justifyContent: 'center',
    alignItems: 'center',
    marginRight: space.md,
  },
  rowTitle: {
    ...typographyStyles.cardTitle,
    marginBottom: space.xxs,
  },
  rowDescription: {
    ...typographyStyles.caption,
  },
  rowRightText: {
    fontFamily: typography.fontFamily.semibold,
    color: colors.primary,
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
    fontFamily: typography.fontFamily.medium,
    color: colors.error,
    fontSize: typography.size.small,
    lineHeight: typography.lineHeight.small,
    flex: 1,
  },
});
