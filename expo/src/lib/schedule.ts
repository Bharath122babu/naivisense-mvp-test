/** Translated from Flutter core/utils/plan_schedule.dart; use centre-local calendar days. */
const weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
export interface PlanItem { frequency?: string; days_of_week?: (string | number)[]; task_id?: string; meal_id?: string }
export interface OccurrenceLog { task_id?: string; meal_id?: string; status?: string; log_date?: string; logged_at?: string }
export function centreDate(now: Date, offsetSeconds?: number): Date {
  if (offsetSeconds === undefined) {
    // Represent local calendar components in a UTC date for deterministic comparisons.
    return new Date(Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()));
  }
  const shifted = new Date(now.getTime() + offsetSeconds * 1000);
  return new Date(Date.UTC(shifted.getUTCFullYear(), shifted.getUTCMonth(), shifted.getUTCDate()));
}
function logDay(raw: string, offsetSeconds?: number): Date | null {
  if (/^\d{4}-\d{2}-\d{2}$/.test(raw)) {
    const [year, month, day] = raw.split('-').map(Number);
    return new Date(Date.UTC(year!, month! - 1, day!));
  }
  const instant = new Date(raw);
  return Number.isNaN(instant.getTime()) ? null : centreDate(instant, offsetSeconds);
}
export function isScheduled(item: PlanItem, when: Date): boolean {
  if (item.frequency !== 'weekly' || !item.days_of_week?.length) return true;
  const index = (when.getUTCDay() + 6) % 7; // Monday = 0
  const name = weekdays[index]!;
  return item.days_of_week.some(day => {
    const candidate = String(day).trim().toLowerCase();
    return candidate === name || candidate === name.slice(0, 3) || candidate === String(index);
  });
}
export function sameOccurrence(date: Date, now: Date, flexibleWeekly = false): boolean {
  const start = new Date(now.getTime());
  if (flexibleWeekly) start.setUTCDate(now.getUTCDate() - ((now.getUTCDay() + 6) % 7));
  const stop = new Date(start.getTime());
  stop.setUTCDate(stop.getUTCDate() + (flexibleWeekly ? 7 : 1));
  return date >= start && date < stop;
}
export function loggedFor(item: PlanItem, logs: OccurrenceLog[], now: Date, offsetSeconds?: number): boolean {
  const flexible = item.frequency === 'weekly' && !item.days_of_week?.length;
  const id = item.task_id ?? item.meal_id;
  return logs.some(log => {
    if ((log.task_id ?? log.meal_id) !== id || log.status === 'rejected') return false;
    const day = logDay(log.log_date ?? log.logged_at ?? '', offsetSeconds);
    return !!day && sameOccurrence(day, now, flexible);
  });
}
export function planCurrent(plan: { is_current?: boolean; is_active?: boolean; start_date?: string;
  end_date?: string; center_utc_offset_seconds?: number }, date = new Date()): boolean {
  if (typeof plan.is_current === 'boolean') return plan.is_current;
  if (!plan.is_active || !plan.start_date || !plan.end_date) return false;
  const day = centreDate(date, plan.center_utc_offset_seconds);
  const start = logDay(plan.start_date.slice(0, 10));
  const end = logDay(plan.end_date.slice(0, 10));
  return !!start && !!end && day >= start && day <= end;
}
