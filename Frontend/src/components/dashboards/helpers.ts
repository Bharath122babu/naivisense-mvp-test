/**
 * Pure TypeScript view-model helpers and formatting utilities for all 7 NaiviSense dashboards.
 * Contains zero React/React Native runtime imports so all dashboard data transformations,
 * wall-clock formatters, currency calculations, and RBAC aggregation logic can be verified
 * directly by `npm run test:contracts`.
 */
import { ApiError } from '../../api/client';
import {
  childAge,
  personName,
  recordId,
  type Child,
  type DietPlan,
  type HomePlan,
  type Notice,
  type PaymentCurrencyGroup,
  type PaymentSummary,
  type Session,
  type Task,
  type TaskLog,
} from '../../data/domain';
import { centreDate, isScheduled, loggedFor, planCurrent } from '../../lib/schedule';

export type DashboardTone = 'blue' | 'green' | 'teal' | 'red' | 'amber' | 'neutral' | 'purple';

export interface HomeTaskView {
  taskId: string;
  title: string;
  description: string;
  timeOfDay: 'morning' | 'afternoon' | 'evening';
  durationMin: number;
  instructions: string[];
  loggedToday: boolean;
  logStatus: 'not_logged' | 'pending' | 'approved' | 'rejected';
  canComplete: boolean;
  canUndo: boolean;
}

export interface LeadTeamMemberSummary {
  therapistId: string;
  name: string;
  therapyTypes: string[];
  assignedChildren: { childId: string; childName: string; therapyType: string }[];
}

export interface CategorizedDietRequests {
  urgentNew: Record<string, unknown>[];
  inProgress: Record<string, unknown>[];
  completed: Record<string, unknown>[];
  activeCount: number;
}

export interface FormattedPaymentTotals {
  currency: string;
  collectedFormatted: string;
  pendingFormatted: string;
  refundedFormatted: string;
  pendingCount: number;
  totalCount: number;
  extraCurrencies: { currency: string; collectedFormatted: string; pendingCount: number }[];
}

export interface CentrePipelineSummary {
  total: number;
  active: number;
  pending: number;
  suspended: number;
  rejected: number;
}

/** Graceful 404 helper: swallows only HTTP 404 (empty resource), rethrows auth/server errors. */
export async function optional404<T>(fn: () => Promise<T>): Promise<T | null> {
  try {
    return await fn();
  } catch (err) {
    if (err instanceof ApiError && err.status === 404) {
      return null;
    }
    throw err;
  }
}

