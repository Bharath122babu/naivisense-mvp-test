import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import type { Meal } from '../../data/domain';
import { formatPlanRecurrence } from '../child/helpers';
import { borders, colors, radius, space, typographyStyles } from '../../theme/tokens';
import { StatusBadge, Tag } from '../Ui';
import { FoodItemRow } from './FoodItemRow';
import {
  extractMealFoodItems,
  formatMealTimingLabel,
  resolveMealCaloriesDisplay,
} from './nutritionSpecs';

export interface MealCardProps {
  meal: Meal;
  index?: number;
  logged?: boolean;
  recurrenceLabel?: string;
  children?: React.ReactNode;
}

export function MealCard({
  meal,
  index = 0,
  logged,
  recurrenceLabel,
  children,
}: MealCardProps) {
  const foods = extractMealFoodItems(meal);
  const timingLabel = formatMealTimingLabel(meal);
  const caloriesLabel = resolveMealCaloriesDisplay(meal.calories_approx);
  const recurrence =
    recurrenceLabel ?? formatPlanRecurrence(meal.frequency, meal.days_of_week);

  return (
    <View style={[localStyles.card, logged && localStyles.cardLogged]}>
      <View style={localStyles.headerRow}>
        <View style={localStyles.titleCol}>
          <Text style={localStyles.mealName}>
            {meal.name || meal.title || `Meal ${index + 1}`}
          </Text>
          <View style={localStyles.metaChips}>
            <Tag tone="blue" size="compact">
              {timingLabel}
            </Tag>
            {recurrence ? (
              <Tag tone="neutral" size="compact">
                {recurrence}
              </Tag>
            ) : null}
            {caloriesLabel ? (
              <Tag tone="neutral" size="compact">
                {caloriesLabel}
              </Tag>
            ) : null}
          </View>
        </View>

        {typeof logged === 'boolean' ? (
          <StatusBadge
            status={logged ? 'approved' : 'pending'}
            label={logged ? 'Logged' : 'Due today'}
            size="compact"
          />
        ) : null}
      </View>

      {foods.length > 0 ? (
        <View style={localStyles.foodsList}>
          {foods.map((food, fIdx) => (
            <FoodItemRow
              key={`${food.name}-${fIdx}`}
              name={food.name}
              portion={food.portion}
              notes={food.notes}
              showDivider={fIdx < foods.length - 1}
            />
          ))}
        </View>
      ) : null}

      {meal.description ? (
        <Text style={localStyles.description}>{meal.description}</Text>
      ) : null}
      {meal.instructions ? (
        <Text style={localStyles.instructions}>Preparation: {meal.instructions}</Text>
      ) : null}

      {children ? <View style={localStyles.footer}>{children}</View> : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  card: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: space.md,
    gap: space.sm,
  },
  cardLogged: {
    borderColor: colors.accentBorder,
    backgroundColor: colors.surfaceSoftTeal,
  },
  headerRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  titleCol: {
    flex: 1,
    minWidth: 0,
    gap: space.xs,
  },
  mealName: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  metaChips: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  foodsList: {
    backgroundColor: colors.surface,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    paddingHorizontal: space.sm,
    paddingVertical: space.xxs,
  },
  description: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
  },
  instructions: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
  },
  footer: {
    paddingTop: space.xs,
  },
});
