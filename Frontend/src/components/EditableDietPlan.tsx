import React, { useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';
import type { DietPlan, Meal, HomePlanGuideline } from '../data/domain';
import { Action, Heading, InlineError, Input, Panel, SectionHeading, Tag } from './Ui';
import { Icon } from './Icons';
import { color, round, space, typography } from '../theme/tokens';
import { asMessage } from '../api/client';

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
  days_of_week?: string[];
}

export interface EditableDietData {
  title: string;
  description: string;
  notes: string;
  start_date: string;
  end_date: string;
  meals: EditableMeal[];
  general_guidelines: HomePlanGuideline[];
  dos: string[];
  donts: string[];
  safety: string[];
  caregiver_instructions: Record<string, string[]>;
}

interface EditableDietPlanProps {
  initialPlan?: Partial<DietPlan>;
  isDraft: boolean;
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

export function EditableDietPlan({
  initialPlan,
  isDraft,
  onSave,
  onCancel,
  onRegenerate,
}: EditableDietPlanProps) {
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

  // Parse initial meals
  const initialMeals: EditableMeal[] = (initialPlan?.meals ?? []).map((m, idx) => {
    const rawFoods = Array.isArray(m.foods) ? m.foods : [];
    const foods: FoodItem[] = rawFoods.map((f) =>
      typeof f === 'string' ? { name: f } : { name: f.name || 'Food item', portion: f.portion, notes: f.notes }
    );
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
      days_of_week: Array.isArray(m.days_of_week) ? m.days_of_week.map(String) : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
    };
  });

  // Ensure at least 1 meal
  if (!initialMeals.length) {
    initialMeals.push({
      meal_id: `meal-${Date.now()}-1`,
      name: 'Morning Nourishment',
      meal_time: 'breakfast',
      scheduled_time: '08:30',
      calories_approx: 350,
      description: 'High-protein breakfast to support attention and sustained energy.',
      foods: [{ name: 'Scrambled eggs or fortified oatmeal', portion: '1 bowl' }],
      frequency: 'daily',
      days_of_week: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
    });
  }

  const [meals, setMeals] = useState<EditableMeal[]>(initialMeals);

  // Dos and Donts
  const [dos, setDos] = useState<string[]>(
    initialPlan?.dos ?? ['Encourage independent self-feeding with child-friendly cutlery', 'Maintain consistent meal times']
  );
  const [newDo, setNewDo] = useState('');

  const [donts, setDonts] = useState<string[]>(
    initialPlan?.donts ?? ['Do not force food intake during sensory distress', 'Avoid screen time during meals']
  );
  const [newDont, setNewDont] = useState('');

  // Safety
  const [safety, setSafety] = useState<string[]>(
    initialPlan?.safety ?? ['Verify all allergens before food preparation', 'Cut foods into small manageable bites']
  );
  const [newSafety, setNewSafety] = useState('');

