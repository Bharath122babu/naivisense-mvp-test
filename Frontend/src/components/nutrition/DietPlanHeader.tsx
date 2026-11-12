import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { prettyDate } from '../../data/domain';
import { borders, colors, space, typography, typographyStyles } from '../../theme/tokens';
import { Tag } from '../Ui';
import { DietPlanStatus } from './DietPlanStatus';

export interface DietPlanHeaderProps {
  title: string;
  status: string;
  statusLabel?: string;
  startDate?: string;
  endDate?: string;
  mealCount?: number;
  description?: string | null;
  internalNotes?: string | null;
}

export function DietPlanHeader({
  title,
  status,
  statusLabel,
  startDate,
  endDate,
  mealCount,
  description,
  internalNotes,
}: DietPlanHeaderProps) {
  const windowLabel =
    startDate && endDate
      ? `${prettyDate(startDate).split(',')[0]} – ${prettyDate(endDate).split(',')[0]}`
      : startDate
      ? `From ${prettyDate(startDate).split(',')[0]}`
      : null;

  return (
    <View style={localStyles.container}>
      <View style={localStyles.topRow}>
        <DietPlanStatus status={status} label={statusLabel} />
        {typeof mealCount === 'number' ? (
          <Tag tone="blue" size="compact">
            {`${mealCount} ${mealCount === 1 ? 'meal' : 'meals'}`}
          </Tag>
        ) : null}
        {windowLabel ? (
          <Tag tone="neutral" size="compact" icon="calendar">
            {windowLabel}
          </Tag>
        ) : null}
      </View>

      <Text style={localStyles.title}>{title}</Text>

      {description ? <Text style={localStyles.description}>{description}</Text> : null}

      {internalNotes ? (
        <View style={localStyles.internalNoteBox}>
          <Text style={localStyles.internalNoteLabel}>Clinician Internal Note</Text>
          <Text style={localStyles.internalNoteText}>{internalNotes}</Text>
        </View>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    gap: space.xs,
  },
  topRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    gap: space.xs,
    marginBottom: 2,
  },
  title: {
    ...typographyStyles.sectionTitle,
    color: colors.textPrimary,
  },
  description: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
  },
  internalNoteBox: {
    marginTop: space.xs,
    padding: space.sm,
    backgroundColor: colors.infoPale,
    borderWidth: borders.thin,
    borderColor: colors.infoBorder,
    borderRadius: space.sm,
    gap: 2,
  },
  internalNoteLabel: {
    ...typographyStyles.label,
    fontSize: typography.size.tiny,
    color: colors.info,
  },
  internalNoteText: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
  },
});
