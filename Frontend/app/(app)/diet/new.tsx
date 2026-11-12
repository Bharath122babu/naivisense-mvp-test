import React, { useState } from 'react';
import { Alert, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import {
  buildDietPlan,
  localDay,
  type DietPlanInput,
  type MealInput,
  type MealTime,
  type MealFrequency,
} from '../../../src/api/dietAuthoring';
import {
  Action,
  AppHeader,
  Heading,
  InlineError,
  Input,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../../src/components/Ui';
import { color, radius, typography } from '../../../src/theme/tokens';
import { Icon } from '../../../src/components/Icons';
import { useSafeBack } from '../../../src/navigation/back';

function newMeal(index: number): MealInput {
  return {
    id: `meal-${index}`,
    name: '',
    description: '',
    mealTime: 'breakfast',
    calories: '0',
    foods: '',
    frequency: 'daily',
    weekDays: '',
  };
}

export default function AuthorDiet() {
  const { childId, requestId } = useLocalSearchParams<{ childId: string; requestId?: string }>();
  const child = typeof childId === 'string' ? childId : '';
  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();

  const [form, setForm] = useState<DietPlanInput>(() => ({
    childId: child,
    title: 'Pediatric Nutritional Plan',
    startDate: localDay(),
    endDate: localDay(30),
    notes: '',
    meals: [newMeal(1)],
  }));

  const [busy, setBusy] = useState(false);
  const [saved, setSaved] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  const permitted = state.user?.role === 'therapist' || state.user?.role === 'dietician';

  if (!permitted) {
    return (
      <Screen>
        <AppHeader title="Access Restricted" onBack={goBack} />
        <Heading
          title="Clinical Authorization Required"
          description="Diet charts may only be authored by certified dieticians or assigned therapists."
        />
      </Screen>
    );
  }

  if (child !== form.childId) {
    return (
      <Screen>
        <AppHeader title="Session Error" onBack={goBack} />
        <Heading
          title="Record Context Changed"
          description="Please reopen the diet plan creator from the active child profile."
        />
      </Screen>
    );
  }

  const change = (patch: Partial<DietPlanInput>) =>
    setForm((prev) => ({ ...prev, ...patch }));

  const modify = (i: number, patch: Partial<MealInput>) =>
    setForm((prev) => ({
      ...prev,
      meals: prev.meals.map((m, j) => (j === i ? { ...m, ...patch } : m)),
    }));

  async function submit() {
    if (busy || saved) return;
    let payload: ReturnType<typeof buildDietPlan>;
    try {
      payload = buildDietPlan(form);
    } catch (e) {
      setError(asMessage(e));
      return;
    }
    setError(null);
    Alert.alert(
      'Activate New Nutrition Plan?',
      'Creating this diet chart automatically retires any prior active diet plan for this child on the server. Confirm foods, timings, and allergen notes before activating.',
      [
        { text: 'Review again', style: 'cancel' },
        { text: 'Activate plan', onPress: () => void save(payload) },
      ]
    );
  }

  async function save(payload: ReturnType<typeof buildDietPlan>) {
    if (busy || saved) return;
    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      await api.post('/diet-plans', payload);
      setSaved(true);
      if (typeof requestId === 'string' && /^[a-f0-9]{24}$/.test(requestId)) {
        try {
          await api.patch(`/diet-requests/${requestId}`, { status: 'completed' });
        } catch (e) {
          setNotice(
            `Diet plan saved, but its request remains open: ${asMessage(e)}. Please update the request separately.`
          );
        }
      } else {
        setNotice('Diet plan created and active on child profile.');
      }
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Screen>
      <AppHeader
        title="Author Nutritional Plan"
        subtitle="Diet Chart Builder"
        onBack={goBack}
      />

      <Heading
        eyebrow="Clinical Nutrition"
        title="Pediatric Diet Plan"
        description="Author an evidence-backed meal plan. Activating this plan retires any prior active plan for this child."
      />

      <Panel style={{ padding: 16, gap: 10 }}>
        <Input
          label="Plan Title"
          value={form.title}
          onChange={(title) => change({ title })}
          placeholder="Balanced Sensory Nutritional Schedule"
        />
        <View style={localStyles.dateRow}>
          <View style={{ flex: 1 }}>
            <Input
              label="Start Date (YYYY-MM-DD)"
              value={form.startDate}
              onChange={(startDate) => change({ startDate })}
              autoCapitalize="none"
              placeholder="2026-11-10"
            />
          </View>
          <View style={{ flex: 1 }}>
            <Input
              label="End Date (YYYY-MM-DD)"
              value={form.endDate}
              onChange={(endDate) => change({ endDate })}
              autoCapitalize="none"
              placeholder="2026-12-10"
            />
          </View>
        </View>
      </Panel>

      <SectionHeading count={form.meals.length}>Planned Meals & Snacks</SectionHeading>

      {form.meals.map((meal, index) => (
        <Panel key={meal.id} style={localStyles.mealCard}>
          <View style={localStyles.mealHeader}>
            <Text style={localStyles.mealIndexTitle}>Meal {index + 1}</Text>
            {form.meals.length > 1 && (
              <Action
                label="Remove Meal"
                danger
                compact
                onPress={() => change({ meals: form.meals.filter((m) => m.id !== meal.id) })}
              />
            )}
          </View>

          <Input
            label="Meal Name"
            value={meal.name}
            onChange={(name) => modify(index, { name })}
            placeholder="e.g. Morning Oat Porridge with Chia"
          />

          <Text style={styles.fieldLabel}>Scheduled Timing</Text>
          <View style={localStyles.timingRow}>
            {(['breakfast', 'lunch', 'dinner', 'snack'] as MealTime[]).map((time) => {
              const isSelected = meal.mealTime === time;
              return (
                <Action
                  key={time}
                  compact
                  secondary={!isSelected}
                  label={time.charAt(0).toUpperCase() + time.slice(1)}
                  onPress={() => modify(index, { mealTime: time })}
                />
              );
            })}
          </View>

          <Input
            label="Description & Preparation Tips (optional)"
            value={meal.description}
            onChange={(description) => modify(index, { description })}
            multiline
            placeholder="Soft texture, blended for sensory comfort..."
          />

          <View style={localStyles.calorieRow}>
            <View style={{ flex: 1 }}>
              <Input
                label="Estimated Energy (kCal)"
                keyboardType="numeric"
                value={meal.calories}
                onChange={(calories) => modify(index, { calories })}
                placeholder="250"
              />
            </View>
            <View style={{ flex: 2 }}>
              <Input
                label="Foods (comma-separated)"
                value={meal.foods}
                onChange={(foods) => modify(index, { foods })}
                placeholder="Rolled oats, almond milk, banana"
                hint="Do not invent unverified allergies."
              />
            </View>
          </View>

          <Text style={styles.fieldLabel}>Schedule Recurrence</Text>
          <View style={localStyles.timingRow}>
            {(['daily', 'weekly'] as MealFrequency[]).map((f) => {
              const isSelected = meal.frequency === f;
              return (
                <Action
                  key={f}
                  compact
                  secondary={!isSelected}
                  label={f === 'daily' ? 'Daily Schedule' : 'Specific Weekdays'}
                  onPress={() => modify(index, { frequency: f })}
                />
              );
            })}
          </View>

          {meal.frequency === 'weekly' && (
            <Input
              label="Selected Weekdays (e.g. Mon, Wed, Fri)"
              value={meal.weekDays}
              onChange={(weekDays) => modify(index, { weekDays })}
              autoCapitalize="none"
              placeholder="Mon, Wed, Fri"
            />
          )}
        </Panel>
      ))}

      <Action
        secondary
        label="Add Another Meal / Snack"
        disabled={busy || saved || form.meals.length >= 30}
        onPress={() =>
          change({
            meals: [
              ...form.meals,
              newMeal(
                Math.max(0, ...form.meals.map((m) => Number(m.id.split('-')[1]) || 0)) + 1
              ),
            ],
          })
        }
      />

      <Panel style={{ marginTop: 8, padding: 16 }}>
        <Input
          label="Clinical Nutritionist Instructions (optional)"
          value={form.notes}
          onChange={(notes) => change({ notes })}
          multiline
          placeholder="Hydration guidelines, behavioral feeding recommendations, sensory accommodations..."
        />
      </Panel>

      <InlineError message={error} />

      {notice && (
        <NoticeBanner
          tone="teal"
          title="Plan Activated"
          message={notice}
        />
      )}

      {!saved ? (
        <Action
          busy={busy}
          label="Review & Activate Diet Plan"
          onPress={() => void submit()}
        />
      ) : (
        <Action
          secondary
          label="Return to Child Record"
          onPress={() =>
            router.replace({ pathname: '/(app)/child/[id]', params: { id: child } })
          }
        />
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  dateRow: {
    flexDirection: 'row',
    gap: 12,
  },
  mealCard: {
    padding: 16,
    gap: 10,
    marginBottom: 8,
  },
  mealHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  mealIndexTitle: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '700',
    color: color.ink,
  },
  timingRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    marginVertical: 4,
  },
  calorieRow: {
    flexDirection: 'row',
    gap: 12,
  },
});
