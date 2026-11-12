/**
 * Pure TypeScript specification helpers for the NaiviSense UI Component System.
 * Contains zero React/Native runtime imports so status mappings, keyboard specs,
 * touch-target geometry, and private media validation can be verified directly
 * in Node contract tests as well as mobile/web builds.
 */
import { roleTitle, type Role } from '../../data/domain';
import { backendMediaUri } from '../../lib/media';
import { colors, componentDimensions, layout, radius, space } from '../../theme/tokens';

export type ButtonVariant = 'primary' | 'secondary' | 'outline' | 'ghost' | 'destructive';
export type ButtonSize = 'small' | 'medium' | 'large';

export type CardVariant =
  | 'standard'
  | 'interactive'
  | 'metric'
  | 'information'
  | 'clinical'
  | 'status';

export type FieldType = 'text' | 'email' | 'phone' | 'password' | 'number' | 'multiline';

export type ClinicalStatus =
  | 'active'
  | 'pending'
  | 'approved'
  | 'rejected'
  | 'completed'
  | 'in_progress'
  | 'inactive'
  | 'warning'
  | 'error';

export type IdentityRole = Role | 'child';
export type AvatarSize = 'xs' | 'sm' | 'md' | 'lg' | 'xl';

export type StatusIconName =
  | 'check-circle'
  | 'clock'
  | 'x-circle'
  | 'check'
  | 'activity'
  | 'minus-circle'
  | 'alert-triangle'
  | 'alert-circle';

export type FieldIconName = 'mail' | 'phone' | 'lock' | 'calendar' | 'search' | 'user';

export interface StatusBadgeSpec {
  key: ClinicalStatus;
  label: string;
  backgroundColor: string;
  textColor: string;
  borderColor: string;
  icon: StatusIconName;
}

const STATUS_SPECS: Record<ClinicalStatus, StatusBadgeSpec> = {
  active: {
    key: 'active',
    label: 'Active',
    backgroundColor: colors.successPale,
    textColor: colors.success,
    borderColor: colors.successBorder,
    icon: 'check-circle',
  },
  approved: {
    key: 'approved',
    label: 'Approved',
    backgroundColor: colors.successPale,
    textColor: colors.success,
    borderColor: colors.successBorder,
    icon: 'check-circle',
  },
  completed: {
    key: 'completed',
    label: 'Completed',
    backgroundColor: colors.surfaceSoftTeal,
    textColor: colors.accent,
    borderColor: colors.accentBorder,
    icon: 'check',
  },
  pending: {
    key: 'pending',
    label: 'Pending',
    backgroundColor: colors.warningPale,
    textColor: colors.warning,
    borderColor: colors.warningBorder,
    icon: 'clock',
  },
  in_progress: {
    key: 'in_progress',
    label: 'In Progress',
    backgroundColor: colors.infoPale,
    textColor: colors.info,
    borderColor: colors.infoBorder,
    icon: 'activity',
  },
  rejected: {
    key: 'rejected',
    label: 'Rejected',
    backgroundColor: colors.errorPale,
    textColor: colors.error,
    borderColor: colors.errorBorder,
    icon: 'x-circle',
  },
  inactive: {
    key: 'inactive',
    label: 'Inactive',
    backgroundColor: colors.surfaceSecondary,
    textColor: colors.textSecondary,
    borderColor: colors.border,
    icon: 'minus-circle',
  },
  warning: {
    key: 'warning',
    label: 'Warning',
    backgroundColor: colors.warningPale,
    textColor: colors.warning,
    borderColor: colors.warningBorder,
    icon: 'alert-triangle',
  },
  error: {
    key: 'error',
    label: 'Error',
    backgroundColor: colors.errorPale,
    textColor: colors.error,
    borderColor: colors.errorBorder,
    icon: 'alert-circle',
  },
};

/**
 * Normalizes any status value (e.g. "IN_PROGRESS", "cancelled", "verified")
 * to a uniform semantic badge specification with colour + icon.
 */
export function resolveStatusBadgeSpec(status: string | ClinicalStatus): StatusBadgeSpec {
  const normalized = String(status || '')
    .trim()
    .toLowerCase()
    .replace(/[\s-]+/g, '_');

  if (normalized in STATUS_SPECS) {
    return STATUS_SPECS[normalized as ClinicalStatus];
  }
  if (normalized === 'verified' || normalized === 'accepted' || normalized === 'ready') {
    return STATUS_SPECS.approved;
  }
  if (normalized === 'scheduled' || normalized === 'ongoing' || normalized === 'processing') {
    return STATUS_SPECS.in_progress;
  }
  if (normalized === 'submitted' || normalized === 'under_review' || normalized === 'requested' || normalized === 'waiting') {
    return STATUS_SPECS.pending;
  }
  if (normalized === 'cancelled' || normalized === 'declined' || normalized === 'suspended' || normalized === 'denied') {
    return STATUS_SPECS.rejected;
  }
  if (normalized === 'resolved' || normalized === 'done' || normalized === 'paid' || normalized === 'closed') {
    return STATUS_SPECS.completed;
  }
  if (normalized === 'failed' || normalized === 'overdue') {
    return STATUS_SPECS.error;
  }
  if (normalized === 'archived' || normalized === 'disabled' || normalized === 'paused' || normalized === 'draft') {
    return STATUS_SPECS.inactive;
  }
  if (normalized === 'caution' || normalized === 'attention') {
    return STATUS_SPECS.warning;
  }
  return {
    ...STATUS_SPECS.inactive,
    label: status ? String(status).replace(/_/g, ' ') : 'Inactive',
  };
}

