import React, { useState } from 'react';
import { StyleSheet, View } from 'react-native';
import { asMessage } from '../api/client';
import { workflows } from '../api/workflowRuntime';
import { data } from '../data/repositories';
import type { DietPlan, Meal } from '../data/domain';
import { centreDate, isScheduled, loggedFor, planCurrent } from '../lib/schedule';
import { useRemote } from '../hooks/useRemote';
import { space } from '../theme/tokens';
import {
  Button,
  ConfirmationDialog,
  EmptyState,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  Tag,
} from './Ui';
import { MealCard, NutritionSectionHeader, sortMealsChronologically } from './nutrition';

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
    ? sortMealsChronologically((plan.meals ?? []).filter((m) => isScheduled(m, centreDay)))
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
      <NutritionSectionHeader
        title="Record Today's Meals"
        count={scheduledMeals.length}
        icon="check-circle"
      />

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

            <View style={localStyles.mealsStack}>
              {scheduledMeals.map((meal, i) => {
                const id = meal.meal_id ?? meal.id ?? '';
                const done = loggedFor(meal, logs.data ?? [], centreDay, plan.center_utc_offset_seconds);

                return (
                  <MealCard key={id || i} meal={meal} index={i} logged={done}>
                    {!done ? (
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
                    ) : (
                      <View style={localStyles.recordedFooter}>
                        <Tag tone="teal" size="compact" icon="check">
                          Logged today
                        </Tag>
                      </View>
                    )}
                  </MealCard>
                );
              })}
            </View>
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
  mealsStack: {
    gap: space.sm,
  },
  recordedFooter: {
    flexDirection: 'row',
  },
});
