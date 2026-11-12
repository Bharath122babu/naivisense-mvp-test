import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import type { DietPlan, HomePlanGuideline, Meal } from '../data/domain';
import { asMessage } from '../api/client';
import { borders, colors, radius, space, typography, typographyStyles } from '../theme/tokens';
import {
  Button,
  Card,
  ConfirmationDialog,
  DateField,
  FormField,
  InlineError,
  NoticeBanner,
  SectionHeader,
  Tag,
} from './Ui';
import { Icon } from './Icons';
import { normalizeGuidelineEntry, normalizeMealFood } from './child/helpers';

export interface FoodItem {
  name: string;
  portion?: string;
  notes?: string;
}

export interface EditableMeal {
  meal_id: string;
  name: string;
  meal_time: 'breakfast' | 'lunch' | 'dinner' | 'snack';
  scheduled_time?: string;
  calories_approx: number;
  description?: string;
  instructions?: string;
  foods: FoodItem[];
  frequency: 'daily' | 'weekly';
  days_of_week?: (string | number)[];
}

export interface EditableDietData {
  title: string;
  description: string;
  notes: string;
  start_date: string;
  end_date: string;
  meals: EditableMeal[];
  general_guidelines: HomePlanGuideline[];
  dos: HomePlanGuideline[];
  donts: HomePlanGuideline[];
  safety: HomePlanGuideline[];
  caregiver_instructions: Record<string, string[]>;
}

interface EditableDietPlanProps {
  initialPlan?: Partial<DietPlan>;
  isDraft: boolean;
  loggedMealIds?: Set<string>;
  onSave: (data: EditableDietData) => Promise<void>;
  onCancel: () => void;
  onRegenerate?: () => Promise<void>;
}

const MEAL_TIMES: readonly ('breakfast' | 'lunch' | 'dinner' | 'snack')[] = [
  'breakfast',
  'lunch',
  'snack',
  'dinner',
];

function toGuidelineObjects(
  entries: unknown[] | undefined,
  fallbackCategory: string,
  defaults: HomePlanGuideline[]
): HomePlanGuideline[] {
  if (!Array.isArray(entries) || !entries.length) return defaults;
  const out: HomePlanGuideline[] = [];
  for (const item of entries) {
    const normalized = normalizeGuidelineEntry(item);
    if (!normalized) continue;
    out.push({
      category: normalized.category || fallbackCategory,
      title: normalized.title || normalized.description.slice(0, 48),
      description: normalized.description,
    });
  }
  return out.length ? out : defaults;
}