/** Button geometry including accessible minimum touch target hitSlop */
export function resolveButtonGeometry(size: ButtonSize) {
  const minTarget = layout.minTouchTarget; // 44px
  const map = {
    small: {
      minHeight: componentDimensions.buttonHeight.compact, // 38
      paddingHorizontal: space.md,
      iconSize: 15,
      hitSlopVertical: Math.max(0, Math.ceil((minTarget - componentDimensions.buttonHeight.compact) / 2)),
    },
    medium: {
      minHeight: componentDimensions.buttonHeight.default, // 48
      paddingHorizontal: space.xl,
      iconSize: 18,
      hitSlopVertical: 0,
    },
    large: {
      minHeight: componentDimensions.buttonHeight.large, // 52
      paddingHorizontal: space.xxl,
      iconSize: 20,
      hitSlopVertical: 0,
    },
  };
  return map[size];
}

export interface InputVariantBehavior {
  keyboardType: 'default' | 'email-address' | 'phone-pad' | 'numeric';
  autoCapitalize: 'none' | 'sentences' | 'words' | 'characters';
  autoComplete: 'off' | 'email' | 'tel' | 'current-password';
  secureByDefault: boolean;
  multiline: boolean;
  defaultIcon?: FieldIconName;
}

/** Resolves semantic keyboard, autocomplete, security and icon behavior by field variant */
export function resolveInputVariant(type: FieldType = 'text'): InputVariantBehavior {
  switch (type) {
    case 'email':
      return {
        keyboardType: 'email-address',
        autoCapitalize: 'none',
        autoComplete: 'email',
        secureByDefault: false,
        multiline: false,
        defaultIcon: 'mail',
      };
    case 'phone':
      return {
        keyboardType: 'phone-pad',
        autoCapitalize: 'none',
        autoComplete: 'tel',
        secureByDefault: false,
        multiline: false,
        defaultIcon: 'phone',
      };
    case 'password':
      return {
        keyboardType: 'default',
        autoCapitalize: 'none',
        autoComplete: 'current-password',
        secureByDefault: true,
        multiline: false,
        defaultIcon: 'lock',
      };
    case 'number':
      return {
        keyboardType: 'numeric',
        autoCapitalize: 'none',
        autoComplete: 'off',
        secureByDefault: false,
        multiline: false,
      };
    case 'multiline':
      return {
        keyboardType: 'default',
        autoCapitalize: 'sentences',
        autoComplete: 'off',
        secureByDefault: false,
        multiline: true,
      };
    case 'text':
    default:
      return {
        keyboardType: 'default',
        autoCapitalize: 'sentences',
        autoComplete: 'off',
        secureByDefault: false,
        multiline: false,
      };
  }
}

/** Extracts 1–2 uppercase initials cleanly */
export function getInitials(name?: string | null): string {
  const clean = (name || '').trim();
  if (!clean) return 'U';
  const parts = clean.split(/\s+/).filter(Boolean);
  if (parts.length >= 2 && parts[0] && parts[1]) {
    return `${parts[0][0] ?? ''}${parts[1][0] ?? ''}`.toUpperCase();
  }
  return clean.slice(0, 2).toUpperCase();
}

/** Human-readable label for all 7 user roles + Child profile */
export function resolveIdentityRoleLabel(role?: IdentityRole): string {
  if (!role) return 'Member';
  if (role === 'child') return 'Child Profile';
  return roleTitle(role);
}

/** Dimensions & font sizes for Avatar variants */
export function resolveAvatarDimensions(size: AvatarSize) {
  const map: Record<AvatarSize, { px: number; fontSize: number; dotSize: number; radius: number }> = {
    xs: { px: componentDimensions.avatarSize.xs, fontSize: 10, dotSize: 7, radius: radius.full },
    sm: { px: componentDimensions.avatarSize.sm, fontSize: 12, dotSize: 9, radius: radius.full },
    md: { px: componentDimensions.avatarSize.md, fontSize: 14, dotSize: 10, radius: radius.full },
    lg: { px: componentDimensions.avatarSize.lg, fontSize: 18, dotSize: 12, radius: radius.full },
    xl: { px: componentDimensions.avatarSize.xl, fontSize: 22, dotSize: 14, radius: radius.full },
  };
  return map[size];
}

/**
 * Guards private profile photo URIs through the signed backend media validator.
 * Rejects unauthenticated, unsigned, or cross-origin URLs so Avatar always falls back safely.
 */
export function resolveSafeAvatarUri(
  apiBase: string | null | undefined,
  signedPath: unknown
): string | null {
  if (!apiBase || typeof signedPath !== 'string' || !signedPath.trim()) {
    return null;
  }
  return backendMediaUri(apiBase, signedPath);
}

export function isValidIsoDateString(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const [y, m, d] = value.split('-').map(Number);
  if (!y || !m || !d) return false;
  const dt = new Date(Date.UTC(y, m - 1, d));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === m - 1 && dt.getUTCDate() === d;
}