  // Guidelines
  const [guidelines, setGuidelines] = useState<HomePlanGuideline[]>(
    initialPlan?.general_guidelines ?? [
      { category: 'sensory', title: 'Sensory Texture Introduction', description: 'Introduce single-ingredient purees or soft finger foods gradually.' },
    ]
  );
  const [newGuideTitle, setNewGuideTitle] = useState('');
  const [newGuideDesc, setNewGuideDesc] = useState('');

  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const addMeal = () => {
    if (meals.length >= 8) {
      Alert.alert('Maximum Meals Reached', 'A diet plan cannot contain more than 8 meals per day.');
      return;
    }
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
        foods: [{ name: 'Fresh sliced fruit or yogurt', portion: '1 small cup' }],
        frequency: 'daily',
        days_of_week: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
      },
    ]);
  };

  const removeMeal = (index: number) => {
    if (meals.length <= 1) {
      Alert.alert('Required Meal', 'A diet plan must contain at least 1 meal.');
      return;
    }
    setMeals(meals.filter((_, i) => i !== index));
  };

  const updateMeal = (index: number, patch: Partial<EditableMeal>) => {
    const next = [...meals];
    const current = next[index];
    if (!current) return;
    next[index] = { ...current, ...patch };
    setMeals(next);
  };

  const addFood = (mealIdx: number, name: string) => {
    if (!name.trim()) return;
    const current = meals[mealIdx];
    if (!current) return;
    const foods = [...current.foods, { name: name.trim() }];
    updateMeal(mealIdx, { foods });
  };

  const removeFood = (mealIdx: number, foodIdx: number) => {
    const current = meals[mealIdx];
    if (!current || current.foods.length <= 1) {
      Alert.alert('Required Food', 'Each meal must have at least one food item.');
      return;
    }
    const foods = current.foods.filter((_, i) => i !== foodIdx);
    updateMeal(mealIdx, { foods });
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
    if (new Date(endDate) <= new Date(startDate)) {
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

    setError(null);
    setSaving(true);
    try {
      const payload: EditableDietData = {
        title: title.trim(),
        description: notes.trim(),
        notes: notes.trim(),
        start_date: new Date(startDate).toISOString(),
        end_date: new Date(endDate).toISOString(),
        meals,
        general_guidelines: guidelines,
        dos,
        donts,
        safety,
        caregiver_instructions: {
          feeding_support: dos,
          hydration: ['Offer water between meals'],
        },
      };
      await onSave(payload);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setSaving(false);
    }
  };

  return (
    <Panel style={styles.editorContainer}>
      <View style={styles.topHeader}>
        <Heading
          eyebrow={isDraft ? 'AI Nutrition Draft' : 'Active Clinical Plan'}
          title={isDraft ? 'Review & Edit Diet Plan' : 'Modify Nutrition Plan'}
          description="Adjust meals, food items, scheduled times, and clinical feeding guidance."
        />
        <Tag tone={isDraft ? 'amber' : 'teal'} size="compact">
          {isDraft ? 'Draft Status' : 'Approved Plan'}
        </Tag>
      </View>

      <Input label="Plan Title" value={title} onChange={setTitle} placeholder="e.g. Pediatric Nutrition Plan" />
      <Input label="Clinical Diet Notes" value={notes} onChange={setNotes} multiline placeholder="General feeding goals and caregiver guidance" />

      <View style={styles.datesRow}>
        <View style={{ flex: 1 }}>
          <Input label="Start Date (YYYY-MM-DD)" value={startDate} onChange={setStartDate} placeholder="YYYY-MM-DD" />
        </View>
        <View style={{ flex: 1 }}>
          <Input label="End Date (YYYY-MM-DD)" value={endDate} onChange={setEndDate} placeholder="YYYY-MM-DD" />
        </View>
      </View>

      {/* Meals Section */}
      <SectionHeading count={meals.length}>Planned Meals & Schedules</SectionHeading>
      {meals.map((meal, mIdx) => (
        <Panel key={meal.meal_id} style={styles.mealCard}>
          <View style={styles.mealHeaderRow}>
            <Text style={styles.mealIndexLabel}>Meal {mIdx + 1}</Text>
            {meals.length > 1 && (
              <Pressable
                onPress={() => removeMeal(mIdx)}
                accessibilityRole="button"
                accessibilityLabel={`Remove meal ${mIdx + 1}`}
                style={styles.removeMealBtn}
              >
                <Icon name="x" size={16} color={color.danger} />
                <Text style={styles.removeMealText}>Remove</Text>
              </Pressable>
            )}
          </View>

          <Input
            label="Meal Name"
            value={meal.name}
            onChange={(v) => updateMeal(mIdx, { name: v })}
            placeholder="e.g. High-Protein Breakfast"
          />

          {/* Meal Time Selector */}
          <Text style={styles.subLabel}>Meal Category</Text>
          <View style={styles.chipRow}>
            {MEAL_TIMES.map((timeKey) => {
              const active = meal.meal_time === timeKey;
              return (
                <Pressable
                  key={timeKey}
                  onPress={() => updateMeal(mIdx, { meal_time: timeKey })}
                  style={[styles.chip, active && styles.chipActive]}
                >
                  <Text style={[styles.chipText, active && styles.chipTextActive]}>
                    {timeKey.charAt(0).toUpperCase() + timeKey.slice(1)}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          <View style={styles.datesRow}>
            <View style={{ flex: 1 }}>
              <Input
                label="Scheduled Time"
                value={meal.scheduled_time ?? '08:30'}
                onChange={(v) => updateMeal(mIdx, { scheduled_time: v })}
                placeholder="HH:MM (e.g. 08:30)"
              />
            </View>
            <View style={{ flex: 1 }}>
              <Input
                label="Approx. Calories (kcal)"
                value={String(meal.calories_approx ?? 300)}
                onChange={(v) => updateMeal(mIdx, { calories_approx: parseInt(v, 10) || 0 })}
                keyboardType="number-pad"
              />
            </View>
          </View>

          <Input
            label="Meal Description & Sensory Notes"
            value={meal.description ?? ''}
            onChange={(v) => updateMeal(mIdx, { description: v })}
            multiline
            placeholder="e.g. Pureed texture, avoid excessive crunch."
          />

          {/* Foods list */}
          <Text style={styles.subLabel}>Food Items in this Meal</Text>
          {meal.foods.map((food, fIdx) => (
            <View key={fIdx} style={styles.foodRow}>
              <View style={{ flex: 1 }}>
                <Text style={styles.foodName}>{food.name}</Text>
                {food.portion ? <Text style={styles.foodPortion}>Portion: {food.portion}</Text> : null}
              </View>
              {meal.foods.length > 1 && (
                <Pressable onPress={() => removeFood(mIdx, fIdx)} style={styles.removeFoodBtn}>
                  <Icon name="x" size={14} color={color.danger} />
                </Pressable>
              )}
            </View>
          ))}
          <NewFoodInput onAdd={(item) => addFood(mIdx, item)} />
        </Panel>
      ))}

      <View style={{ marginTop: space.sm, marginBottom: space.lg }}>
        <Action label="Add Meal to Plan" icon="plus" secondary onPress={addMeal} />
      </View>

      {/* Clinical Feeding Guidelines */}
      <SectionHeading>Feeding Guidance & Do's / Don'ts</SectionHeading>
      <Panel>
        <Text style={styles.subLabel}>Positive Feeding Do's</Text>
        {dos.map((item, i) => (
          <View key={i} style={styles.bulletRow}>
            <Icon name="check-circle" size={16} color={color.teal} />
            <Text style={styles.bulletText}>{item}</Text>
            <Pressable onPress={() => setDos(dos.filter((_, idx) => idx !== i))}>
              <Icon name="x" size={14} color={color.inkMuted} />
            </Pressable>
          </View>
        ))}
        <AddItemInput placeholder="Add a positive feeding guideline..." onAdd={(v) => setDos([...dos, v])} />

        <Text style={[styles.subLabel, { marginTop: space.md }]}>Feeding Don'ts & Triggers</Text>
        {donts.map((item, i) => (
          <View key={i} style={styles.bulletRow}>
            <Icon name="x" size={16} color={color.danger} />
            <Text style={styles.bulletText}>{item}</Text>
            <Pressable onPress={() => setDonts(donts.filter((_, idx) => idx !== i))}>
              <Icon name="x" size={14} color={color.inkMuted} />
            </Pressable>
          </View>
        ))}
        <AddItemInput placeholder="Add a feeding restriction or trigger..." onAdd={(v) => setDonts([...donts, v])} />

        <Text style={[styles.subLabel, { marginTop: space.md }]}>Safety & Choking Prevention</Text>
        {safety.map((item, i) => (
          <View key={i} style={styles.bulletRow}>
            <Icon name="activity" size={16} color={color.warning} />
            <Text style={styles.bulletText}>{item}</Text>
            <Pressable onPress={() => setSafety(safety.filter((_, idx) => idx !== i))}>
              <Icon name="x" size={14} color={color.inkMuted} />
            </Pressable>
          </View>
        ))}
        <AddItemInput placeholder="Add a safety protocol..." onAdd={(v) => setSafety([...safety, v])} />
      </Panel>

      <InlineError message={error} />

      {/* Action Footer */}
      <View style={styles.actionsFooter}>
        <Action label={saving ? 'Saving...' : isDraft ? 'Save & Review Draft' : 'Update Active Diet Plan'} busy={saving} onPress={() => void submit()} />
        {onRegenerate && (
          <Action label="Regenerate with AI" secondary icon="refresh" onPress={() => void onRegenerate()} />
        )}
        <Action label="Cancel & Exit" secondary onPress={onCancel} />
      </View>
    </Panel>
  );
}

function NewFoodInput({ onAdd }: { onAdd: (name: string) => void }) {
  const [text, setText] = useState('');
  return (
    <View style={styles.newFoodRow}>
      <View style={{ flex: 1 }}>
        <Input label="" placeholder="e.g. Steamed sweet potato (1/2 cup)" value={text} onChange={setText} />
      </View>
      <Pressable
        onPress={() => {
          if (text.trim()) {
            onAdd(text.trim());
            setText('');
          }
        }}
        style={styles.addFoodBtn}
      >
        <Text style={styles.addFoodBtnText}>Add Food</Text>
      </Pressable>
    </View>
  );
}

function AddItemInput({ placeholder, onAdd }: { placeholder: string; onAdd: (val: string) => void }) {
  const [val, setVal] = useState('');
  return (
    <View style={styles.addItemRow}>
      <View style={{ flex: 1 }}>
        <Input label="" placeholder={placeholder} value={val} onChange={setVal} />
      </View>
      <Pressable
        onPress={() => {
          if (val.trim()) {
            onAdd(val.trim());
            setVal('');
          }
        }}
        style={styles.addItemBtn}
      >
        <Text style={styles.addItemBtnText}>Add</Text>
      </Pressable>
    </View>
  );
}

const styles = StyleSheet.create({
  editorContainer: {
    padding: space.md,
    borderRadius: round.lg,
    backgroundColor: color.surface,
  },
  topHeader: {
    marginBottom: space.md,
  },
  datesRow: {
    flexDirection: 'row',
    gap: space.md,
  },
  mealCard: {
    backgroundColor: color.surfaceMuted,
    borderRadius: round.md,
    padding: space.md,
    marginBottom: space.md,
    borderWidth: 1,
    borderColor: color.border,
  },
  mealHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xs,
  },
  mealIndexLabel: {
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  removeMealBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
    paddingVertical: 4,
    paddingHorizontal: 8,
  },
  removeMealText: {
    fontSize: typography.size.tiny,
    color: color.danger,
    fontWeight: typography.weight.bold,
  },
  subLabel: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.bold,
    color: color.inkSecondary,
    marginTop: space.sm,
    marginBottom: space.xs,
    textTransform: 'uppercase',
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  chip: {
    paddingVertical: 6,
    paddingHorizontal: 12,
    borderRadius: round.full,
    backgroundColor: color.surface,
    borderWidth: 1,
    borderColor: color.border,
  },
  chipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primary,
  },
  chipText: {
    fontSize: typography.size.small,
    color: color.inkSecondary,
  },
  chipTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
  foodRow: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: color.surface,
    padding: space.sm,
    borderRadius: round.sm,
    borderWidth: 1,
    borderColor: color.border,
    marginBottom: 6,
  },
  foodName: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.medium,
    color: color.ink,
  },
  foodPortion: {
    fontSize: typography.size.tiny,
    color: color.inkMuted,
  },
  removeFoodBtn: {
    padding: 6,
  },
  newFoodRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    marginTop: space.xs,
  },
  addFoodBtn: {
    backgroundColor: color.teal,
    paddingVertical: 10,
    paddingHorizontal: 14,
    borderRadius: round.md,
    alignSelf: 'flex-end',
    marginBottom: 4,
  },
  addFoodBtnText: {
    color: color.inkInverse,
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
  },
  bulletRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    backgroundColor: color.surfaceMuted,
    padding: space.sm,
    borderRadius: round.sm,
    marginBottom: 6,
  },
  bulletText: {
    flex: 1,
    fontSize: typography.size.body,
    color: color.ink,
  },
  addItemRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    marginTop: space.xs,
  },
  addItemBtn: {
    backgroundColor: color.primary,
    paddingVertical: 10,
    paddingHorizontal: 16,
    borderRadius: round.md,
    alignSelf: 'flex-end',
    marginBottom: 4,
  },
  addItemBtnText: {
    color: color.inkInverse,
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
  },
  actionsFooter: {
    marginTop: space.lg,
    gap: space.sm,
  },
});
