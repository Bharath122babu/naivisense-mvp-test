/**
 * NaiviSense Mobile Design System Tokens
 *
 * Brand Identity: NaiviSense — Calm, Precise and Human-Centred.
 * Light-theme clinical foundation shared uniformly across all 7 user roles
 * (Parent, Therapist, Lead Therapist, Centre Head, Dietician, Clinical Psychologist, Platform Admin).
 *
 * Pure TypeScript module (zero React Native runtime imports) so it remains testable
 * in Node contract suites and compatible across Expo Native (iOS/Android), Web, and Capacitor.
 */

const isReactNativeNative =
  (typeof navigator !== 'undefined' && navigator.product === 'ReactNative') ||
  (typeof globalThis !== 'undefined' &&
    ('__turboModuleProxy' in globalThis ||
      'RN$Bridgeless' in globalThis ||
      'nativeCallSyncHook' in globalThis));

const WEB_SANS_STACK =
  'Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif';
const WEB_MONO_STACK =
  'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", "Courier New", monospace';

export const fontFamily = {
  regular: isReactNativeNative ? 'Inter' : WEB_SANS_STACK,
  medium: isReactNativeNative ? 'Inter' : WEB_SANS_STACK,
  semibold: isReactNativeNative ? 'Inter' : WEB_SANS_STACK,
  bold: isReactNativeNative ? 'Inter' : WEB_SANS_STACK,
  mono: isReactNativeNative ? 'monospace' : WEB_MONO_STACK,
} as const;

/**
 * Brand & Semantic Color Palette
 * Every text-on-surface pairing is calibrated for WCAG AA (minimum 4.5:1) or AAA contrast.
 */
export const colors = {
  // Primary Brand & Navigation (Deep Ocean)
  primary: '#163F56',
  primaryForeground: '#FFFFFF',
  primaryDeep: '#0E2A3B',
  primaryLight: '#215370',
  primaryPale: '#EAF2F6',          // Secondary Surface tint
  primaryBorder: '#C3D5E0',

  // Primary Actions & Meaningful Interaction States (Clinical Teal)
  accent: '#0F766E',
  accentForeground: '#FFFFFF',
  accentDeep: '#0A544E',
  accentLight: '#149389',
  accentPale: '#E7F4F0',           // Soft Teal Surface
  accentBorder: '#B2DDD6',

  // Clinical Category / Domain Accent
  clinicalCategory: '#6E61A8',
  clinicalCategoryForeground: '#FFFFFF',
  clinicalCategoryPale: '#F2F0F9',
  clinicalCategoryBorder: '#D3CEEB',

  // Backgrounds & Surfaces
  background: '#F5F8FA',           // Application Background
  backgroundSubtle: '#EAF2F6',     // Secondary Canvas
  surface: '#FFFFFF',              // Primary Surface (Cards, Sheets)
  surfaceSecondary: '#EAF2F6',     // Secondary Surface
  surfaceSoftTeal: '#E7F4F0',      // Soft Teal Surface
  surfaceElevated: '#FFFFFF',      // Modals, Dialogs, Tooltips
  surfaceMuted: '#F5F8FA',         // Subtle inset / disabled controls
  scrim: 'rgba(23, 43, 58, 0.42)', // Modal / BottomSheet backdrop scrim

  // Text & Content
  textPrimary: '#172B3A',          // Deep Ink (14.55:1 on white)
  textSecondary: '#586C79',        // Muted Slate (5.47:1 on white)
  textMuted: '#586C79',            // Accessible Muted Slate for metadata/captions
  textSubtle: '#738591',           // Placeholders, disabled indicators
  textInverse: '#FFFFFF',

  // Borders & Dividers
  border: '#DCE6EB',               // Standard Border
  borderSubtle: '#E6EEF2',         // Hairline list dividers
  borderStrong: '#BACBD4',         // Prominent outlines
  divider: '#DCE6EB',

  // Semantic Feedback States
  success: '#26785F',
  successForeground: '#FFFFFF',
  successPale: '#E8F4F0',
  successBorder: '#B7DFD2',

  warning: '#9A6418',
  warningForeground: '#FFFFFF',
  warningPale: '#FDF6EA',
  warningBorder: '#F3DCAC',

  error: '#B5474A',
  errorForeground: '#FFFFFF',
  errorPale: '#FCEEEF',
  errorBorder: '#F1BDBF',

  info: '#356B91',
  infoForeground: '#FFFFFF',
  infoPale: '#EDF4F9',
  infoBorder: '#B9D4E6',
} as const;

