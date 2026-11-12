import React, { useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { asMessage } from '../api/client';
import { workflows } from '../api/workflowRuntime';
import { data } from '../data/repositories';
import type { DietPlan, Meal } from '../data/domain';
import { centreDate, isScheduled, loggedFor, planCurrent } from '../lib/schedule';
import { useRemote } from '../hooks/useRemote';
import { colors, space, typography, typographyStyles } from '../theme/tokens';
import {
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  SectionHeader,
  StatusBadge,
  Tag,
} from './Ui';
import { normalizeMealFood, sortMealsByTime } from './child/helpers';

/** Parent meal completion with ConfirmationDialog; no local status is trusted until the server responds. */
export function DietMealCheckIn({
  plan,
  onChanged,
}: {
  plan: DietPlan;
  onChanged?: () => void;
}) {
  const logs = useRemote(() => data.care.mealLogs(plan._id), [plan._id]);
  const [note, setNote] = useState('');
  const [busyId, setBusyId] = useState('');
  const [confirmMeal, setConfirmMeal] = useState<Meal | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const centreDay = centreDate(new Date(), plan.center_utc_offset_seconds);
  const scheduledMeals = planCurrent(plan)
    ? sortMealsByTime((plan.meals ?? []).filter((m) => isScheduled(m, centreDay)))
    : [];

  const mark = async (meal: Meal) => {
    const id = meal.meal_id ?? meal.id;
    if (!id) return;
    setConfirmMeal(null);
    setBusyId(id);
    setError(null);
    setFeedback(null);
    try {
      await workflows.logMeal(plan._id, id, note);
      setNote('');
      await logs.reload();
      setFeedback('Meal logged and sent to your clinical centre for review.');
      onChanged?.();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusyId('');
    }
  };

  return (
    <View style={localStyles.container}>
      <SectionHeader title="Record Today's Meals" count={scheduledMeals.length} />

      {feedback ? <NoticeBanner tone="teal" title="Meal Recorded" message={feedback} /> : null}
      <InlineError message={error} />

      <LoadState loading={logs.loading} error={logs.error} retry={() => void logs.reload()}>
        {scheduledMeals.length > 0 ? (
          <>
            <FormField
              label="Optional Meal Observation Note"
              placeholder="Note child appetite, texture response, or fluids..."
              value={note}
              onChange={setNote}
              type="multiline"
              maxLength={5000}
            />

            {scheduledMeals.map((meal, i) => {
              const id = meal.meal_id ?? meal.id ?? '';
              const done = loggedFor(meal, logs.data ?? [], centreDay, plan.center_utc_offset_seconds);
              const foods = Array.isArray(meal.foods)
                ? meal.foods.map((f) => normalizeMealFood(f).name).filter(Boolean)
                : [];
              const timeMeta = [
                meal.meal_time ?? meal.time_of_day,
                meal.scheduled_time,
              ]
                .filter(Boolean)
                .join(' · ');

              return (
                <Card
                  key={id || i}
                  variant={done ? 'clinical' : 'standard'}
                  padding="compact"
                  style={localStyles.mealCard}
                >
                  <View style={localStyles.mealTopRow}>
                    <View style={{ flex: 1 }}>
                      <Text style={localStyles.mealTitle}>
                        {meal.name ?? meal.title ?? `Meal ${i + 1}`}
                      </Text>
                      {timeMeta ? <Text style={localStyles.mealMeta}>{timeMeta}</Text> : null}
                    </View>
                    <StatusBadge
                      status={done ? 'approved' : 'pending'}
                      label={done ? 'Recorded' : 'Due today'}
                      size="compact"
                    />
                  </View>

                  {foods.length > 0 ? (
                    <Text style={localStyles.mealFoods}>{foods.join(' · ')}</Text>
                  ) : null}

                  {!done ? (
                    <View style={localStyles.actionRow}>
                      <Button
                        label={busyId === id ? 'Recording…' : 'Mark Meal Complete'}
                        variant="primary"
                        size="small"
                        leadingIcon="check-circle"
                        fullWidth={false}
                        disabled={!id || note.length > 5000}
                        loading={busyId === id}
                        onPress={() => setConfirmMeal(meal)}
                      />
                    </View>
                  ) : (
                    <View style={localStyles.recordedFooter}>
                      <Tag tone="teal" size="compact" icon="check">
                        Logged today
                      </Tag>
                    </View>
                  )}
                </Card>
              );
            })}
          </>
        ) : (
          <EmptyState
            title="No meals scheduled today"
            detail="Scheduled meals from the child's nutrition plan will appear here on active days."
            icon="diet"
          />
        )}
      </LoadState>

      <ConfirmationDialog
        visible={Boolean(confirmMeal)}
        title="Record Meal Completion?"
        message={`Log "${confirmMeal?.name ?? confirmMeal?.title ?? 'this meal'}" as completed today for clinician review?`}
        confirmLabel="Record Meal"
        loading={Boolean(busyId)}
        onConfirm={() => {
          if (confirmMeal) void mark(confirmMeal);
        }}
        onCancel={() => setConfirmMeal(null)}
      />
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    marginTop: space.md,
    gap: space.sm,
  },
  mealCard: {
    marginBottom: space.sm,
  },
  mealTopRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  mealTitle: {
    ...typographyStyles.cardTitle,
  },
  mealMeta: {
    ...typographyStyles.caption,
    textTransform: 'capitalize',
    marginTop: 2,
  },
  mealFoods: {
    ...typographyStyles.bodySecondary,
    color: colors.accentDeep,
    marginTop: space.xs,
  },
  actionRow: {
    marginTop: space.md,
    flexDirection: 'row',
    justifyContent: 'flex-start',
  },
  recordedFooter: {
    marginTop: space.sm,
    flexDirection: 'row',
  },
});
