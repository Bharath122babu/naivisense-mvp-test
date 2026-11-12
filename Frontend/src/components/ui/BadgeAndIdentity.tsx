import React, { useEffect, useState } from 'react';
import {
  Image,
  Pressable,
  StyleSheet,
  Text,
  View,
  type StyleProp,
  type ViewStyle,
} from 'react-native';
import { api } from '../../api/session';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Icon, type IconName } from '../Icons';
import {
  getInitials,
  resolveAvatarDimensions,
  resolveIdentityRoleLabel,
  resolveSafeAvatarUri,
  resolveStatusBadgeSpec,
  type AvatarSize,
  type ClinicalStatus,
  type IdentityRole,
} from './specs';
import { styles } from './styles';

export type Tone = 'blue' | 'green' | 'teal' | 'red' | 'amber' | 'neutral' | 'purple';

export interface TagProps {
  children: React.ReactNode;
  tone?: Tone;
  size?: 'compact' | 'regular';
  icon?: IconName;
  accessibilityLabel?: string;
  style?: StyleProp<ViewStyle>;
}

/** Semantic Pill / Badge with optional leading icon */
export function Tag({
  children,
  tone = 'blue',
  size = 'regular',
  icon,
  accessibilityLabel,
  style,
}: TagProps) {
  const bgMap: Record<Tone, string> = {
    blue: colors.primaryPale,
    green: colors.successPale,
    teal: colors.accentPale,
    red: colors.errorPale,
    amber: colors.warningPale,
    neutral: colors.surfaceSecondary,
    purple: colors.clinicalCategoryPale,
  };
  const fgMap: Record<Tone, string> = {
    blue: colors.primary,
    green: colors.success,
    teal: colors.accent,
    red: colors.error,
    amber: colors.warning,
    neutral: colors.textSecondary,
    purple: colors.clinicalCategory,
  };
  const borderMap: Record<Tone, string> = {
    blue: colors.primaryBorder,
    green: colors.successBorder,
    teal: colors.accentBorder,
    red: colors.errorBorder,
    amber: colors.warningBorder,
    neutral: colors.border,
    purple: colors.clinicalCategoryBorder,
  };

  return (
    <View
      accessibilityLabel={accessibilityLabel}
      style={[
        styles.tagRoot,
        {
          backgroundColor: bgMap[tone],
          borderColor: borderMap[tone],
          paddingVertical: size === 'compact' ? 3 : 5,
          paddingHorizontal: size === 'compact' ? space.sm : 11,
        },
        style,
      ]}
    >
      {icon ? <Icon name={icon} size={size === 'compact' ? 11 : 12} color={fgMap[tone]} /> : null}
      <Text
        style={[
          styles.tagText,
          { color: fgMap[tone], fontSize: size === 'compact' ? 10 : typography.size.tiny },
        ]}
        numberOfLines={1}
      >
        {children}
      </Text>
    </View>
  );
}

export const Badge = Tag;

export interface StatusBadgeProps {
  status: ClinicalStatus | string;
  label?: string;
  size?: 'compact' | 'regular';
  showIcon?: boolean;
  style?: StyleProp<ViewStyle>;
}

/**
 * Standardized Clinical Status Badge.
 * Guarantees uniform semantic color + non-color leading icon across every role and screen.
 */
export function StatusBadge({
  status,
  label,
  size = 'regular',
  showIcon = true,
  style,
}: StatusBadgeProps) {
  const spec = resolveStatusBadgeSpec(status);
  const displayLabel = label ?? spec.label;

  return (
    <View
      accessibilityRole="text"
      accessibilityLabel={`Status: ${displayLabel}`}
      style={[
        styles.tagRoot,
        {
          backgroundColor: spec.backgroundColor,
          borderColor: spec.borderColor,
          paddingVertical: size === 'compact' ? 3 : 5,
          paddingHorizontal: size === 'compact' ? space.sm : 10,
        },
        style,
      ]}
    >
      {showIcon ? (
        <Icon name={spec.icon} size={size === 'compact' ? 11 : 12} color={spec.textColor} />
      ) : null}
      <Text
        style={[
          styles.tagText,
          {
            color: spec.textColor,
            fontSize: size === 'compact' ? 10 : typography.size.tiny,
          },
        ]}
        numberOfLines={1}
      >
        {displayLabel}
      </Text>
    </View>
  );
}

export interface AvatarProps {
  name?: string | null;
  imageUrl?: string | null;
  apiBase?: string | null;
  role?: IdentityRole;
  size?: AvatarSize;
  status?: ClinicalStatus | string;
  accessibilityLabel?: string;
  style?: StyleProp<ViewStyle>;
}

/**
 * Identity Avatar for all 7 user roles and Child profiles.
 * Enforces signed backend media validation via backendMediaUri and falls back
 * gracefully to clean high-contrast initials on missing or failed images.
 */