/**
 * Backward-compatible color alias preserving all existing `color.*` token keys
 * while routing seamlessly to the new semantic palette.
 */
export const color = {
  // Brand & Primary (Deep Ocean)
  primary: colors.primary,
  primaryDeep: colors.primaryDeep,
  primaryLight: colors.primaryLight,
  primaryPale: colors.primaryPale,
  primaryBorder: colors.primaryBorder,

  // Secondary & Clinical Accent (Clinical Teal)
  teal: colors.accent,
  tealDeep: colors.accentDeep,
  tealLight: colors.accentLight,
  tealPale: colors.accentPale,
  tealBorder: colors.accentBorder,

  // Clinical Category
  category: colors.clinicalCategory,
  categoryPale: colors.clinicalCategoryPale,
  categoryBorder: colors.clinicalCategoryBorder,

  // Neutrals & Surfaces
  bg: colors.background,
  bgSubtle: colors.backgroundSubtle,
  surface: colors.surface,
  surfaceElevated: colors.surfaceElevated,
  surfaceMuted: colors.surfaceMuted,
  surfaceSecondary: colors.surfaceSecondary,
  surfaceSoftTeal: colors.surfaceSoftTeal,

  // Typography & Content
  ink: colors.textPrimary,
  inkSecondary: colors.textSecondary,
  inkMuted: colors.textMuted,
  inkSubtle: colors.textSubtle,
  inkInverse: colors.textInverse,

  // Dividers & Structure
  divider: colors.divider,
  dividerStrong: colors.borderStrong,
  border: colors.border,

  // Semantic Feedback States
  success: colors.success,
  successPale: colors.successPale,
  successBorder: colors.successBorder,

  warning: colors.warning,
  warningPale: colors.warningPale,
  warningBorder: colors.warningBorder,

  danger: colors.error,
  dangerPale: colors.errorPale,
  dangerBorder: colors.errorBorder,

  info: colors.info,
  infoPale: colors.infoPale,
  infoBorder: colors.infoBorder,

  // Compatibility aliases
  accent: colors.accent,
  muted: colors.textMuted,
  amber: colors.warning,
  slate50: colors.background,
  slate100: colors.backgroundSubtle,
  slate300: colors.borderStrong,
} as const;

/** Predictable 4pt/8pt spacing scale */
export const space = {
  none: 0,
  xxs: 2,
  xs: 4,
  sm: 8,
  md: 12,
  lg: 16,
  xl: 20,
  xxl: 24,
  xxxl: 32,
  huge: 48,
} as const;

export const spacing = space;

/** Semantic layout dimensions and structural spacing */
export const layout = {
  maxWidth: 880,
  tabletBreakpoint: 768,
  screenPaddingHorizontal: space.lg,  // 16
  screenPaddingVertical: space.md,    // 12
  screenBottomSafePadding: space.xxl, // 24
  scrollBottomPadding: 96,
  sectionSpacing: space.xl,           // 20
  cardPadding: space.lg,              // 16
  cardPaddingCompact: space.md,       // 12
  componentGap: space.md,             // 12
  itemGap: space.sm,                  // 8
  formFieldGap: space.lg,             // 16
  formLabelGap: 6,
  headerHeight: 56,
  navBarHeight: 56,
  sidebarWidth: 252,
  minTouchTarget: 44,
} as const;

/** Unified corner radius scale & component-level geometry */
export const radius = {
  none: 0,
  xs: 4,
  sm: 8,
  md: 10,
  lg: 14,
  xl: 18,
  xxl: 22,
  full: 9999,

  // Component semantic tokens
  card: 14,
  button: 10,
  input: 10,
  sheet: 22,
  dialog: 18,
  badge: 9999,
  chip: 8,
} as const;

export const round = radius;

/** Border widths */
export const borders = {
  none: 0,
  hairline: 0.5,
  thin: 1,
  medium: 1.5,
  thick: 2,
} as const;

/** Elevation steps matching native Android elevation & semantic layers */
export const elevation = {
  none: 0,
  low: 1,
  medium: 2,
  high: 4,
  highest: 8,
} as const;

