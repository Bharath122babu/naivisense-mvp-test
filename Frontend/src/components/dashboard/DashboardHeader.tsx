import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { Tag, type Tone } from '../Ui';
import { colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { formatDashboardDate } from '../dashboards/helpers';

export interface DashboardHeaderProps {
  eyebrow: string;
  title: string;
  subtitle: string;
  roleLabel: string;
  roleTone?: Tone;
  metaPill?: string;
  metaTone?: Tone;
  dateLabel?: string;
}

/**
 * Calm contextual greeting strip rendered inside `<Screen>`.
 * Complements `Shell`'s persistent navigation bar without duplicating navigation or user controls.
 */
export function DashboardHeader({
  eyebrow,
  title,
  subtitle,
  roleLabel,
  roleTone = 'blue',
  metaPill,
  metaTone = 'teal',
  dateLabel,
}: DashboardHeaderProps) {
  const displayDate = dateLabel ?? formatDashboardDate();

  return (
    <View style={localStyles.container}>
      <View style={localStyles.topRow}>
        <Text style={localStyles.eyebrow} numberOfLines={1}>
          {eyebrow.toUpperCase()}
        </Text>
        <View style={localStyles.badgesRow}>
          {metaPill ? (
            <Tag tone={metaTone} size="compact">
              {metaPill}
            </Tag>
          ) : null}
          <Tag tone={roleTone} size="compact">
            {roleLabel}
          </Tag>
        </View>
      </View>

      <Text accessibilityRole="header" style={localStyles.title}>
        {title}
      </Text>
      <Text style={localStyles.subtitle}>{subtitle}</Text>

      <View style={localStyles.dateRow}>
        <Text style={localStyles.dateText}>{displayDate}</Text>
      </View>
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    paddingTop: space.xxs,
    paddingBottom: space.md,
    marginBottom: space.md,
    borderBottomWidth: 1,
    borderBottomColor: colors.borderSubtle,
  },
  topRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.sm,
    marginBottom: space.xs,
  },
  eyebrow: {
    ...typographyStyles.label,
    color: colors.accent,
    letterSpacing: 0.9,
    flexShrink: 1,
  },
  badgesRow: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  title: {
    ...typographyStyles.pageTitle,
    color: colors.primary,
  },
  subtitle: {
    ...typographyStyles.bodySecondary,
    marginTop: space.xs,
    maxWidth: 640,
  },
  dateRow: {
    marginTop: space.sm,
    alignSelf: 'flex-start',
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.xs,
    paddingHorizontal: space.sm,
    paddingVertical: 3,
  },
  dateText: {
    ...typographyStyles.caption,
    color: colors.primary,
    fontSize: 11,
    fontWeight: typography.weight.semibold,
  },
});