export function EditableDietPlan({
  initialPlan,
  isDraft,
  loggedMealIds,
  onSave,
  onCancel,
  onRegenerate,
}: EditableDietPlanProps) {
  const rawMealsById = useMemo(() => {
    const map = new Map<string, Meal>();
    for (const m of initialPlan?.meals ?? []) {
      const id = String(m.meal_id ?? m.id ?? '').trim();
      if (id) map.set(id, m);
    }
    return map;
  }, [initialPlan?.meals]);

  const [title, setTitle] = useState(initialPlan?.title || 'Personalized Pediatric Nutrition Plan');
  const [notes, setNotes] = useState(initialPlan?.notes || initialPlan?.description || '');

  const now = new Date();
  const defStart = now.toISOString().slice(0, 10);
  const future = new Date(now.getTime() + 28 * 24 * 60 * 60 * 1000);
  const defEnd = future.toISOString().slice(0, 10);

  const [startDate, setStartDate] = useState(
    initialPlan?.start_date ? initialPlan.start_date.slice(0, 10) : defStart
  );
  const [endDate, setEndDate] = useState(
    initialPlan?.end_date ? initialPlan.end_date.slice(0, 10) : defEnd
  );

  const [meals, setMeals] = useState<EditableMeal[]>(() => {
    const mapped: EditableMeal[] = (initialPlan?.meals ?? []).map((m, idx) => {
      const rawFoods = Array.isArray(m.foods) ? m.foods : [];
      const foods: FoodItem[] = rawFoods.map((f) => normalizeMealFood(f));
      if (!foods.length) foods.push({ name: 'Balanced portion', portion: '1 serving' });

      let mt: 'breakfast' | 'lunch' | 'dinner' | 'snack' = 'breakfast';
      const rawMt = (m.meal_time || m.time_of_day || '').toLowerCase();
      if (rawMt === 'lunch') mt = 'lunch';
      else if (rawMt === 'dinner') mt = 'dinner';
      else if (rawMt === 'snack') mt = 'snack';

      return {
        meal_id: m.meal_id || m.id || `meal-${idx + 1}`,
        name: m.name || m.title || `Meal ${idx + 1}`,
        meal_time: mt,
        scheduled_time: m.scheduled_time || '08:30',
        calories_approx: typeof m.calories_approx === 'number' ? m.calories_approx : 350,
        description: m.description || '',
        instructions: m.instructions || '',
        foods,
        frequency: (m.frequency as 'daily' | 'weekly') || 'daily',
        days_of_week: Array.isArray(m.days_of_week)
          ? m.days_of_week
          : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
      };
    });

    if (!mapped.length) {
      mapped.push({
        meal_id: `meal-${Date.now()}-1`,
        name: 'Morning Nourishment',
        meal_time: 'breakfast',
        scheduled_time: '08:30',
        calories_approx: 350,
        description: 'Balanced breakfast supporting sustained energy and focus.',
        foods: [{ name: 'Fortified oatmeal or scrambled eggs', portion: '1 bowl' }],
        frequency: 'daily',
        days_of_week: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
      });
    }
    return mapped;
  });

  // Backend `_validate_diet` validates general_guidelines, dos, donts, and safety with `allow_strings=False`.
  const [guidelines, setGuidelines] = useState<HomePlanGuideline[]>(() =>
    toGuidelineObjects(initialPlan?.general_guidelines, 'sensory', [
      {
        category: 'sensory',
        title: 'Texture Pacing',
        description: 'Introduce familiar textures alongside new foods gradually.',
      },
    ])
  );

  const [dos, setDos] = useState<HomePlanGuideline[]>(() =>
    toGuidelineObjects(initialPlan?.dos, 'feeding', [
      {
        category: 'feeding',
        title: 'Consistent Routine',
        description: 'Maintain consistent meal times with calm encouragement.',
      },
    ])
  );
  const [newDo, setNewDo] = useState('');

  const [donts, setDonts] = useState<HomePlanGuideline[]>(() =>
    toGuidelineObjects(initialPlan?.donts, 'restriction', [
      {
        category: 'restriction',
        title: 'Avoid Pressure',
        description: 'Do not force food intake during sensory overload.',
      },
    ])
  );
  const [newDont, setNewDont] = useState('');

  const [safety, setSafety] = useState<HomePlanGuideline[]>(() =>
    toGuidelineObjects(initialPlan?.safety, 'safety', [
      {
        category: 'safety',
        title: 'Allergen Check',
        description: 'Verify allergens and cut foods into small manageable pieces.',
      },
    ])
  );
  const [newSafety, setNewSafety] = useState('');

  const [saving, setSaving] = useState(false);
  const [regenerating, setRegenerating] = useState(false);
  const [confirmRegenerate, setConfirmRegenerate] = useState(false);
  const [confirmDiscardCancel, setConfirmDiscardCancel] = useState(false);
  const [dirty, setDirty] = useState(false);
  const [limitNotice, setLimitNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const isMealLocked = (mealId: string) =>
    !isDraft && Boolean(loggedMealIds && loggedMealIds.has(mealId));

  const addMeal = () => {
    setLimitNotice(null);
    if (meals.length >= 8) {
      setLimitNotice('A nutrition plan supports up to 8 daily meals.');
      return;
    }
    setDirty(true);
    const idx = meals.length + 1;
    setMeals([
      ...meals,
      {
        meal_id: `meal-${Date.now()}-${idx}`,
        name: `Meal ${idx}`,
        meal_time: 'snack',
        scheduled_time: '16:00',
        calories_approx: 200,
        description: 'Nutritious snack portion.',
        foods: [{ name: 'Sliced soft fruit or yogurt', portion: '1 small cup' }],
        frequency: 'daily',
        days_of_week: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
      },
    ]);
  };

  const removeMeal = (index: number) => {
    setLimitNotice(null);
    const target = meals[index];
    if (!target) return;
    if (isMealLocked(target.meal_id)) {
      setLimitNotice('Meals with recorded progress logs cannot be removed from an active plan.');
      return;
    }
    if (meals.length <= 1) {
      setLimitNotice('A clinical diet plan must contain at least 1 scheduled meal.');
      return;
    }
    setDirty(true);
    setMeals(meals.filter((_, i) => i !== index));
  };

  const updateMeal = (index: number, patch: Partial<EditableMeal>) => {
    const current = meals[index];
    if (!current || isMealLocked(current.meal_id)) return;
    setDirty(true);
    const next = [...meals];
    next[index] = { ...current, ...patch };
    setMeals(next);
  };

  const addFood = (mealIdx: number, name: string) => {
    const current = meals[mealIdx];
    if (!current || isMealLocked(current.meal_id) || !name.trim()) return;
    updateMeal(mealIdx, { foods: [...current.foods, { name: name.trim() }] });
  };

  const removeFood = (mealIdx: number, foodIdx: number) => {
    setLimitNotice(null);
    const current = meals[mealIdx];
    if (!current || isMealLocked(current.meal_id)) return;
    if (current.foods.length <= 1) {
      setLimitNotice('Each meal must list at least one food item.');
      return;
    }
    updateMeal(mealIdx, { foods: current.foods.filter((_, i) => i !== foodIdx) });
  };

  const submit = async () => {
    if (!title.trim()) {
      setError('Please provide a title for the nutrition plan.');
      return;
    }
    if (!startDate || !endDate) {
      setError('Start date and end date are required.');
      return;
    }
    if (new Date(`${endDate}T23:59:59.000Z`) <= new Date(`${startDate}T00:00:00.000Z`)) {
      setError('End date must be after start date.');
      return;
    }
    if (!meals.length) {
      setError('A diet plan requires at least 1 meal.');
      return;
    }
    for (let i = 0; i < meals.length; i++) {
      const m = meals[i]!;
      if (!m.name.trim()) {
        setError(`Meal ${i + 1} requires a valid name.`);
        return;
      }
      if (!m.foods.length || m.foods.some((f) => !f.name.trim())) {
        setError(`All foods in "${m.name}" must have a name.`);
        return;
      }
    }

    const serializedMeals: EditableMeal[] = meals.map((meal) => {
      if (isMealLocked(meal.meal_id)) {
        const original = rawMealsById.get(meal.meal_id);
        if (original) {
          return original as unknown as EditableMeal;
        }
      }
      return meal;
    });

    setError(null);
    setSaving(true);
    try {
      const payload: EditableDietData = {
        title: title.trim(),
        description: notes.trim(),
        notes: notes.trim(),
        start_date: `${startDate}T00:00:00.000Z`,
        end_date: `${endDate}T23:59:59.000Z`,
        meals: serializedMeals,
        general_guidelines: guidelines,
        dos,
        donts,
        safety,
        caregiver_instructions: {
          ...(initialPlan?.caregiver_instructions ?? {}),
          feeding_support: dos.map((d) => d.description || d.title),
          hydration: initialPlan?.caregiver_instructions?.hydration ?? ['Offer water steadily between meals'],
        },
      };
      await onSave(payload);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setSaving(false);
    }
  };

  const handleConfirmRegenerate = async () => {
    if (!onRegenerate) return;
    setConfirmRegenerate(false);
    setRegenerating(true);
    setError(null);
    try {
      await onRegenerate();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setRegenerating(false);
    }
  };

  return (
    <Card variant="clinical" style={localStyles.editorCard}>
      <View style={localStyles.headerRow}>
        <View style={{ flex: 1 }}>
          <Text style={localStyles.editorTitle}>
            {isDraft ? 'Review & Edit AI Diet Draft' : 'Modify Active Nutrition Plan'}
          </Text>
          <Text style={localStyles.editorSubtitle}>
            {isDraft
              ? 'Refine meals, portions, allergens, and caregiver feeding guidance before sign-off.'
              : 'Updates the active nutrition plan directly. Meals with existing logs are locked to preserve history.'}
          </Text>
        </View>
        <Tag tone={isDraft ? 'amber' : 'teal'} size="compact">
          {isDraft ? 'Draft Mode' : 'Approved Plan'}
        </Tag>
      </View>

      <FormField
        label="Plan Title"
        value={title}
        onChange={(v) => {
          setDirty(true);
          setTitle(v);
        }}
        placeholder="e.g. Pediatric Nutrition Plan"
        required
      />
      <FormField
        label="Clinical Diet Notes"
        value={notes}
        onChange={(v) => {
          setDirty(true);
          setNotes(v);
        }}
        type="multiline"
        placeholder="Sensory feeding adaptations, calorie objectives, and clinical notes..."
      />

      <View style={localStyles.datesRow}>
        <View style={localStyles.halfCol}>
          <DateField
            label="Start Date"
            value={startDate}
            onChange={(v) => {
              setDirty(true);
              setStartDate(v);
            }}
            allowTodayAction={false}
            required
          />
        </View>
        <View style={localStyles.halfCol}>
          <DateField
            label="End Date"
            value={endDate}
            onChange={(v) => {
              setDirty(true);
              setEndDate(v);
            }}
            allowTodayAction={false}
            required
          />
        </View>
      </View>

      <SectionHeader title="Planned Meals & Schedules" count={meals.length} style={{ marginTop: space.md }} />
      {limitNotice ? (
        <NoticeBanner tone="warning" title="Meal constraint" message={limitNotice} />
      ) : null}

      {meals.map((meal, mIdx) => {
        const locked = isMealLocked(meal.meal_id);
        return (
          <Card key={meal.meal_id} variant="information" padding="compact" style={localStyles.mealCard}>
            <View style={localStyles.mealHeaderRow}>
              <View style={localStyles.mealBadgeGroup}>
                <Text style={localStyles.mealIndexLabel}>Meal #{mIdx + 1}</Text>
                {locked ? (
                  <Tag tone="amber" size="compact" icon="lock">
                    Logged · Immutable
                  </Tag>
                ) : null}
              </View>
              {meals.length > 1 && !locked ? (
                <Pressable
                  onPress={() => removeMeal(mIdx)}
                  accessibilityRole="button"
                  accessibilityLabel={`Remove meal ${mIdx + 1}`}
                  hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
                  style={localStyles.removeMealBtn}
                >
                  <Icon name="trash" size={14} color={colors.error} />
                  <Text style={localStyles.removeMealText}>Remove</Text>
                </Pressable>
              ) : null}
            </View>

            <FormField
              label="Meal Name"
              value={meal.name}
              onChange={(v) => updateMeal(mIdx, { name: v })}
              placeholder="e.g. High-Protein Breakfast"
              disabled={locked}
              required
            />

            <Text style={localStyles.subLabel}>Meal Category</Text>
            <View style={localStyles.chipRow}>
              {MEAL_TIMES.map((timeKey) => {
                const active = meal.meal_time === timeKey;
                return (
                  <Pressable
                    key={timeKey}
                    accessibilityRole="button"
                    accessibilityState={{ selected: active, disabled: locked }}
                    disabled={locked}
                    onPress={() => updateMeal(mIdx, { meal_time: timeKey })}
                    style={[
                      localStyles.chip,
                      active && localStyles.chipActive,
                      locked && localStyles.chipDisabled,
                    ]}
                  >
                    <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                      {timeKey.charAt(0).toUpperCase() + timeKey.slice(1)}
                    </Text>
                  </Pressable>
                );
              })}
            </View>

            <View style={localStyles.datesRow}>
              <View style={localStyles.halfCol}>
                <FormField
                  label="Scheduled Time"
                  value={meal.scheduled_time ?? '08:30'}
                  onChange={(v) => updateMeal(mIdx, { scheduled_time: v })}
                  placeholder="HH:MM (e.g. 08:30)"
                  disabled={locked}
                />
              </View>
              <View style={localStyles.halfCol}>
                <FormField
                  label="Approx. Calories (kcal)"
                  value={String(meal.calories_approx ?? 300)}
                  onChange={(v) =>
                    updateMeal(mIdx, { calories_approx: parseInt(v.replace(/[^\d]/g, ''), 10) || 0 })
                  }
                  type="number"
                  disabled={locked}
                />
              </View>
            </View>

            <FormField
              label="Meal Description & Sensory Notes"
              value={meal.description ?? ''}
              onChange={(v) => updateMeal(mIdx, { description: v })}
              type="multiline"
              placeholder="e.g. Soft texture, serve lukewarm..."
              disabled={locked}
            />

            <Text style={localStyles.subLabel}>Food Items</Text>
            {meal.foods.map((food, fIdx) => (
              <View key={fIdx} style={localStyles.foodRow}>
                <View style={{ flex: 1 }}>
                  <Text style={localStyles.foodName}>{food.name}</Text>
                  {food.portion ? <Text style={localStyles.foodPortion}>Portion: {food.portion}</Text> : null}
                </View>
                {meal.foods.length > 1 && !locked ? (
                  <Pressable
                    accessibilityRole="button"
                    accessibilityLabel={`Remove food ${food.name}`}
                    hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
                    onPress={() => removeFood(mIdx, fIdx)}
                  >
                    <Icon name="x" size={16} color={colors.error} />
                  </Pressable>
                ) : null}
              </View>
            ))}
            {!locked ? <NewFoodInput onAdd={(item) => addFood(mIdx, item)} /> : null}
          </Card>
        );
      })}

      <View style={{ marginTop: space.xs, marginBottom: space.md }}>
        <Button label="Add Meal to Plan" variant="secondary" size="small" leadingIcon="plus" fullWidth={false} onPress={addMeal} />
      </View>

      <SectionHeader title="Feeding Guidance & Allergen Safety" />
      <Card variant="standard">
        <Text style={localStyles.subLabel}>Recommended Feeding Practices (Do's)</Text>
        {dos.map((item, i) => (
          <View key={`do-${i}`} style={localStyles.bulletRow}>
            <Icon name="check-circle" size={16} color={colors.accent} />
            <Text style={localStyles.bulletText}>{item.description || item.title}</Text>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Remove feeding guideline"
              hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
              onPress={() => setDos(dos.filter((_, idx) => idx !== i))}
            >
              <Icon name="x" size={14} color={colors.textSecondary} />
            </Pressable>
          </View>
        ))}
        <AddGuidelineInput
          label="Add Positive Feeding Practice"
          placeholder="e.g. Offer small frequent sips"
          onAdd={(text) =>
            setDos([...dos, { category: 'feeding', title: text.slice(0, 48), description: text }])
          }
        />

        <Text style={[localStyles.subLabel, { marginTop: space.md }]}>Avoid / Food Triggers (Don'ts)</Text>
        {donts.map((item, i) => (
          <View key={`dont-${i}`} style={localStyles.bulletRow}>
            <Icon name="minus-circle" size={16} color={colors.warning} />
            <Text style={localStyles.bulletText}>{item.description || item.title}</Text>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Remove feeding restriction"
              hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
              onPress={() => setDonts(donts.filter((_, idx) => idx !== i))}
            >
              <Icon name="x" size={14} color={colors.textSecondary} />
            </Pressable>
          </View>
        ))}
        <AddGuidelineInput
          label="Add Restriction or Trigger"
          placeholder="e.g. Avoid crunchy nuts and choking hazards"
          onAdd={(text) =>
            setDonts([...donts, { category: 'restriction', title: text.slice(0, 48), description: text }])
          }
        />

        <Text style={[localStyles.subLabel, { marginTop: space.md }]}>Safety & Choking Prevention</Text>
        {safety.map((item, i) => (
          <View key={`safe-${i}`} style={localStyles.bulletRow}>
            <Icon name="shield" size={16} color={colors.error} />
            <Text style={localStyles.bulletText}>{item.description || item.title}</Text>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Remove safety rule"
              hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
              onPress={() => setSafety(safety.filter((_, idx) => idx !== i))}
            >
              <Icon name="x" size={14} color={colors.textSecondary} />
            </Pressable>
          </View>
        ))}
        <AddGuidelineInput
          label="Add Safety Protocol"
          placeholder="e.g. Child remains seated upright during meals"
          onAdd={(text) =>
            setSafety([...safety, { category: 'safety', title: text.slice(0, 48), description: text }])
          }
        />
      </Card>

      <InlineError message={error} />

      <View style={localStyles.actionsFooter}>
        <Button
          label="Cancel"
          variant="outline"
          size="small"
          fullWidth={false}
          onPress={() => {
            if (dirty) {
              setConfirmDiscardCancel(true);
            } else {
              onCancel();
            }
          }}
          disabled={saving}
        />
        {onRegenerate ? (
          <Button
            label={regenerating ? 'Regenerating…' : 'Regenerate Draft'}
            variant="secondary"
            size="small"
            leadingIcon="refresh"
            fullWidth={false}
            loading={regenerating}
            disabled={saving}
            onPress={() => setConfirmRegenerate(true)}
          />
        ) : null}
        <Button
          label={saving ? 'Saving…' : isDraft ? 'Save Draft' : 'Save Active Diet Plan'}
          variant="primary"
          size="small"
          leadingIcon="check"
          fullWidth={false}
          loading={saving}
          onPress={() => void submit()}
        />
      </View>

      <ConfirmationDialog
        visible={confirmRegenerate}
        title="Regenerate AI Nutrition Draft?"
        message="Generates a new nutrition draft using updated allergies and sensory notes without replacing the currently active plan."
        confirmLabel="Regenerate Draft"
        loading={regenerating}
        onConfirm={() => void handleConfirmRegenerate()}
        onCancel={() => setConfirmRegenerate(false)}
      />

      <ConfirmationDialog
        visible={confirmDiscardCancel}
        title="Discard Unsaved Nutrition Changes?"
        message="You have unsaved edits to this nutrition plan. Returning now discards your local changes."
        confirmLabel="Discard Changes"
        cancelLabel="Continue Editing"
        destructive
        onConfirm={() => {
          setConfirmDiscardCancel(false);
          onCancel();
        }}
        onCancel={() => setConfirmDiscardCancel(false)}
      />
    </Card>
  );
}

function NewFoodInput({ onAdd }: { onAdd: (name: string) => void }) {
  const [text, setText] = useState('');
  return (
    <View style={localStyles.addRow}>
      <View style={{ flex: 1 }}>
        <FormField
          label="Add Food Item"
          placeholder="e.g. Steamed sweet potato (1/2 cup)"
          value={text}
          onChange={setText}
        />
      </View>
      <Button
        label="Add Food"
        variant="secondary"
        size="small"
        fullWidth={false}
        disabled={!text.trim()}
        onPress={() => {
          if (text.trim()) {
            onAdd(text.trim());
            setText('');
          }
        }}
      />
    </View>
  );
}

function AddGuidelineInput({
  label,
  placeholder,
  onAdd,
}: {
  label: string;
  placeholder: string;
  onAdd: (val: string) => void;
}) {
  const [val, setVal] = useState('');
  return (
    <View style={localStyles.addRow}>
      <View style={{ flex: 1 }}>
        <FormField label={label} placeholder={placeholder} value={val} onChange={setVal} />
      </View>
      <Button
        label="Add"
        variant="outline"
        size="small"
        fullWidth={false}
        disabled={!val.trim()}
        onPress={() => {
          if (val.trim()) {
            onAdd(val.trim());
            setVal('');
          }
        }}
      />
    </View>
  );
}

const localStyles = StyleSheet.create({
  editorCard: {
    marginBottom: space.lg,
  },
  headerRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.md,
    marginBottom: space.md,
  },
  editorTitle: {
    ...typographyStyles.sectionTitle,
  },
  editorSubtitle: {
    ...typographyStyles.caption,
    marginTop: space.xxs,
  },
  datesRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.md,
  },
  halfCol: {
    flex: 1,
    minWidth: 150,
  },
  mealCard: {
    marginBottom: space.md,
  },
  mealHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.sm,
    marginBottom: space.xs,
  },
  mealBadgeGroup: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    flexWrap: 'wrap',
  },
  mealIndexLabel: {
    ...typographyStyles.cardTitle,
    color: colors.primary,
  },
  removeMealBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    paddingHorizontal: space.xs,
    paddingVertical: space.xxs,
  },
  removeMealText: {
    ...typographyStyles.caption,
    color: colors.error,
    fontWeight: typography.weight.semibold,
  },
  subLabel: {
    ...typographyStyles.label,
    marginTop: space.sm,
    marginBottom: space.xs,
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  chip: {
    paddingVertical: 6,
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
  chipDisabled: {
    opacity: 0.6,
  },
  chipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
  },
  chipTextActive: {
    color: colors.accentDeep,
    fontWeight: typography.weight.semibold,
  },
  foodRow: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.surface,
    padding: space.sm,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.border,
    marginBottom: space.xs,
  },
  foodName: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  foodPortion: {
    ...typographyStyles.caption,
  },
  addRow: {
    flexDirection: 'row',
    alignItems: 'flex-end',
    gap: space.sm,
    marginTop: space.xs,
  },
  bulletRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    backgroundColor: colors.surfaceMuted,
    padding: space.sm,
    borderRadius: radius.sm,
    marginBottom: space.xs,
  },
  bulletText: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
    flex: 1,
  },
  actionsFooter: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.lg,
    paddingTop: space.md,
    borderTopWidth: borders.thin,
    borderTopColor: colors.borderSubtle,
  },
});