/** Subtle shadows calibrated for light clinical surfaces (Deep Ocean tint) */
export const shadow = {
  none: {
    shadowColor: 'transparent',
    shadowOffset: { width: 0, height: 0 },
    shadowOpacity: 0,
    shadowRadius: 0,
    elevation: elevation.none,
  },
  sm: {
    shadowColor: '#163F56',
    shadowOffset: { width: 0, height: 1 },
    shadowOpacity: 0.04,
    shadowRadius: 3,
    elevation: elevation.low,
  },
  md: {
    shadowColor: '#163F56',
    shadowOffset: { width: 0, height: 2 },
    shadowOpacity: 0.07,
    shadowRadius: 8,
    elevation: elevation.medium,
  },
  lg: {
    shadowColor: '#163F56',
    shadowOffset: { width: 0, height: 4 },
    shadowOpacity: 0.1,
    shadowRadius: 16,
    elevation: elevation.high,
  },
} as const;

/** Standardised component dimensions */
export const componentDimensions = {
  buttonHeight: {
    compact: 38,
    default: 48,
    large: 52,
  },
  inputHeight: {
    default: 48,
    multiline: 96,
    search: 46,
  },
  iconButtonSize: {
    sm: 36,
    md: 44,
    lg: 48,
  },
  backButtonSize: 40,
  emptyIconSize: 60,
  rowIconContainerSize: 36,
  avatarSize: {
    xs: 24,
    sm: 34,
    md: 40,
    lg: 52,
    xl: 68,
  },
  iconSize: {
    xs: 14,
    sm: 16,
    md: 20,
    lg: 24,
    xl: 28,
  },
  tabIconWrapper: {
    width: 44,
    height: 28,
  },
} as const;

/** Typography scale & backward-compatible font properties */
export const typography = {
  font: fontFamily.regular,
  fontFamily: {
    base: fontFamily.regular,
    regular: fontFamily.regular,
    medium: fontFamily.medium,
    semibold: fontFamily.semibold,
    bold: fontFamily.bold,
    mono: fontFamily.mono,
  },
  size: {
    tiny: 11,
    small: 12,
    sub: 13,
    body: 14,
    callout: 15,
    titleSm: 16,
    titleMd: 18,
    titleLg: 22,
    titleXl: 24,
    display: 28,
  },
  lineHeight: {
    tiny: 15,
    small: 17,
    sub: 19,
    body: 21,
    callout: 22,
    titleSm: 22,
    titleMd: 24,
    titleLg: 28,
    titleXl: 30,
    display: 34,
  },
  weight: {
    regular: '400' as const,
    medium: '500' as const,
    semibold: '600' as const,
    bold: '700' as const,
    heavy: '700' as const, // Restrained clinical maximum to avoid overly heavy headings
  },
} as const;

/**
 * Semantic Typography Style Presets
 * Ready to spread cleanly into Text StyleSheet rules across Native and Web.
 */
export const typographyStyles = {
  display: {
    fontFamily: fontFamily.bold,
    fontSize: 28,
    lineHeight: 34,
    fontWeight: '700' as const,
    letterSpacing: -0.4,
    color: colors.textPrimary,
  },
  pageTitle: {
    fontFamily: fontFamily.bold,
    fontSize: 22,
    lineHeight: 28,
    fontWeight: '700' as const,
    letterSpacing: -0.3,
    color: colors.textPrimary,
  },
  sectionTitle: {
    fontFamily: fontFamily.semibold,
    fontSize: 17,
    lineHeight: 23,
    fontWeight: '600' as const,
    letterSpacing: -0.2,
    color: colors.textPrimary,
  },
  cardTitle: {
    fontFamily: fontFamily.semibold,
    fontSize: 15,
    lineHeight: 21,
    fontWeight: '600' as const,
    letterSpacing: -0.1,
    color: colors.textPrimary,
  },
  body: {
    fontFamily: fontFamily.regular,
    fontSize: 14,
    lineHeight: 21,
    fontWeight: '400' as const,
    color: colors.textPrimary,
  },
  bodySecondary: {
    fontFamily: fontFamily.regular,
    fontSize: 13,
    lineHeight: 19,
    fontWeight: '400' as const,
    color: colors.textSecondary,
  },
  caption: {
    fontFamily: fontFamily.regular,
    fontSize: 12,
    lineHeight: 17,
    fontWeight: '400' as const,
    color: colors.textSecondary,
  },
  label: {
    fontFamily: fontFamily.semibold,
    fontSize: 11,
    lineHeight: 15,
    fontWeight: '600' as const,
    letterSpacing: 0.5,
    textTransform: 'uppercase' as const,
    color: colors.textSecondary,
  },
  button: {
    fontFamily: fontFamily.semibold,
    fontSize: 14,
    lineHeight: 18,
    fontWeight: '600' as const,
    letterSpacing: 0.1,
  },
  buttonCompact: {
    fontFamily: fontFamily.semibold,
    fontSize: 13,
    lineHeight: 16,
    fontWeight: '600' as const,
    letterSpacing: 0.1,
  },
  numericData: {
    fontFamily: fontFamily.bold,
    fontSize: 20,
    lineHeight: 26,
    fontWeight: '700' as const,
    fontVariant: ['tabular-nums'] as const,
    letterSpacing: -0.2,
    color: colors.textPrimary,
  },
  clinicalData: {
    fontFamily: fontFamily.medium,
    fontSize: 14,
    lineHeight: 20,
    fontWeight: '500' as const,
    fontVariant: ['tabular-nums'] as const,
    color: colors.textPrimary,
  },
} as const;