export function Avatar({
  name,
  imageUrl,
  apiBase,
  role,
  size = 'md',
  status,
  accessibilityLabel,
  style,
}: AvatarProps) {
  const effectiveApiBase = apiBase ?? api?.baseUrl;
  const safeUri = resolveSafeAvatarUri(effectiveApiBase, imageUrl);
  const [imgFailed, setImgFailed] = useState(false);

  useEffect(() => {
    setImgFailed(false);
  }, [safeUri]);

  const dims = resolveAvatarDimensions(size);
  const initials = getInitials(name);
  const roleLabel = resolveIdentityRoleLabel(role);
  const isChild = role === 'child';

  const bgColor = isChild ? colors.surfaceSoftTeal : colors.surfaceSecondary;
  const fgColor = isChild ? colors.accent : colors.primary;
  const borderColor = isChild ? colors.accentBorder : colors.primaryBorder;

  const statusSpec = status ? resolveStatusBadgeSpec(status) : null;

  return (
    <View
      accessibilityRole="image"
      accessibilityLabel={accessibilityLabel ?? `${name || roleLabel} avatar`}
      style={[
        localStyles.avatarRoot,
        {
          width: dims.px,
          height: dims.px,
          borderRadius: dims.radius,
          backgroundColor: bgColor,
          borderColor,
        },
        style,
      ]}
    >
      {safeUri && !imgFailed ? (
        <Image
          source={{ uri: safeUri }}
          onError={() => setImgFailed(true)}
          resizeMode="cover"
          style={{
            width: dims.px - 2,
            height: dims.px - 2,
            borderRadius: dims.radius,
          }}
        />
      ) : (
        <Text
          style={[
            localStyles.avatarInitials,
            { color: fgColor, fontSize: dims.fontSize },
          ]}
          numberOfLines={1}
        >
          {initials}
        </Text>
      )}
      {statusSpec ? (
        <View
          accessibilityLabel={`Status ${statusSpec.label}`}
          style={[
            localStyles.statusDot,
            {
              width: dims.dotSize,
              height: dims.dotSize,
              borderRadius: radius.full,
              backgroundColor: statusSpec.textColor,
              borderColor: colors.surface,
            },
          ]}
        />
      ) : null}
    </View>
  );
}

export interface UserIdentityProps {
  name: string;
  role?: IdentityRole;
  supportingText?: string;
  imageUrl?: string | null;
  apiBase?: string | null;
  size?: AvatarSize;
  status?: ClinicalStatus | string;
  showRoleLabel?: boolean;
  trailing?: React.ReactNode;
  onPress?: () => void;
  style?: StyleProp<ViewStyle>;
}

/**
 * Composable Identity Row pairing Avatar, name, supporting copy, and optional status/role metadata.
 */
export function UserIdentity({
  name,
  role,
  supportingText,
  imageUrl,
  apiBase,
  size = 'md',
  status,
  showRoleLabel = false,
  trailing,
  onPress,
  style,
}: UserIdentityProps) {
  const roleLabel = role ? resolveIdentityRoleLabel(role) : undefined;
  const secondaryLine = supportingText ?? (showRoleLabel ? roleLabel : undefined);

  const inner = (
    <View style={[localStyles.identityRow, style]}>
      <Avatar
        name={name}
        imageUrl={imageUrl}
        apiBase={apiBase}
        role={role}
        size={size}
        status={status}
      />
      <View style={localStyles.identityTextCol}>
        <View style={localStyles.identityTopLine}>
          <Text style={localStyles.identityName} numberOfLines={1}>
            {name || roleLabel || 'Member'}
          </Text>
          {showRoleLabel && supportingText && roleLabel ? (
            <Tag tone="blue" size="compact">
              {roleLabel}
            </Tag>
          ) : null}
        </View>
        {secondaryLine ? (
          <Text style={localStyles.identitySub} numberOfLines={1}>
            {secondaryLine}
          </Text>
        ) : null}
      </View>
      {status && !trailing ? <StatusBadge status={status} size="compact" /> : null}
      {trailing}
    </View>
  );

  if (onPress) {
    return (
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`${name}${secondaryLine ? `, ${secondaryLine}` : ''}`}
        onPress={onPress}
        style={({ pressed }) => pressed && styles.pressedState}
      >
        {inner}
      </Pressable>
    );
  }
  return inner;
}

const localStyles = StyleSheet.create({
  avatarRoot: {
    borderWidth: borders.thin,
    justifyContent: 'center',
    alignItems: 'center',
    position: 'relative',
  },
  avatarInitials: {
    fontFamily: typography.fontFamily.bold,
    fontWeight: typography.weight.bold,
    letterSpacing: 0.2,
  },
  statusDot: {
    position: 'absolute',
    bottom: -1,
    right: -1,
    borderWidth: 1.5,
  },
  identityRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
  },
  identityTextCol: {
    flex: 1,
    minWidth: 0,
  },
  identityTopLine: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  identityName: {
    ...typographyStyles.cardTitle,
    flexShrink: 1,
  },
  identitySub: {
    ...typographyStyles.caption,
    marginTop: 1,
  },
});
