import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { Button, Card, StatusBadge, Tag, type Tone } from '../Ui';
import { Icon, type IconName } from '../Icons';
import { colors, radius, space, typographyStyles } from '../../theme/tokens';

export interface PendingActionCardProps {
  title: string;
  subtitle?: string;
  meta?: string;
  icon?: IconName;
  status?: string;
  statusLabel?: string;
  tagLabel?: string;
  tagTone?: Tone;
  actionLabel?: string;
  onAction?: () => void;
  onPress?: () => void;
  tone?: 'primary' | 'teal' | 'warning' | 'danger' | 'info';
}

const TONE_MAP: Record<NonNullable<PendingActionCardProps['tone']>, { fg: string; bg: string }> = {
  primary: { fg: colors.primary, bg: colors.primaryPale },
  teal: { fg: colors.accent, bg: colors.accentPale },
  warning: { fg: colors.warning, bg: colors.warningPale },
  danger: { fg: colors.error, bg: colors.errorPale },
  info: { fg: colors.info, bg: colors.infoPale },
};

/**
 * Unified actionable review/queue item card across roles:
 * concerns, verification logs, diet consultation requests, join requests,
 * follow-ups, centre approvals, and failed system jobs.
 */
export function PendingActionCard({
  title,
  subtitle,
  meta,
  icon = 'alert-circle',
  status,
  statusLabel,
  tagLabel,
  tagTone = 'amber',
  actionLabel,
  onAction,
  onPress,
  tone = 'warning',
}: PendingActionCardProps) {
  const palette = TONE_MAP[tone];

  const topContent = (
    <View style={localStyles.topRow}>
      <View style={[localStyles.iconCircle, { backgroundColor: palette.bg }]}>
        <Icon name={icon} size={17} color={palette.fg} />
      </View>
      <View style={localStyles.content}>
        <View style={localStyles.badgesRow}>
          {tagLabel ? (
            <Tag tone={tagTone} size="compact">
              {tagLabel}
            </Tag>
          ) : null}
          {status ? <StatusBadge status={status} label={statusLabel} size="compact" /> : null}
          {meta ? (
            <Text style={localStyles.metaText} numberOfLines={1}>
              {meta}
            </Text>
          ) : null}
        </View>
        <Text style={localStyles.title} numberOfLines={2}>
          {title}
        </Text>
        {subtitle ? (
          <Text style={localStyles.subtitle} numberOfLines={2}>
            {subtitle}
          </Text>
        ) : null}
      </View>
      {onPress && !onAction ? (
        <Icon name="chevron-right" size={16} color={colors.textSecondary} />
      ) : null}
    </View>
  );

  // Avoid nesting <button> (Card.onPress) around an inner <Button onPress={onAction}> on web.
  if (actionLabel && onAction) {
    return (
      <Card variant="standard" padding="compact" style={localStyles.card}>
        {onPress ? (
          <Pressable onPress={onPress} accessibilityRole="button" accessibilityLabel={title}>
            {topContent}
          </Pressable>
        ) : (
          topContent
        )}
        <View style={localStyles.footerRow}>
          <Button
            label={actionLabel}
            variant="secondary"
            size="small"
            trailingIcon="chevron-right"
            fullWidth={false}
            onPress={onAction}
          />
        </View>
      </Card>
    );
  }

  return (
    <Card
      variant="standard"
      onPress={onPress}
      padding="compact"
      accessibilityLabel={title}
      style={localStyles.card}
    >
      {topContent}
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginBottom: space.sm,
  },
  topRow: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.md,
  },
  iconCircle: {
    width: 36,
    height: 36,
    borderRadius: radius.sm,
    justifyContent: 'center',
    alignItems: 'center',
    marginTop: 2,
  },
  content: {
    flex: 1,
    minWidth: 0,
  },
  badgesRow: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: 4,
  },
  metaText: {
    ...typographyStyles.caption,
    fontSize: 11,
    color: colors.textMuted,
    flexShrink: 1,
  },
  title: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  subtitle: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 3,
  },
  footerRow: {
    marginTop: space.sm,
    paddingTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
  },
});