/** Calm time-of-day clinical greeting using local clock hour. */
export function getGreeting(now: Date = new Date()): string {
  const hour = now.getHours();
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

/** Clean human-readable date string for dashboard header subtitle. */
export function formatDashboardDate(now: Date = new Date()): string {
  try {
    return new Intl.DateTimeFormat('en-US', {
      weekday: 'long',
      month: 'short',
      day: 'numeric',
    }).format(now);
  } catch {
    return now.toDateString();
  }
}

/** ORM `model_dict(Notification)` returns `read`, whereas client legacy code sometimes expects `is_read` / `read_at`. */
export function isNotificationUnread(notice: Notice): boolean {
  if (typeof notice.is_read === 'boolean') return !notice.is_read;
  if (typeof notice.read === 'boolean') return !notice.read;
  return !notice.read_at;
}

export function unreadNotifications(notices: Notice[] | null | undefined): Notice[] {
  return (notices ?? []).filter(isNotificationUnread);
}

/** Builds a fast childId -> Child lookup map using `recordId` so `_id` / `id` both resolve. */
export function resolveChildMap(children: Child[] | null | undefined): Map<string, Child> {
  const map = new Map<string, Child>();
  for (const child of children ?? []) {
    const id = recordId(child);
    if (id) map.set(id, child);
  }
  return map;
}

/** Resolves a child's display name from either nested objects, raw field fallbacks, or the child directory map. */
export function resolveChildName(
  childRef: unknown,
  childMap?: Map<string, Child>,
  fallbackLabel = 'Child care record'
): string {
  const nested = personName(childRef);
  if (nested) return nested;
  const cid = recordId(childRef);
  if (cid && childMap?.has(cid)) {
    return childMap.get(cid)!.name;
  }
  return fallbackLabel;
}

/** Formats child metadata concisely without fabricated placeholder claims. */
export function formatChildMeta(child: Child): string {
  const age = childAge(child);
  const ageStr = age === null ? 'Age not recorded' : `${age} yrs`;
  const diag = Array.isArray(child.diagnosis)
    ? child.diagnosis.filter(Boolean).join(', ')
    : child.diagnosis?.trim() || '';
  return diag ? `${ageStr} · ${diag}` : ageStr;
}

const TIME_OF_DAY_ORDER: Record<'morning' | 'afternoon' | 'evening', number> = {
  morning: 0,
  afternoon: 1,
  evening: 2,
};

function normalizeTimeOfDay(raw?: string): 'morning' | 'afternoon' | 'evening' {
  const val = (raw || 'morning').trim().toLowerCase();
  if (val === 'afternoon') return 'afternoon';
  if (val === 'evening') return 'evening';
  return 'morning';
}

function findMatchingLogForToday(
  task: Task,
  logs: TaskLog[],
  now: Date,
  offsetSeconds?: number
): TaskLog | null {
  const tid = task.task_id ?? task.id;
  if (!tid) return null;
  const planItem = {
    task_id: tid,
    frequency: task.frequency,
    days_of_week: task.days_of_week,
  };
  const targetDay = centreDate(now, offsetSeconds);
  return (
    logs.find((log) => loggedFor(planItem, [log], targetDay, offsetSeconds)) ?? null
  );
}

/**
 * Resolves today's active home plan activities for the Parent dashboard using
 * centre calendar timezone (`center_utc_offset_seconds`) and recurrence rules.
 */
export function getTodayHomeTasks(
  plan: HomePlan | null | undefined,
  logs: TaskLog[] | null | undefined,
  now: Date = new Date()
): { planIsCurrent: boolean; tasks: HomeTaskView[]; doneCount: number } {
  if (!plan || !plan.tasks?.length) {
    return { planIsCurrent: false, tasks: [], doneCount: 0 };
  }
  const active = planCurrent(plan, now);
  if (!active) {
    return { planIsCurrent: false, tasks: [], doneCount: 0 };
  }

  const today = centreDate(now, plan.center_utc_offset_seconds);
  const allLogs = logs ?? [];

  const tasks: HomeTaskView[] = [];
  plan.tasks.forEach((rawTask, index) => {
    const taskId = rawTask.task_id ?? rawTask.id ?? `task-${index + 1}`;
    const scheduled = isScheduled(
      {
        task_id: taskId,
        frequency: rawTask.frequency,
        days_of_week: rawTask.days_of_week,
      },
      today
    );
    if (!scheduled) return;

    const matchedLog = findMatchingLogForToday(
      { ...rawTask, task_id: taskId },
      allLogs,
      now,
      plan.center_utc_offset_seconds
    );

    const logStatus: HomeTaskView['logStatus'] = matchedLog
      ? matchedLog.status === 'approved'
        ? 'approved'
        : matchedLog.status === 'rejected'
          ? 'rejected'
          : 'pending'
      : 'not_logged';

    const loggedToday = Boolean(matchedLog);
    tasks.push({
      taskId,
      title: rawTask.title || rawTask.name || `Activity ${index + 1}`,
      description: rawTask.description || rawTask.notes || '',
      timeOfDay: normalizeTimeOfDay(rawTask.time_of_day),
      durationMin: Number(rawTask.duration_min) > 0 ? Number(rawTask.duration_min) : 10,
      instructions: Array.isArray(rawTask.instructions)
        ? rawTask.instructions.map(String).filter(Boolean)
        : [],
      loggedToday,
      logStatus,
      canComplete: !loggedToday,
      canUndo: loggedToday && logStatus === 'pending',
    });
  });

  tasks.sort((a, b) => TIME_OF_DAY_ORDER[a.timeOfDay] - TIME_OF_DAY_ORDER[b.timeOfDay]);
  const doneCount = tasks.filter((t) => t.loggedToday).length;
  return { planIsCurrent: true, tasks, doneCount };
}

/**
 * Formats integer minor units (`amount_paise`) without float drift or mixing multi-currency totals.
 * Never defaults to INR formatting for unknown currencies; uses exact ISO code fallback.
 */
export function formatPaiseCurrency(paise: number | null | undefined, currency = 'INR'): string {
  const safePaise = typeof paise === 'number' && Number.isFinite(paise) ? Math.round(paise) : 0;
  const code = (currency || 'INR').trim().toUpperCase();
  const major = safePaise / 100;
  try {
    return new Intl.NumberFormat(code === 'INR' ? 'en-IN' : 'en-US', {
      style: 'currency',
      currency: code,
      maximumFractionDigits: major % 1 === 0 ? 0 : 2,
    }).format(major);
  } catch {
    return `${code} ${major.toFixed(major % 1 === 0 ? 0 : 2)}`;
  }
}

/** Parses `/payments/summary` payload safely without combining unlike currencies. */
export function parsePaymentSummary(raw: Record<string, unknown> | null | undefined): FormattedPaymentTotals {
  const summary = (raw ?? {}) as Partial<PaymentSummary>;
  const currency = String(summary.currency || 'INR').toUpperCase();
  const paid = Number(summary.total_paid_paise ?? summary.total_collected_paise ?? 0);
  const pending = Number(summary.total_pending_paise ?? 0);
  const refunded = Number(summary.total_refunded_paise ?? 0);
  const pendingCount = Number(summary.pending_payments ?? 0);
  const totalCount = Number(summary.count ?? summary.total_payments ?? 0);

  const extraCurrencies: FormattedPaymentTotals['extraCurrencies'] = [];
  if (summary.totals_by_currency && typeof summary.totals_by_currency === 'object') {
    for (const [code, grp] of Object.entries(summary.totals_by_currency)) {
      if (code.toUpperCase() === currency || !grp) continue;
      const g = grp as Partial<PaymentCurrencyGroup>;
      extraCurrencies.push({
        currency: code.toUpperCase(),
        collectedFormatted: formatPaiseCurrency(Number(g.total_paid_paise ?? 0), code),
        pendingCount: Number(g.pending_payments ?? 0),
      });
    }
  }

  return {
    currency,
    collectedFormatted: formatPaiseCurrency(paid, currency),
    pendingFormatted: formatPaiseCurrency(pending, currency),
    refundedFormatted: formatPaiseCurrency(refunded, currency),
    pendingCount,
    totalCount,
    extraCurrencies,
  };
}

/**
 * Formats a session's authoritative centre wall time (`center_scheduled_at`) cleanly without
 * handset-timezone distortion via `Date.parse(center_scheduled_at)`.
 */
export function formatSessionWallClock(session: Session): {
  timeLabel: string;
  dateLabel: string;
  timezoneLabel: string;
} {
  const zone = session.center_timezone?.trim() || 'Centre time';
  const local = session.center_scheduled_at;
  const wallMatch = local?.match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/);
  if (wallMatch) {
    const [, y, m, d, hhStr, mm] = wallMatch;
    const hh = Number(hhStr);
    const period = hh >= 12 ? 'PM' : 'AM';
    const hour12 = hh % 12 === 0 ? 12 : hh % 12;
    const timeLabel = `${hour12}:${mm} ${period}`;
    const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const monthName = monthNames[Math.max(0, Number(m) - 1)] ?? m;
    const dateLabel = `${Number(d)} ${monthName} ${y}`;
    return { timeLabel, dateLabel, timezoneLabel: zone };
  }

  const raw = session.scheduled_at_utc || session.scheduled_at || session.date;
  if (!raw) {
    return { timeLabel: 'TBD', dateLabel: 'Not scheduled', timezoneLabel: zone };
  }
  const instant = new Date(raw);
  if (Number.isNaN(instant.getTime())) {
    return { timeLabel: 'TBD', dateLabel: 'Invalid date', timezoneLabel: zone };
  }
  try {
    const useZone = session.center_timezone?.trim() || 'UTC';
    const timeLabel = new Intl.DateTimeFormat('en-US', {
      timeZone: useZone,
      hour: 'numeric',
      minute: '2-digit',
    }).format(instant);
    const dateLabel = new Intl.DateTimeFormat('en-GB', {
      timeZone: useZone,
      day: 'numeric',
      month: 'short',
      year: 'numeric',
    }).format(instant);
    return { timeLabel, dateLabel, timezoneLabel: useZone };
  } catch {
    return {
      timeLabel: `${instant.toISOString().slice(11, 16)} UTC`,
      dateLabel: instant.toISOString().slice(0, 10),
      timezoneLabel: 'UTC',
    };
  }
}

