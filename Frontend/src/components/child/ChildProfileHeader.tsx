import React from 'react';
import { StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { Avatar, Button, Card, Tag } from '../Ui';
import type { Child, GoalItem } from '../../data/domain';
import { childAge } from '../../data/domain';
import { colors, layout, space, typography, typographyStyles } from '../../theme/tokens';
import {
  formatDiagnosisList,
  formatTargetsList,
  getSeverityVisual,
  type ChildProfileCapabilities,
} from './helpers';

export interface ChildProfileHeaderProps {
  child: Child;
  caps: ChildProfileCapabilities;
  goals?: GoalItem[] | null;
  onOpenReport: () => void;
  onEditIntake?: () => void;
  onOpenAdminReport?: () => void;
}

/**
 * Calm, scannable child identity header summarizing clinical tier, diagnoses,
 * active focus areas, and role-permitted profile actions.
 */
export function ChildProfileHeader({
  child,
  caps,
  goals,
  onOpenReport,
  onEditIntake,
  onOpenAdminReport,
}: ChildProfileHeaderProps) {
  const { width } = useWindowDimensions();
  const isCompact = width < layout.tabletBreakpoint;

  const age = childAge(child);
  const severity = getSeverityVisual(child.severity);
  const diagnoses = formatDiagnosisList(child.diagnosis);
  const targets = formatTargetsList(child.therapy_targets);
  const activeGoalCount = (goals ?? []).filter(
    (g) => g.status === 'active' || g.status === 'accepted'
  ).length;

  const genderLabel =
    child.gender === 'boy'
      ? 'Boy'
      : child.gender === 'girl'
        ? 'Girl'
        : child.gender === 'other'
          ? 'Child'
          : undefined;

  const metaParts = [
    child.nickname ? `"${child.nickname}"` : undefined,
    age === null ? undefined : `${age} yrs`,
    genderLabel,
    child.parent_name ? `Guardian: ${child.parent_name}` : undefined,
  ].filter(Boolean);

  return (
    <Card variant="clinical" padding={isCompact ? 'compact' : 'default'} style={localStyles.card}>
      <View style={[localStyles.topRow, isCompact && localStyles.topRowStacked]}>
        <View style={localStyles.identityCluster}>
          <Avatar
            name={child.name}
            imageUrl={child.avatar_url_signed ?? child.photo_url_signed}
            role="child"
            size={isCompact ? 'lg' : 'xl'}
          />
          <View style={localStyles.titleCol}>
            <View style={localStyles.nameRow}>
              <Text accessibilityRole="header" style={localStyles.name} numberOfLines={2}>
                {child.name}
              </Text>
              <Tag tone={severity.tone} size="compact">
                {severity.label}
              </Tag>
            </View>
            {metaParts.length > 0 ? (
              <Text style={localStyles.metaText} numberOfLines={2}>
                {metaParts.join(' · ')}
              </Text>
            ) : null}
          </View>
        </View>

        <View style={localStyles.actionsRow}>
          <Button
            label="Progress Report"
            variant="secondary"
            size="small"
            leadingIcon="activity"
            fullWidth={false}
            onPress={onOpenReport}
          />
          {caps.canEditChildIntake && onEditIntake ? (
            <Button
              label="Edit Intake"
              variant="outline"
              size="small"
              leadingIcon="edit"
              fullWidth={false}
              onPress={onEditIntake}
            />
          ) : null}
          {caps.canOpenAdminReport && onOpenAdminReport ? (
            <Button
              label="Oversight"
              variant="outline"
              size="small"
              leadingIcon="file-text"
              fullWidth={false}
              onPress={onOpenAdminReport}
            />
          ) : null}
        </View>
      </View>

      {diagnoses.length > 0 || targets.length > 0 || activeGoalCount > 0 ? (
        <View style={localStyles.tagsSection}>
          {diagnoses.slice(0, 3).map((d) => (
            <Tag key={`diag-${d}`} tone="blue" size="compact">
              {d}
            </Tag>
          ))}
          {targets.slice(0, 3).map((t) => (
            <Tag key={`target-${t}`} tone="teal" size="compact">
              {t}
            </Tag>
          ))}
          {activeGoalCount > 0 ? (
            <Tag tone="purple" size="compact" icon="check">
              {activeGoalCount} active {activeGoalCount === 1 ? 'goal' : 'goals'}
            </Tag>
          ) : null}
        </View>
      ) : null}
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginBottom: space.md,
  },
  topRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.md,
  },
  topRowStacked: {
    flexDirection: 'column',
    alignItems: 'stretch',
  },
  identityCluster: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    flex: 1,
    minWidth: 0,
  },
  titleCol: {
    flex: 1,
    minWidth: 0,
  },
  nameRow: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  name: {
    ...typographyStyles.pageTitle,
    fontSize: typography.size.titleLg,
    lineHeight: typography.lineHeight.titleLg,
    color: colors.primary,
    flexShrink: 1,
  },
  metaText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 3,
  },
  actionsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    gap: space.xs,
  },
  tagsSection: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
  },
});
