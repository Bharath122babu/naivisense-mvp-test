import React from 'react';
import { StyleSheet, View } from 'react-native';
import type { Child } from '../../data/domain';
import { space } from '../../theme/tokens';
import { Button, NoticeBanner, SectionHeader } from '../Ui';
import { HomePlanSection } from '../HomePlanSection';
import type { ChildProfileCapabilities } from './helpers';

export interface ChildHomePlansTabProps {
  child: Child;
  caps: ChildProfileCapabilities;
  onOpenToday?: () => void;
  onDataChanged?: () => void;
}

/**
 * Full clinical home-therapy plan view:
 * - Clinician AI draft review/edit/approval (read-only preview for non-managing staff, hidden from parents)
 * - Active home plan grouped by time of day with guidelines, Do's/Don'ts, safety rules, and recent logs
 * - Edit approved plan with immutability lock on tasks that already have caregiver submissions
 */
export function ChildHomePlansTab({
  child,
  caps,
  onOpenToday,
  onDataChanged,
}: ChildHomePlansTabProps) {
  return (
    <View style={localStyles.container}>
      <SectionHeader title="Home Therapy Plan" />

      {caps.canLogHomeTasks && onOpenToday ? (
        <View style={localStyles.parentBanner}>
          <NoticeBanner
            tone="teal"
            title="Daily Home Routine"
            message="Complete scheduled activities and track daily progress in the Today tab."
          />
          <Button
            label="Go to Today's Activities"
            variant="secondary"
            size="small"
            leadingIcon="check-circle"
            fullWidth={false}
            onPress={onOpenToday}
          />
        </View>
      ) : null}

      <HomePlanSection child={child} onDataChanged={onDataChanged} />
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    gap: space.md,
  },
  parentBanner: {
    gap: space.sm,
    alignItems: 'flex-start',
  },
});