/** Short clean relative/short-date label for queue items (`concerns`, `requests`, `jobs`). */
export function formatShortTimestamp(raw?: unknown): string {
  if (typeof raw !== 'string' || !raw.trim()) return 'Recently';
  const dt = new Date(raw);
  if (Number.isNaN(dt.getTime())) return raw.slice(0, 10);
  try {
    return new Intl.DateTimeFormat('en-GB', {
      day: 'numeric',
      month: 'short',
    }).format(dt);
  } catch {
    return raw.slice(0, 10);
  }
}

/** Responsive KPI column count: 1 col below 340px, 2 cols on mobile, 3-4 cols on tablet/desktop. */
export function resolveMetricGridCols(viewportWidth: number, itemCount: number): number {
  if (itemCount <= 1) return 1;
  if (viewportWidth < 330) return 1;
  if (viewportWidth < 768) return 2;
  if (itemCount === 3) return 3;
  return itemCount >= 4 ? 4 : itemCount;
}

/** Splits an array into explicit rows so flex grids never collapse or overflow unpredictably. */
export function chunkArray<T>(items: readonly T[], size: number): T[][] {
  const safeSize = Math.max(1, size);
  const rows: T[][] = [];
  for (let i = 0; i < items.length; i += safeSize) {
    rows.push(items.slice(i, i + safeSize));
  }
  return rows;
}