/**
 * Reusable Motion Specifications
 * Prepared for reduced-motion accessibility support without tying to a specific animation runtime.
 */
export const motion = {
  duration: {
    instant: 0,
    micro: 120,     // Tactile press feedback (100–140 ms): buttons, interactive cards
    fast: 130,      // Fast interaction (120–140 ms): micro feedback, icon toggles, button press
    nav: 160,       // Navigation active-state interaction (140–180 ms)
    standard: 200,  // Standard interaction (180–220 ms): screen elements, focus transitions
    expand: 220,    // Expand/collapse (180–240 ms): accordions, inline details, drawers
    feedback: 220,  // Confirmation & modal transitions (180–260 ms)
    chart: 550,     // Chart animation (450–650 ms): clinical telemetry & progress curves
    shimmer: 1200,  // Restrained skeleton shimmer half-cycle (1000–1400 ms)
  },
  easing: {
    standard: 'cubic-bezier(0.2, 0.0, 0.0, 1.0)',
    decelerate: 'cubic-bezier(0.0, 0.0, 0.2, 1.0)',
    accelerate: 'cubic-bezier(0.4, 0.0, 1.0, 1.0)',
    sharp: 'cubic-bezier(0.4, 0.0, 0.6, 1.0)',
    bezier: {
      standard: [0.2, 0.0, 0.0, 1.0] as const,
      decelerate: [0.0, 0.0, 0.2, 1.0] as const,
      accelerate: [0.4, 0.0, 1.0, 1.0] as const,
      sharp: [0.4, 0.0, 0.6, 1.0] as const,
    },
  },
  screen: {
    enterDuration: 200,
    exitDuration: 150,
    translateY: 10,
  },
  button: {
    pressScale: 0.985,
    pressDuration: 120,
    releaseDuration: 140,
  },
  card: {
    pressScale: 0.988,
    pressDuration: 120,
    releaseDuration: 150,
  },
  nav: {
    tabPulseScale: 1.08,
    duration: 160,
  },
  modal: {
    enterDuration: 220,
    exitDuration: 160,
    sheetOffsetY: 28,
    dialogScale: 0.96,
  },
  accordion: {
    duration: 220,
    chevronDegrees: 180,
  },
  loading: {
    pulseMinOpacity: 0.48,
    pulseMaxOpacity: 0.9,
    pulseDuration: 1200,
  },
  chart: {
    duration: 550,
    staggerMs: 45,
  },
  /** Returns 0 ms when OS reduced-motion preference is active */
  resolveDuration: (durationMs: number, prefersReducedMotion = false): number =>
    prefersReducedMotion ? 0 : durationMs,
} as const;

/** Predictable z-index stacking layers */
export const zIndex = {
  base: 0,
  elevated: 1,
  sticky: 10,
  dropdown: 20,
  overlay: 30,
  drawer: 40,
  modal: 50,
  toast: 60,
  max: 100,
} as const;

export type ThemeMode = 'light';

export interface DesignTheme {
  mode: ThemeMode;
  colors: typeof colors;
  space: typeof space;
  spacing: typeof spacing;
  layout: typeof layout;
  radius: typeof radius;
  borders: typeof borders;
  elevation: typeof elevation;
  shadow: typeof shadow;
  componentDimensions: typeof componentDimensions;
  typography: typeof typography;
  typographyStyles: typeof typographyStyles;
  motion: typeof motion;
  zIndex: typeof zIndex;
}

/** Canonical polished light theme for NaiviSense */
export const lightTheme: DesignTheme = {
  mode: 'light',
  colors,
  space,
  spacing,
  layout,
  radius,
  borders,
  elevation,
  shadow,
  componentDimensions,
  typography,
  typographyStyles,
  motion,
  zIndex,
};

/**
 * Active theme reference locked to lightTheme in Phase 1 to prevent inconsistent
 * OS appearance overrides while keeping the structure extensible for future themes.
 */
export const theme: DesignTheme = lightTheme;
