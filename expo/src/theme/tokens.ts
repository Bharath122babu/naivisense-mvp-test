/**
 * NaiviSense Healthcare Design System Tokens
 * Calibrated for clarity, accessibility, and sensitive clinical environments.
 */

export const color = {
  // Brand & Primary
  primary: '#0F3D6E',         // Deep Clinical Navy - authority, calm, focus
  primaryDeep: '#0A2748',     // Headers, dark banners
  primaryLight: '#1A5391',    // Hover / pressed state
  primaryPale: '#EBF3FB',     // Tinted background / pill highlight
  primaryBorder: '#C9DEF4',   // Focus rings, active borders

  // Secondary & Clinical Accent
  teal: '#0D8275',            // Healing Teal - positive progress, health, verified
  tealDeep: '#085C52',        // Pressed / deep clinical
  tealLight: '#14A393',       // Highlights, charts
  tealPale: '#E7F7F4',        // Success / verified backgrounds
  tealBorder: '#B2EAE2',

  // Neutrals & Surfaces
  bg: '#F8FAFC',              // Clean canvas neutral
  bgSubtle: '#F1F5F9',        // Secondary canvas / table alternate
  surface: '#FFFFFF',         // Cards, modals, sheets
  surfaceElevated: '#FFFFFF', // Tooltips, elevated dropdowns
  surfaceMuted: '#F8FAFC',    // Input fields, disabled surfaces

  // Typography & Content
  ink: '#0F1E2E',             // High-contrast primary text (passes AAA)
  inkSecondary: '#415468',     // Explanatory copy, secondary titles
  inkMuted: '#6B8299',         // Meta labels, timestamps, helper text
  inkSubtle: '#94A3B8',        // Placeholders, disabled text
  inkInverse: '#FFFFFF',       // Text on dark/primary surfaces

  // Dividers & Structure
  divider: '#E2E8F0',         // Subtle card and list separators
  dividerStrong: '#CBD5E1',   // Structural outlines, active tabs
  border: '#E2E8F0',          // Standard card outline

  // Semantic Feedback States
  success: '#0D8A58',
  successPale: '#EAF8F1',
  successBorder: '#B1E7CE',

  warning: '#B45309',
  warningPale: '#FEF3C7',
  warningBorder: '#FCD34D',

  danger: '#DC2626',
  dangerPale: '#FEE2E2',
  dangerBorder: '#FCA5A5',

  info: '#1D6FD8',
  infoPale: '#EEF5FE',
  infoBorder: '#BFDBFE',

  // Compatibility aliases
  accent: '#0D8275',
  muted: '#6B8299',
  amber: '#B45309',
  slate50: '#F8FAFC',
  slate100: '#F1F5F9',
  slate300: '#CBD5E1',
} as const;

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

export const round = {
  none: 0,
  xs: 4,
  sm: 8,
  md: 12,
  lg: 16,
  xl: 22,
  full: 9999,
} as const;

export const radius = round;

export const shadow = {
  none: {
    shadowColor: 'transparent',
    shadowOffset: { width: 0, height: 0 },
    shadowOpacity: 0,
    shadowRadius: 0,
    elevation: 0,
  },
  sm: {
    shadowColor: '#0F2E59',
    shadowOffset: { width: 0, height: 1 },
    shadowOpacity: 0.04,
    shadowRadius: 3,
    elevation: 1,
  },
  md: {
    shadowColor: '#0F2E59',
    shadowOffset: { width: 0, height: 2 },
    shadowOpacity: 0.07,
    shadowRadius: 8,
    elevation: 2,
  },
  lg: {
    shadowColor: '#0F2E59',
    shadowOffset: { width: 0, height: 4 },
    shadowOpacity: 0.10,
    shadowRadius: 16,
    elevation: 4,
  },
} as const;

export const typography = {
  font: 'Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif',
  fontFamily: {
    base: 'Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif',
    medium: 'Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif',
    bold: 'Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif',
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
    titleXl: 26,
    display: 32,
  },
  weight: {
    regular: '400' as const,
    medium: '500' as const,
    semibold: '600' as const,
    bold: '700' as const,
    heavy: '800' as const,
  },
} as const;
