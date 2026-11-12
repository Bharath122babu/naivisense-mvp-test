/**
 * Pure TypeScript domain specifications for NaiviSense Diet & Nutrition Management.
 * Preserves truthful food/meal schemas without fabricating macro/nutrient values.
 * Zero React/Native runtime imports so all rules run in Node contract suites.
 */
import type { DietPlan, DietRequestItem, Meal, Role } from '../../data/domain';
import { planCurrent } from '../../lib/schedule';
import { normalizeMealFood, sortMealsByTime } from '../child/helpers';

export type DietPlanDisplayStatus = 'active' | 'expired' | 'draft' | 'none';
export type DietRequestFilter = 'all' | 'active' | 'completed';

export interface NormalizedFoodItem {
  name: string;
  portion?: string;
  notes?: string;
}

export function sortMealsChronologically(meals?: Meal[] | null): Meal[] {
  return sortMealsByTime(meals);
}

export function extractMealFoodItems(meal: Meal): NormalizedFoodItem[] {
  if (!Array.isArray(meal.foods)) return [];
  const items: NormalizedFoodItem[] = [];
  for (const entry of meal.foods) {
    if (typeof entry === 'string') {
      if (!entry.trim()) continue;
    } else if (entry && typeof entry === 'object') {
      const rec = entry as { name?: unknown; title?: unknown; item?: unknown };
      const rawName = String(rec.name ?? rec.title ?? rec.item ?? '').trim();
      if (!rawName) continue;
    } else {
      continue;
    }
    const normalized = normalizeMealFood(entry);
    if (normalized.name && normalized.name.trim()) {
      items.push(normalized);
    }
  }
  return items;
}

export function formatMealTimingLabel(meal: Meal): string {
  const raw = String(meal.meal_time ?? meal.time_of_day ?? 'meal').trim().toLowerCase();
  const base = raw ? raw.charAt(0).toUpperCase() + raw.slice(1) : 'Meal';
  const exactTime = meal.scheduled_time?.trim();
  return exactTime ? `${base} · ${exactTime}` : base;
}

export function resolveMealCaloriesDisplay(calories?: number | string): string | null {
  if (calories === undefined || calories === null || calories === '') return null;
  const parsed = Number(calories);
  if (!Number.isFinite(parsed) || parsed <= 0) return null;
  return `~${Math.round(parsed)} kcal`;
}

export function resolveDietPlanState(
  plan?: DietPlan | null,
  hasPendingDraft = false
): { status: DietPlanDisplayStatus; label: string; badgeStatus: 'active' | 'inactive' | 'pending' } {
  if (plan) {
    if (planCurrent(plan)) {
      return { status: 'active', label: 'Active Plan', badgeStatus: 'active' };
    }
    return { status: 'expired', label: 'Past Plan', badgeStatus: 'inactive' };
  }
  if (hasPendingDraft) {
    return { status: 'draft', label: 'Draft Pending Review', badgeStatus: 'pending' };
  }
  return { status: 'none', label: 'No Active Plan', badgeStatus: 'inactive' };
}

export function resolveDietRequestCapabilities(role?: Role | string, status?: string) {
  const canViewQueue =
    role === 'therapist' ||
    role === 'center_head' ||
    role === 'dietician' ||
    role === 'lead_therapist';
  const canCreate = role === 'therapist' || role === 'center_head';
  const canAssignDietician = role === 'center_head';
  const canAdvance = role === 'dietician';
  const canAuthorDietPlan = role === 'dietician' || role === 'therapist';

  return {
    canViewQueue,
    canCreate,
    canAssignDietician,
    canAdvanceToAccepted: canAdvance && status === 'requested',
    canAdvanceToInProgress: canAdvance && status === 'accepted',
    canMarkCompleted: canAdvance && (status === 'accepted' || status === 'in_progress'),
    canAuthorPlanForRequest: canAdvance && status !== 'completed' && status !== 'cancelled' && status !== 'rejected',
    canAuthorDietPlan,
  };
}

export function filterDietRequests(
  items: readonly DietRequestItem[],
  filter: DietRequestFilter,
  query = '',
  childNames?: Map<string, string>
): DietRequestItem[] {
  const q = query.trim().toLowerCase();
  return items.filter((item) => {
    const status = String(item.status || 'requested').toLowerCase();
    if (filter === 'active' && ['completed', 'cancelled', 'rejected'].includes(status)) {
      return false;
    }
    if (filter === 'completed' && !['completed', 'cancelled', 'rejected'].includes(status)) {
      return false;
    }
    if (!q) return true;
    const childName = childNames?.get(item.child_id)?.toLowerCase() ?? '';
    return (
      childName.includes(q) ||
      String(item.reason || '').toLowerCase().includes(q) ||
      String(item.notes || '').toLowerCase().includes(q)
    );
  });
}