/**
 * Aggregates therapist caseloads safely from authorized `GET /children` assignments
 * for roles like `lead_therapist` that do NOT have `/users/therapists-overview` access (403).
 */
export function aggregateLeadTherapistTeam(children: Child[] | null | undefined): LeadTeamMemberSummary[] {
  const map = new Map<string, LeadTeamMemberSummary>();
  for (const child of children ?? []) {
    const childId = recordId(child);
    for (const assignment of child.therapists ?? []) {
      const tid = recordId(assignment.therapist_id);
      if (!tid) continue;
      const tName =
        assignment.therapist_name ||
        personName(assignment.therapist_id) ||
        'Assigned clinician';
      const existing = map.get(tid) ?? {
        therapistId: tid,
        name: tName,
        therapyTypes: [],
        assignedChildren: [],
      };
      if (assignment.therapy_type && !existing.therapyTypes.includes(assignment.therapy_type)) {
        existing.therapyTypes.push(assignment.therapy_type);
      }
      if (!existing.assignedChildren.some((c) => c.childId === childId)) {
        existing.assignedChildren.push({
          childId,
          childName: child.name,
          therapyType: assignment.therapy_type || 'therapy',
        });
      }
      map.set(tid, existing);
    }
  }
  return Array.from(map.values()).sort((a, b) => a.name.localeCompare(b.name));
}

/** Partitions diet consultation requests using actual backend statuses (`requested`, `accepted`, `in_progress`, `completed`, `rejected`). */
export function partitionDietRequests(requests: Record<string, unknown>[] | null | undefined): CategorizedDietRequests {
  const urgentNew: Record<string, unknown>[] = [];
  const inProgress: Record<string, unknown>[] = [];
  const completed: Record<string, unknown>[] = [];

  for (const req of requests ?? []) {
    const status = String(req.status ?? 'requested').toLowerCase();
    if (status === 'completed' || status === 'rejected') {
      completed.push(req);
    } else if (status === 'in_progress' || status === 'accepted') {
      inProgress.push(req);
    } else {
      urgentNew.push(req);
    }
  }

  return {
    urgentNew,
    inProgress,
    completed,
    activeCount: urgentNew.length + inProgress.length,
  };
}

/** Summarizes registered centres for Platform Admin without inventing fields. */
export function summarizeCentres(centres: Record<string, unknown>[] | null | undefined): CentrePipelineSummary {
  const rows = centres ?? [];
  let active = 0;
  let pending = 0;
  let suspended = 0;
  let rejected = 0;
  for (const row of rows) {
    const st = String(row.status ?? '').toLowerCase();
    if (st === 'active') active++;
    else if (st === 'pending') pending++;
    else if (st === 'suspended') suspended++;
    else if (st === 'rejected') rejected++;
  }
  return { total: rows.length, active, pending, suspended, rejected };
}

/** Summarizes diet plan header dates/meal count cleanly for Dietician status panel. */
export function summarizeDietStatus(
  activePlan: DietPlan | null | undefined,
  pendingDraft: { status?: string } | null | undefined
): {
  status: 'pending_draft' | 'active' | 'none';
  label: string;
  mealCount: number;
  title: string;
} {
  if (pendingDraft && String(pendingDraft.status ?? '').toLowerCase() === 'pending') {
    return {
      status: 'pending_draft',
      label: 'AI Draft Awaiting Review',
      mealCount: 0,
      title: 'Pending Diet Plan Draft',
    };
  }
  if (activePlan) {
    return {
      status: 'active',
      label: activePlan.is_current === false ? 'Past Diet Plan' : 'Active Diet Plan',
      mealCount: activePlan.meals?.length ?? 0,
      title: activePlan.title || 'Nutritional Plan',
    };
  }
  return {
    status: 'none',
    label: 'No Active Diet Plan',
    mealCount: 0,
    title: 'No Plan Assigned',
  };
}

/** Extracts normalized assessment snapshot from `GET /assessments?childId=...` safely. */
export function extractLatestAssessment(assessments: Record<string, unknown>[] | null | undefined): {
  id: string;
  type: string;
  dateLabel: string;
  overallScorePct: number | null;
  riskLevel: string | null;
} | null {
  const first = (assessments ?? [])[0];
  if (!first) return null;
  const rawScore = first.overall_score_pct;
  return {
    id: recordId(first),
    type: String(first.type ?? 'Assessment'),
    dateLabel: formatShortTimestamp(first.date ?? first.created_at),
    overallScorePct: typeof rawScore === 'number' && Number.isFinite(rawScore) ? Math.round(rawScore) : null,
    riskLevel: typeof first.risk_level === 'string' ? first.risk_level : null,
  };
}
