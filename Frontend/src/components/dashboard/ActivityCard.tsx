import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { Button, Card, StatusBadge, Tag } from '../Ui';
import { Icon } from '../Icons';
import { colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import type { HomeTaskView } from '../dashboards/helpers';

const TIME_LABEL: Record<HomeTaskView['timeOfDay'], string> = {
  morning: 'Morning',
  afternoon: 'Afternoon',
  evening: 'Evening',
};

/**
 * Calm, actionable daily home care task card for Parents.
 * Supports one-tap logging and guarded undo for pending today logs.
 */
export function ActivityCard({
  task,
  busy = false,
  onComplete,
  onUndo,
}: {
  task: HomeTaskView;
  busy?: boolean;
  onComplete: (taskId: string) => void;
  onUndo: (taskId: string) => void;
}) {
  const statusForBadge =
    task.logStatus === 'approved'
      ? 'approved'
      : task.logStatus === 'pending'
        ? 'pending'
        : undefined;

  return (
    <Card
      variant="clinical"
      padding="default"
      style={localStyles.card}
    >
      <View style={localStyles.topRow}>
        <View style={localStyles.metaRow}>
          <Tag tone="teal" size="compact" icon="clock">
            {TIME_LABEL[task.timeOfDay]} · {task.durationMin}m
          </Tag>
        </View>
        {statusForBadge ? (
          <StatusBadge
            status={statusForBadge}
            label={task.logStatus === 'approved' ? 'Verified' : 'Logged Today'}
            size="compact"
          />
        ) : (
          <Tag tone="neutral" size="compact">
            Due Today
          </Tag>
        )}
      </View>

      <Text style={localStyles.title}>{task.title}</Text>
      {task.description ? (
        <Text style={localStyles.desc} numberOfLines={2}>
          {task.description}
        </Text>
      ) : task.instructions.length > 0 ? (
        <Text style={localStyles.desc} numberOfLines={2}>
          {task.instructions[0]}
        </Text>
      ) : null}

      <View style={localStyles.actionRow}>
        {task.canComplete ? (
          <Button
            label="Mark Done"
            variant="primary"
            size="small"
            leadingIcon="check-circle"
            loading={busy}
            disabled={busy}
            fullWidth={false}
            onPress={() => onComplete(task.taskId)}
          />
        ) : task.canUndo ? (
          <View style={localStyles.loggedRow}>
            <View style={localStyles.loggedHint}>
              <Icon name="check" size={14} color={colors.success} />
              <Text style={localStyles.loggedText}>Awaiting clinician verification</Text>
            </View>
            <Button
              label="Undo"
              variant="ghost"
              size="small"
              loading={busy}
              disabled={busy}
              fullWidth={false}
              onPress={() => onUndo(task.taskId)}
            />
          </View>
        ) : (
          <View style={localStyles.loggedHint}>
            <Icon name="check-circle" size={15} color={colors.success} />
            <Text style={localStyles.loggedText}>Completed and verified by clinician</Text>
          </View>
        )}
      </View>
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
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.xs,
  },
  metaRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  title: {
    ...typographyStyles.cardTitle,
    color: colors.primary,
    marginTop: 2,
  },
  desc: {
    ...typographyStyles.bodySecondary,
    marginTop: space.xs,
  },
  actionRow: {
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
    borderRadius: radius.xs,
  },
  loggedRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  loggedHint: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
  },
  loggedText: {
    ...typographyStyles.caption,
    color: colors.success,
    fontWeight: typography.weight.semibold,
  },
});
