import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import {
  buildDietPlan,
  localDay,
  type DietPlanInput,
  type MealFrequency,
  type MealInput,
  type MealTime,
} from '../../../src/api/dietAuthoring';
import { data } from '../../../src/data/repositories';
import type { Child } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import { isValidObjectId } from '../../../src/components/child/helpers';
import {
  Button,
  Card,
  ConfirmationDialog,
  DateField,
  EmptyState,
  FormField,
  InlineError,
  NoticeBanner,
  PageHeader,
  Screen,
  Tag,
} from '../../../src/components/Ui';
import {
  DietPlanStatus,
  NutritionSectionHeader,
} from '../../../src/components/nutrition';
import { borders, colors, radius, space, typography, typographyStyles } from '../../../src/theme/tokens';
import { useSafeBack } from '../../../src/navigation/back';

const MEAL_TIME_OPTIONS: readonly { key: MealTime; label: string }[] = [
  { key: 'breakfast', label: 'Breakfast' },
  { key: 'lunch', label: 'Lunch' },
  { key: 'snack', label: 'Snack' },
  { key: 'dinner', label: 'Dinner' },
];

const FREQUENCY_OPTIONS: readonly { key: MealFrequency; label: string }[] = [
  { key: 'daily', label: 'Daily Schedule' },
  { key: 'weekly', label: 'Specific Weekdays' },
];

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
  const child = typeof childId === 'string' ? childId.trim() : '';
  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();

  const permitted = state.user?.role === 'therapist' || state.user?.role === 'dietician';
  const validChild = isValidObjectId(child);

  const childRecord = useRemote<Child | null>(
    () => (permitted && validChild ? data.children.one(child) : Promise.resolve(null)),
    [child, permitted, validChild]
  );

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
  const [pendingPayload, setPendingPayload] = useState<ReturnType<typeof buildDietPlan> | null>(null);
  const [confirmDiscard, setConfirmDiscard] = useState(false);

  const isDirty = useMemo(() => {
    if (saved) return false;
    return (
      form.title !== 'Pediatric Nutritional Plan' ||
      form.notes.trim().length > 0 ||
      form.meals.length > 1 ||
      form.meals.some((m) => m.name.trim().length > 0 || m.foods.trim().length > 0 || m.description.trim().length > 0)
    );
  }, [form, saved]);

  const handleBackRequest = () => {
    if (isDirty) {
      setConfirmDiscard(true);
      return;
    }
    goBack();
  };

  if (!permitted) {
    return (
      <Screen>
        <PageHeader title="Access Restricted" onBack={goBack} />
        <EmptyState
          title="Clinical Authorization Required"
          detail="Diet charts may only be authored by certified dieticians or assigned therapists."
          icon="shield"
        />
      </Screen>
    );
  }

  if (!validChild || child !== form.childId) {
    return (
      <Screen>
        <PageHeader title="Child Context Unavailable" onBack={goBack} />
        <EmptyState
          title="Record Context Changed"
          detail="Reopen the diet plan builder directly from an authorized child profile."
          icon="diet"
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

  function submit() {
    if (busy || saved) return;
    try {
      const payload = buildDietPlan(form);
      setError(null);
      setPendingPayload(payload);
    } catch (e) {
      setError(asMessage(e));
    }
  }

  async function save(payload: ReturnType<typeof buildDietPlan>) {
    if (busy || saved) return;
    setPendingPayload(null);
    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      await api.post('/diet-plans', payload);
      setSaved(true);
      if (typeof requestId === 'string' && /^[a-f0-9]{24}$/.test(requestId)) {
        try {
          await api.patch(`/diet-requests/${requestId}`, { status: 'completed' });
          setNotice('Diet plan activated and linked consultation request marked completed.');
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

  const rawAllergies = childRecord.data?.nutrition_profile?.allergies;
  const allergies = Array.isArray(rawAllergies)
    ? rawAllergies.map(String).filter(Boolean)
    : [];
  const rawDietPref = childRecord.data?.nutrition_profile?.diet_type;
  const dietPref = typeof rawDietPref === 'string' && rawDietPref.trim() ? rawDietPref.trim() : undefined;

  return (
    <Screen>
      <PageHeader
        eyebrow="Clinical Nutrition"
        title="Author Nutritional Plan"
        subtitle={childRecord.data?.name ? `Child: ${childRecord.data.name}` : 'Pediatric Diet Chart Builder'}
        onBack={handleBackRequest}
        rightAction={<DietPlanStatus status={saved ? 'active' : 'draft'} />}
      />

      {allergies.length > 0 || dietPref ? (
        <NoticeBanner
          tone="warning"
          title="Baseline Dietary & Allergy Notes"
          message={[
            dietPref ? `Diet preference: ${dietPref}` : null,
            allergies.length ? `Recorded allergies: ${allergies.join(', ')}` : null,
          ]
            .filter(Boolean)
            .join(' · ')}
        />
      ) : (
        <NoticeBanner
          tone="info"
          title="Activation Rule"
          message="Activating a new manual diet plan automatically retires any previously active diet plan for this child."
        />
      )}

      <Card variant="clinical">
        <NutritionSectionHeader title="Plan Schedule & Scope" icon="diet" />
        <FormField
          label="Plan Title"
          value={form.title}
          onChange={(title) => change({ title })}
          placeholder="Balanced Sensory Nutritional Schedule"
          required
          disabled={saved}
        />
        <View style={localStyles.dateRow}>
          <View style={localStyles.dateCol}>
            <DateField
              label="Start Date"
              value={form.startDate}
              onChange={(startDate) => change({ startDate })}
              allowTodayAction
              required
              disabled={saved}
            />
          </View>
          <View style={localStyles.dateCol}>
            <DateField
              label="End Date"
              value={form.endDate}
              onChange={(endDate) => change({ endDate })}
              allowTodayAction={false}
              required
              disabled={saved}
            />
          </View>
        </View>
      </Card>

      <NutritionSectionHeader
        title="Planned Meals & Snacks"
        count={form.meals.length}
        icon="diet"
      />

      {form.meals.map((meal, index) => (
        <Card key={meal.id} variant="standard" style={localStyles.mealCard}>
          <View style={localStyles.mealHeader}>
            <View style={localStyles.mealTitleBadge}>
              <Tag tone="teal" size="compact">
                {`Meal ${index + 1}`}
              </Tag>
              <Text style={localStyles.mealIndexTitle}>
                {meal.name.trim() || `${meal.mealTime.charAt(0).toUpperCase() + meal.mealTime.slice(1)} Slot`}
              </Text>
            </View>
            {form.meals.length > 1 && !saved ? (
              <Button
                label="Remove"
                variant="destructive"
                size="small"
                fullWidth={false}
                onPress={() => change({ meals: form.meals.filter((m) => m.id !== meal.id) })}
              />
            ) : null}
          </View>

          <FormField
            label="Meal Name"
            value={meal.name}
            onChange={(name) => modify(index, { name })}
            placeholder="e.g. Morning Oat Porridge with Chia"
            required
            disabled={saved}
          />

          <Text style={localStyles.groupLabel}>Scheduled Timing</Text>
          <View style={localStyles.chipRow}>
            {MEAL_TIME_OPTIONS.map((opt) => {
              const selected = meal.mealTime === opt.key;
              return (
                <Pressable
                  key={opt.key}
                  accessibilityRole="radio"
                  accessibilityState={{ checked: selected }}
                  disabled={saved}
                  onPress={() => modify(index, { mealTime: opt.key })}
                  style={[localStyles.chip, selected && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, selected && localStyles.chipTextActive]}>
                    {opt.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          <FormField
            label="Description & Preparation Tips (Optional)"
            value={meal.description}
            onChange={(description) => modify(index, { description })}
            type="multiline"
            placeholder="Soft texture, blended for sensory comfort..."
            disabled={saved}
          />

          <View style={localStyles.dateRow}>
            <View style={localStyles.calorieCol}>
              <FormField
                label="Approx. Energy (kcal)"
                type="number"
                value={meal.calories}
                onChange={(calories) => modify(index, { calories })}
                placeholder="250"
                disabled={saved}
              />
            </View>
            <View style={localStyles.foodsCol}>
              <FormField
                label="Foods (Comma-Separated)"
                value={meal.foods}
                onChange={(foods) => modify(index, { foods })}
                placeholder="Rolled oats, almond milk, banana"
                helperText="Only record verified, allergen-safe foods."
                disabled={saved}
              />
            </View>
          </View>

          <Text style={localStyles.groupLabel}>Schedule Recurrence</Text>
          <View style={localStyles.chipRow}>
            {FREQUENCY_OPTIONS.map((opt) => {
              const selected = meal.frequency === opt.key;
              return (
                <Pressable
                  key={opt.key}
                  accessibilityRole="radio"
                  accessibilityState={{ checked: selected }}
                  disabled={saved}
                  onPress={() => modify(index, { frequency: opt.key })}
                  style={[localStyles.chip, selected && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, selected && localStyles.chipTextActive]}>
                    {opt.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {meal.frequency === 'weekly' ? (
            <FormField
              label="Selected Weekdays"
              value={meal.weekDays}
              onChange={(weekDays) => modify(index, { weekDays })}
              placeholder="Mon, Wed, Fri"
              helperText="Comma-separated unique weekdays (e.g. Mon, Wed, Fri)."
              disabled={saved}
            />
          ) : null}
        </Card>
      ))}

      {!saved ? (
        <Button
          label="Add Another Meal / Snack"
          variant="secondary"
          leadingIcon="plus"
          disabled={busy || form.meals.length >= 30}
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
      ) : null}

      <Card variant="standard">
        <FormField
          label="Clinical Nutritionist Instructions (Optional)"
          value={form.notes}
          onChange={(notes) => change({ notes })}
          type="multiline"
          placeholder="Hydration guidelines, behavioral feeding recommendations, sensory accommodations..."
          disabled={saved}
        />
      </Card>

      <InlineError message={error} />

      {notice ? <NoticeBanner tone="teal" title="Plan Activated" message={notice} /> : null}

      {!saved ? (
        <Button
          label="Review & Activate Diet Plan"
          variant="primary"
          leadingIcon="check-circle"
          loading={busy}
          onPress={submit}
        />
      ) : (
        <Button
          label="Return to Child Record"
          variant="secondary"
          leadingIcon="arrow-left"
          onPress={() =>
            router.replace({ pathname: '/(app)/child/[id]', params: { id: child, tab: 'diet' } })
          }
        />
      )}

      <ConfirmationDialog
        visible={Boolean(pendingPayload)}
        title="Activate New Nutrition Plan?"
        message="Activating this diet chart retires any prior active diet plan for this child on the server. Confirm foods, timings, and allergen safety before proceeding."
        confirmLabel="Activate Plan"
        cancelLabel="Review Again"
        loading={busy}
        onConfirm={() => {
          if (pendingPayload) void save(pendingPayload);
        }}
        onCancel={() => setPendingPayload(null)}
      />

      <ConfirmationDialog
        visible={confirmDiscard}
        title="Discard Unsaved Diet Plan?"
        message="You have unsaved meal entries. Returning now will discard this draft."
        confirmLabel="Discard"
        cancelLabel="Keep Editing"
        destructive
        onConfirm={() => {
          setConfirmDiscard(false);
          goBack();
        }}
        onCancel={() => setConfirmDiscard(false)}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  dateRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.md,
  },
  dateCol: {
    flex: 1,
    minWidth: 150,
  },
  calorieCol: {
    flex: 1,
    minWidth: 130,
  },
  foodsCol: {
    flex: 2,
    minWidth: 190,
  },
  mealCard: {
    gap: space.sm,
  },
  mealHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  mealTitleBadge: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    flex: 1,
    minWidth: 0,
  },
  mealIndexTitle: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
    flexShrink: 1,
  },
  groupLabel: {
    ...typographyStyles.label,
    marginTop: space.xs,
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  chip: {
    paddingVertical: space.xs,
    paddingHorizontal: space.md,
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  chipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  chipText: {
    ...typographyStyles.caption,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  chipTextActive: {
    color: colors.accentDeep,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
});
