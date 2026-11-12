/**
 * Pure TypeScript view-model helpers, RBAC capability flags, and clinical formatters
 * for the NaiviSense Child Profile workspace (`app/(app)/child/[id].tsx`).
 * Contains zero React/React Native runtime imports so all role rules, clinical
 * calculations, schedule formatting, and privacy redactions are verified directly
 * by `npm run test:contracts`.
 */
import { ASSESSMENT_DOMAINS } from '../../data/assessmentCatalog';

export type DomainType = (typeof ASSESSMENT_DOMAINS)[number]['type'];
import {
  recordId,
  sessionCentreDate,
  type AlertItem,
  type AssessmentRecord,
  type Child,
  type ClinicalReview,
  type Concern,
  type GoalItem,
  type Meal,
  type Role,
  type Session,
  type Task,
  type TherapistRoutineSlot,
} from '../../data/domain';
import type { IconName } from '../iconNames';
import { formatShortTimestamp, type DashboardTone } from '../dashboards/helpers';

export type ChildTabId =
  | 'overview'
  | 'today'
  | 'progress'
  | 'assessments'
  | 'sessions'
  | 'home_plan'
  | 'diet'
  | 'goals'
  | 'observations_alerts'
  | 'media';

export interface ChildTabDefinition {
  id: ChildTabId;
  label: string;
  shortLabel: string;
  icon: IconName;
}

export interface ChildProfileCapabilities {
  canAccessChildProfile: boolean;
  tabs: ChildTabDefinition[];
  canEditChildIntake: boolean;
  canOpenAdminReport: boolean;
  canScheduleSession: boolean;
  canCreateAssessment: boolean;
  canViewPendingHomeDraft: boolean;
  canManageHomePlan: boolean;
  canLogHomeTasks: boolean;
  canViewPendingDietDraft: boolean;
  canManageDietPlan: boolean;
  canRequestDietician: boolean;
  canViewDietRequests: boolean;
  canAdvanceDietRequest: boolean;
  canAssignDietician: boolean;
  canLogMeals: boolean;
  canManageGoals: boolean;
  canViewDraftGoals: boolean;
  canViewDraftReviews: boolean;
  canManageReviews: boolean;
  canViewAdminNotes: boolean;
  canCreateConcern: boolean;
  canResolveConcern: boolean;
  canCreateAlert: boolean;
  canResolveAlert: boolean;
  canUploadVideo: boolean;
  canViewClinicalIntake: boolean;
  canViewDocuments: boolean;
  canViewPrivateSessionNotes: boolean;
}

export type ProgressPeriodKey = '7d' | '30d' | '90d' | '180d' | 'all';

export interface SessionScorePoint {
  sessionId: string;
  date: string;
  shortDate: string;
  attention: number | null;
  communication: number | null;
  motor: number | null;
  behavior: number | null;
  overall: number | null;
  mood?: string;
}

export interface AssessmentDomainComparisonRow {
  key: string;
  title: string;
  type: DomainType;
  latestPct: number | null;
  previousPct: number | null;
  delta: number | null;
}

export interface AssessmentComparisonSummary {
  latest: AssessmentRecord | null;
  previous: AssessmentRecord | null;
  latestScore: number | null;
  previousScore: number | null;
  overallDelta: number | null;
  domainRows: AssessmentDomainComparisonRow[];
}

export interface ClinicalIntakeField {
  label: string;
  value: string;
}

export interface ClinicalIntakeSection {
  key: string;
  title: string;
  icon: IconName;
  fields: ClinicalIntakeField[];
}

const OBJECT_ID_RE = /^[a-f\d]{24}$/i;

export function isValidObjectId(id: string | null | undefined): boolean {
  return typeof id === 'string' && OBJECT_ID_RE.test(id.trim());
}

/**
 * Authoritative RBAC & tab matrix aligned line-by-line with FastAPI routers
 * (`children.py`, `plans.py`, `clinical.py`, `assessments.py`, `sessions.py`, `serializers.py`).
 */
export function getChildProfileCapabilities(role?: Role | string): ChildProfileCapabilities {
  if (!role || role === 'platform_admin') {
    return {
      canAccessChildProfile: false,
      tabs: [],
      canEditChildIntake: false,
      canOpenAdminReport: false,
      canScheduleSession: false,
      canCreateAssessment: false,
      canViewPendingHomeDraft: false,
      canManageHomePlan: false,
      canLogHomeTasks: false,
      canViewPendingDietDraft: false,
      canManageDietPlan: false,
      canRequestDietician: false,
      canViewDietRequests: false,
      canAdvanceDietRequest: false,
      canAssignDietician: false,
      canLogMeals: false,
      canManageGoals: false,
      canViewDraftGoals: false,
      canViewDraftReviews: false,
      canManageReviews: false,
      canViewAdminNotes: false,
      canCreateConcern: false,
      canResolveConcern: false,
      canCreateAlert: false,
      canResolveAlert: false,
      canUploadVideo: false,
      canViewClinicalIntake: false,
      canViewDocuments: false,
      canViewPrivateSessionNotes: false,
    };
  }

  const isParent = role === 'parent';
  const isTherapist = role === 'therapist';
  const isLeadTherapist = role === 'lead_therapist';
  const isCenterHead = role === 'center_head';
  const isDietician = role === 'dietician';
  const isPsychologist = role === 'clinical_psychologist';

  const tabsMap: Record<ChildTabId, ChildTabDefinition> = {
    overview: { id: 'overview', label: 'Overview', shortLabel: 'Overview', icon: 'user' },
    today: { id: 'today', label: 'Today', shortLabel: 'Today', icon: 'check-circle' },
    progress: { id: 'progress', label: 'Progress', shortLabel: 'Progress', icon: 'trending-up' },
    assessments: { id: 'assessments', label: 'Assessments', shortLabel: 'Assessments', icon: 'file-text' },
    sessions: { id: 'sessions', label: 'Sessions', shortLabel: 'Sessions', icon: 'calendar' },
    home_plan: { id: 'home_plan', label: 'Home Plan', shortLabel: 'Home Plan', icon: 'activity' },
    diet: { id: 'diet', label: 'Nutrition & Diet', shortLabel: 'Diet', icon: 'diet' },
    goals: { id: 'goals', label: 'Goals', shortLabel: 'Goals', icon: 'check' },
    observations_alerts: {
      id: 'observations_alerts',
      label: isParent ? 'Notes & Alerts' : 'Observations & Alerts',
      shortLabel: isParent ? 'Notes & Alerts' : 'Obs. & Alerts',
      icon: 'bell',
    },
    media: {
      id: 'media',
      label: isParent ? 'Videos' : 'Videos & Docs',
      shortLabel: isParent ? 'Videos' : 'Media',
      icon: 'video',
    },
  };

  let orderedTabIds: ChildTabId[];
  if (isParent) {
    orderedTabIds = [
      'overview',
      'today',
      'progress',
      'home_plan',
      'diet',
      'sessions',
      'assessments',
      'goals',
      'observations_alerts',
      'media',
    ];
  } else if (isDietician) {
    orderedTabIds = [
      'overview',
      'diet',
      'progress',
      'assessments',
      'sessions',
      'home_plan',
      'goals',
      'observations_alerts',
      'media',
    ];
  } else {
    orderedTabIds = [
      'overview',
      'progress',
      'assessments',
      'sessions',
      'home_plan',
      'diet',
      'goals',
      'observations_alerts',
      'media',
    ];
  }

  return {
    canAccessChildProfile: true,
    tabs: orderedTabIds.map((id) => tabsMap[id]),
    canEditChildIntake: isCenterHead,
    canOpenAdminReport: isCenterHead,
    canScheduleSession: isTherapist || isCenterHead,
    canCreateAssessment: isTherapist,
    canViewPendingHomeDraft: !isParent,
    canManageHomePlan: isTherapist || isLeadTherapist,
    canLogHomeTasks: isParent,
    canViewPendingDietDraft: !isParent,
    canManageDietPlan: isTherapist || isDietician,
    canRequestDietician: isTherapist || isCenterHead,
    canViewDietRequests: isTherapist || isCenterHead || isLeadTherapist || isDietician,
    canAdvanceDietRequest: isDietician || isCenterHead,
    canAssignDietician: isCenterHead,
    canLogMeals: isParent,
    canManageGoals: isTherapist || isLeadTherapist || isCenterHead,
    canViewDraftGoals: !isParent,
    canViewDraftReviews: !isParent,
    canManageReviews: isTherapist || isLeadTherapist || isCenterHead,
    canViewAdminNotes: !isParent,
    canCreateConcern: isParent || isTherapist || isPsychologist || isLeadTherapist || isCenterHead,
    canResolveConcern: isTherapist || isLeadTherapist || isCenterHead,
    canCreateAlert: isParent || isTherapist || isPsychologist,
    canResolveAlert: isTherapist || isLeadTherapist || isCenterHead,
    canUploadVideo: isParent || isTherapist || isPsychologist || isLeadTherapist || isCenterHead,
    canViewClinicalIntake: !isParent,
    canViewDocuments: !isParent,
    canViewPrivateSessionNotes: !isParent,
  };
}

export function formatDiagnosisList(diagnosis?: string[] | string): string[] {
  if (Array.isArray(diagnosis)) {
    return diagnosis.map((d) => String(d).trim()).filter(Boolean);
  }
  if (typeof diagnosis === 'string' && diagnosis.trim()) {
    return diagnosis
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);
  }
  return [];
}

export function formatTargetsList(targets?: string[] | string): string[] {
  if (Array.isArray(targets)) {
    return targets.map((t) => String(t).trim()).filter(Boolean);
  }
  if (typeof targets === 'string' && targets.trim()) {
    return targets
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);
  }
  return [];
}

export function getSeverityVisual(severity?: string): { label: string; tone: DashboardTone } {
  const clean = (severity || '').trim().toLowerCase();
  if (!clean) return { label: 'Support tier unset', tone: 'neutral' };
  if (clean.includes('mild')) return { label: 'Mild support', tone: 'teal' };
  if (clean.includes('moderate')) return { label: 'Moderate support', tone: 'amber' };
  if (clean.includes('severe')) return { label: 'High support', tone: 'red' };
  return { label: `${clean.charAt(0).toUpperCase()}${clean.slice(1)} support`, tone: 'blue' };
}

export function getRiskVisual(risk?: string): { label: string; status: string; tone: DashboardTone } {
  const clean = (risk || '').trim().toLowerCase();
  if (clean === 'green' || clean === 'low') {
    return { label: 'On Track (Green)', status: 'approved', tone: 'green' };
  }
  if (clean === 'amber' || clean === 'moderate') {
    return { label: 'Monitor (Amber)', status: 'warning', tone: 'amber' };
  }
  if (clean === 'red' || clean === 'high') {
    return { label: 'Support Priority (Red)', status: 'rejected', tone: 'red' };
  }
  return { label: risk ? risk.replace(/_/g, ' ') : 'Unclassified', status: 'inactive', tone: 'neutral' };
}

const SUNDAY_ZERO_DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'] as const;
const MONDAY_ZERO_DAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'] as const;

/**
 * Formats ChildTherapist recurring routine slots (`recurrence.py` uses Sunday=0..Saturday=6).
 */
export function formatWeeklySchedule(
  schedule?: TherapistRoutineSlot[] | null
): { modeLabel: string; daysLabel: string; timeRange: string }[] {
  if (!Array.isArray(schedule) || !schedule.length) return [];
  return schedule.map((slot) => {
    const modeLabel = slot.enrollment_mode === 'online' ? 'Online' : 'In-Centre';
    const rawDays = Array.isArray(slot.days) ? slot.days : [];
    const days = rawDays
      .map((d) => {
        if (typeof d === 'number' && Number.isInteger(d) && d >= 0 && d <= 6) {
          return SUNDAY_ZERO_DAYS[d] ?? String(d);
        }
        const num = Number(d);
        if (typeof d === 'string' && /^\d$/.test(d.trim()) && num >= 0 && num <= 6) {
          return SUNDAY_ZERO_DAYS[num] ?? d;
        }
        return String(d).trim().slice(0, 3);
      })
      .filter(Boolean);
    const daysLabel = days.length ? days.join(', ') : 'Schedule days unset';
    const from = slot.from_time ? slot.from_time.slice(0, 5) : '--:--';
    const to = slot.to_time ? slot.to_time.slice(0, 5) : '--:--';
    return { modeLabel, daysLabel, timeRange: `${from} – ${to}` };
  });
}

/**
 * Formats HomePlan / DietPlan item recurrence (`plan_schedule.py` uses Monday=0..Sunday=6 or weekday names).
 */
export function formatPlanRecurrence(
  frequency?: string,
  daysOfWeek?: (string | number)[] | null
): string {
  const freq = (frequency || 'daily').trim().toLowerCase();
  if (freq !== 'weekly') return 'Daily';
  const raw = Array.isArray(daysOfWeek) ? daysOfWeek : [];
  if (!raw.length) return 'Weekly (flexible days)';
  const labels = raw
    .map((d) => {
      if (typeof d === 'number' && Number.isInteger(d) && d >= 0 && d <= 6) {
        return MONDAY_ZERO_DAYS[d] ?? String(d);
      }
      const trimmed = String(d).trim();
      if (/^\d$/.test(trimmed)) {
        const idx = Number(trimmed);
        if (idx >= 0 && idx <= 6) return MONDAY_ZERO_DAYS[idx] ?? trimmed;
      }
      return trimmed.slice(0, 3).replace(/^./, (c) => c.toUpperCase());
    })
    .filter(Boolean);
  return labels.length ? `Weekly · ${labels.join(', ')}` : 'Weekly';
}

/**
 * Normalizes both string-based (`HomePlan`) and object-based (`DietPlan` `_validate_guidelines`) guideline items.
 */
export function normalizeGuidelineEntry(
  entry: unknown
): { category?: string; title?: string; description: string } | null {
  if (typeof entry === 'string') {
    const clean = entry.trim();
    return clean ? { description: clean } : null;
  }
  if (entry && typeof entry === 'object' && !Array.isArray(entry)) {
    const obj = entry as Record<string, unknown>;
    const title = typeof obj.title === 'string' ? obj.title.trim() : undefined;
    const desc = typeof obj.description === 'string' ? obj.description.trim() : '';
    const category = typeof obj.category === 'string' ? obj.category.trim() : undefined;
    if (!title && !desc) return null;
    return {
      ...(category ? { category } : {}),
      ...(title ? { title } : {}),
      description: desc || title || '',
    };
  }
  return null;
}

export function normalizeMealFood(food: unknown): { name: string; portion?: string; notes?: string } {
  if (typeof food === 'string') {
    return { name: food.trim() || 'Food item' };
  }
  if (food && typeof food === 'object' && !Array.isArray(food)) {
    const obj = food as Record<string, unknown>;
    const name = typeof obj.name === 'string' && obj.name.trim() ? obj.name.trim() : 'Food item';
    const portion = typeof obj.portion === 'string' && obj.portion.trim() ? obj.portion.trim() : undefined;
    const notes = typeof obj.notes === 'string' && obj.notes.trim() ? obj.notes.trim() : undefined;
    return { name, ...(portion ? { portion } : {}), ...(notes ? { notes } : {}) };
  }
  return { name: 'Food item' };
}

const MEAL_ORDER: Record<string, number> = {
  breakfast: 0,
  lunch: 1,
  snack: 2,
  dinner: 3,
};

export function sortMealsByTime(meals: Meal[] | null | undefined): Meal[] {
  return [...(meals ?? [])].sort((a, b) => {
    const ka = (a.meal_time || a.time_of_day || 'snack').toLowerCase();
    const kb = (b.meal_time || b.time_of_day || 'snack').toLowerCase();
    return (MEAL_ORDER[ka] ?? 9) - (MEAL_ORDER[kb] ?? 9);
  });
}

export function groupTasksByTimeOfDay(
  tasks: Task[] | null | undefined
): { timeOfDay: 'morning' | 'afternoon' | 'evening'; label: string; tasks: Task[] }[] {
  const buckets: Record<'morning' | 'afternoon' | 'evening', Task[]> = {
    morning: [],
    afternoon: [],
    evening: [],
  };
  for (const task of tasks ?? []) {
    const tod = (task.time_of_day || 'morning').trim().toLowerCase();
    if (tod === 'afternoon') buckets.afternoon.push(task);
    else if (tod === 'evening') buckets.evening.push(task);
    else buckets.morning.push(task);
  }
  const defs: { timeOfDay: 'morning' | 'afternoon' | 'evening'; label: string }[] = [
    { timeOfDay: 'morning', label: 'Morning Routine' },
    { timeOfDay: 'afternoon', label: 'Afternoon Practice' },
    { timeOfDay: 'evening', label: 'Evening Wind-down' },
  ];
  return defs
    .map((d) => ({ ...d, tasks: buckets[d.timeOfDay] }))
    .filter((group) => group.tasks.length > 0);
}

function toLocalYyyyMmDd(date: Date): string {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

export function getProgressPeriodRange(
  period: ProgressPeriodKey,
  now: Date = new Date()
): { from?: string; to?: string; label: string } {
  if (period === 'all') {
    return { label: 'All recorded history' };
  }
  const days = period === '7d' ? 7 : period === '90d' ? 90 : period === '180d' ? 180 : 30;
  const from = new Date(now.getTime());
  from.setDate(from.getDate() - days);
  return {
    from: toLocalYyyyMmDd(from),
    to: toLocalYyyyMmDd(now),
    label:
      period === '7d'
        ? 'Last 7 days'
        : period === '90d'
          ? 'Last 90 days'
          : period === '180d'
            ? 'Last 6 months'
            : 'Last 30 days',
  };
}

function finiteScore(raw: unknown): number | null {
  return typeof raw === 'number' && Number.isFinite(raw) ? raw : null;
}

/**
 * Extracts chronological clinical ratings across completed sessions.
 * Respects `role === 'parent'` privacy (`notes_published === true`).
 */
export function extractSessionScorePoints(
  sessions: Session[] | null | undefined,
  role?: Role | string
): SessionScorePoint[] {
  const isParent = role === 'parent';
  const eligible = (sessions ?? [])
    .filter((s) => {
      if (s.status !== 'completed' || !s.notes || typeof s.notes !== 'object') return false;
      if (isParent && s.notes_published !== true) return false;
      return true;
    })
    .sort((a, b) => {
      const ta = new Date(a.scheduled_at_utc || a.scheduled_at || a.date || 0).getTime();
      const tb = new Date(b.scheduled_at_utc || b.scheduled_at || b.date || 0).getTime();
      return ta - tb;
    });

  const points: SessionScorePoint[] = [];
  for (const s of eligible) {
    const n = (s.notes ?? {}) as Record<string, unknown>;
    const attention = finiteScore(n.attention_score);
    const communication = finiteScore(n.communication_score);
    const motor = finiteScore(n.motor_score);
    const behavior = finiteScore(n.behavior_score);
    const vals = [attention, communication, motor, behavior].filter((v): v is number => v !== null);
    if (!vals.length) continue;

    const overall = Math.round((vals.reduce((acc, v) => acc + v, 0) / vals.length) * 10) / 10;
    const rawDate = s.center_scheduled_at || s.scheduled_at_utc || s.scheduled_at || s.date;
    let shortDate = formatShortTimestamp(rawDate);
    if (s.center_scheduled_at && /^\d{4}-\d{2}-\d{2}/.test(s.center_scheduled_at)) {
      const m = Number(s.center_scheduled_at.slice(5, 7));
      const d = Number(s.center_scheduled_at.slice(8, 10));
      shortDate = `${d}/${m}`;
    }

    points.push({
      sessionId: recordId(s),
      date: sessionCentreDate(s),
      shortDate,
      attention,
      communication,
      motor,
      behavior,
      overall,
      mood: typeof n.mood === 'string' && n.mood.trim() ? n.mood.trim() : undefined,
    });
  }
  return points;
}

function readDomainPct(record: AssessmentRecord | null | undefined, key: string): number | null {
  if (!record) return null;
  const fromScores = record.domain_scores?.[key];
  if (typeof fromScores === 'number' && Number.isFinite(fromScores)) {
    return Math.round(fromScores);
  }
  const topLevel = (record as unknown as Record<string, unknown>)[key];
  if (typeof topLevel === 'number' && Number.isFinite(topLevel)) {
    return Math.round(topLevel);
  }
  return null;
}

export function summarizeAssessmentComparison(
  assessments: AssessmentRecord[] | null | undefined,
  parentProgress?: Record<string, unknown> | null
): AssessmentComparisonSummary {
  const completed = [...(assessments ?? [])]
    .filter((a) => a.is_complete !== false)
    .sort((a, b) => {
      const da = new Date(a.date || a.created_at || 0).getTime();
      const db = new Date(b.date || b.created_at || 0).getTime();
      return db - da;
    });

  let latest: AssessmentRecord | null = completed[0] ?? null;
  let previous: AssessmentRecord | null =
    completed.length > 1 ? completed[1] ?? null : latest?.previous ?? null;

  if (!latest && parentProgress && typeof parentProgress.latest === 'object' && parentProgress.latest) {
    latest = parentProgress.latest as AssessmentRecord;
  }
  if (!previous && parentProgress && typeof parentProgress.previous === 'object' && parentProgress.previous) {
    previous = parentProgress.previous as AssessmentRecord;
  }

  const latestScore =
    latest && typeof latest.overall_score_pct === 'number' && Number.isFinite(latest.overall_score_pct)
      ? Math.round(latest.overall_score_pct)
      : null;
  const previousScore =
    previous && typeof previous.overall_score_pct === 'number' && Number.isFinite(previous.overall_score_pct)
      ? Math.round(previous.overall_score_pct)
      : null;
  const overallDelta =
    latestScore !== null && previousScore !== null ? latestScore - previousScore : null;

  const domainRows: AssessmentDomainComparisonRow[] = ASSESSMENT_DOMAINS.map((domain) => {
    const latestPct = readDomainPct(latest, domain.key);
    const previousPct = readDomainPct(previous, domain.key);
    const delta = latestPct !== null && previousPct !== null ? latestPct - previousPct : null;
    return {
      key: domain.key,
      title: domain.title,
      type: domain.type,
      latestPct,
      previousPct,
      delta,
    };
  });

  return {
    latest,
    previous,
    latestScore,
    previousScore,
    overallDelta,
    domainRows,
  };
}

function humanizeSnake(val: unknown): string {
  if (typeof val === 'boolean') return val ? 'Yes' : 'No';
  if (Array.isArray(val)) return val.map(String).filter(Boolean).join(', ');
  if (val === null || val === undefined) return '';
  return String(val).replace(/_/g, ' ').trim();
}

function extractFields(
  source: Record<string, unknown> | undefined,
  defs: { key: string; label: string }[]
): ClinicalIntakeField[] {
  if (!source || typeof source !== 'object' || Array.isArray(source)) return [];
  const fields: ClinicalIntakeField[] = [];
  for (const def of defs) {
    const raw = source[def.key];
    if (raw === undefined || raw === null || raw === '') continue;
    const formatted =
      Array.isArray(raw) ? raw.map(String).filter(Boolean).join(', ') : humanizeSnake(raw);
    if (!formatted) continue;
    fields.push({ label: def.label, value: formatted });
  }
  return fields;
}

/**
 * Formats protected intake baseline sections (`PARENT_CHILD_FIELDS` excludes these server-side;
 * returns empty array for `parent` as UI defense-in-depth).
 */
export function summarizeClinicalIntake(child: Child | null | undefined, role?: Role | string): ClinicalIntakeSection[] {
  if (!child || role === 'parent' || role === 'platform_admin') return [];

  const all: ClinicalIntakeSection[] = [];

  const nutritionFields = extractFields(child.nutrition_profile, [
    { key: 'picky_eating', label: 'Selective / picky eating' },
    { key: 'diet_type', label: 'Diet preference' },
    { key: 'allergies', label: 'Food allergies' },
    { key: 'textures_avoided', label: 'Textures avoided' },
    { key: 'gi_issues', label: 'GI / feeding notes' },
    { key: 'supplements', label: 'Current supplements' },
    { key: 'notes', label: 'Nutrition baseline notes' },
  ]);
  if (nutritionFields.length) {
    all.push({
      key: 'nutrition_profile',
      title: 'Nutrition & Feeding Profile',
      icon: 'diet',
      fields: nutritionFields,
    });
  }

  const emergencyFields = extractFields(child.emergency_contact, [
    { key: 'name', label: 'Emergency contact' },
    { key: 'relation', label: 'Relationship' },
    { key: 'phone', label: 'Phone number' },
  ]);
  if (emergencyFields.length) {
    all.push({
      key: 'emergency_contact',
      title: 'Emergency Contact',
      icon: 'phone',
      fields: emergencyFields,
    });
  }

  const medicalFields = extractFields(child.medical, [
    { key: 'birth_history', label: 'Birth history' },
    { key: 'milestones_delay', label: 'Developmental delay noted' },
    { key: 'hearing_issues', label: 'Hearing concerns' },
    { key: 'vision_issues', label: 'Vision concerns' },
    { key: 'current_medications', label: 'Current medications' },
    { key: 'allergies', label: 'Medical allergies' },
  ]);
  if (medicalFields.length) {
    all.push({
      key: 'medical',
      title: 'Medical & Developmental History',
      icon: 'heart',
      fields: medicalFields,
    });
  }

  const baselineFields = extractFields(child.functional_baseline, [
    { key: 'communication_level', label: 'Communication level' },
    { key: 'attention_span_mins', label: 'Attention span (mins)' },
    { key: 'social_interaction', label: 'Social interaction' },
    { key: 'motor_skills', label: 'Motor baseline' },
    { key: 'behavior_pattern', label: 'Behavior pattern' },
  ]);
  if (baselineFields.length) {
    all.push({
      key: 'functional_baseline',
      title: 'Functional Baseline',
      icon: 'activity',
      fields: baselineFields,
    });
  }

  const homeFields = extractFields(child.home_context, [
    { key: 'primary_caregiver', label: 'Primary caregiver' },
    { key: 'parent_involvement', label: 'Caregiver involvement' },
    { key: 'play_type', label: 'Preferred play style' },
    { key: 'screen_time_hours', label: 'Daily screen time (hrs)' },
  ]);
  if (homeFields.length) {
    all.push({
      key: 'home_context',
      title: 'Home Context',
      icon: 'home',
      fields: homeFields,
    });
  }

  const prevTherapyFields = extractFields(child.previous_therapy, [
    { key: 'had_therapy', label: 'Prior therapy received' },
    { key: 'types', label: 'Prior disciplines' },
    { key: 'duration_months', label: 'Duration (months)' },
    { key: 'progress_noted', label: 'Prior progress summary' },
  ]);
  if (prevTherapyFields.length) {
    all.push({
      key: 'previous_therapy',
      title: 'Previous Therapy History',
      icon: 'clock',
      fields: prevTherapyFields,
    });
  }

  const consentFields = extractFields(child.consent_record, [
    { key: 'confirmed', label: 'Guardian consent recorded' },
    { key: 'given_by', label: 'Authorized by' },
    { key: 'allow_external_ai', label: 'External AI consent' },
    { key: 'external_ai_providers', label: 'Permitted AI providers' },
  ]);
  if (consentFields.length) {
    all.push({
      key: 'consent_record',
      title: 'Consent & Governance Record',
      icon: 'shield',
      fields: consentFields,
    });
  }

  if (role === 'dietician') {
    const nutrition = all.filter((s) => s.key === 'nutrition_profile');
    const rest = all.filter((s) => s.key !== 'nutrition_profile');
    return [...nutrition, ...rest];
  }

  return all;
}

export function partitionChildSessions(sessions: Session[] | null | undefined): {
  all: Session[];
  upcoming: Session[];
  completed: Session[];
  cancelled: Session[];
} {
  const rows = [...(sessions ?? [])];
  const ts = (s: Session) =>
    new Date(s.scheduled_at_utc || s.scheduled_at || s.date || 0).getTime() || 0;

  const upcoming = rows
    .filter((s) => (s.status || 'scheduled').toLowerCase() === 'scheduled')
    .sort((a, b) => ts(a) - ts(b));
  const completed = rows
    .filter((s) => (s.status || '').toLowerCase() === 'completed')
    .sort((a, b) => ts(b) - ts(a));
  const cancelled = rows
    .filter((s) => {
      const st = (s.status || '').toLowerCase();
      return st === 'cancelled' || st === 'no_show' || st === 'missed';
    })
    .sort((a, b) => ts(b) - ts(a));
  const all = rows.sort((a, b) => ts(b) - ts(a));

  return { all, upcoming, completed, cancelled };
}

export function summarizeChildOverview(params: {
  sessions?: Session[] | null;
  goals?: GoalItem[] | null;
  reviews?: ClinicalReview[] | null;
  concerns?: Concern[] | null;
  alerts?: AlertItem[] | null;
  assessments?: AssessmentRecord[] | null;
  role?: Role | string;
}) {
  const { upcoming, completed } = partitionChildSessions(params.sessions);
  const openAlerts = (params.alerts ?? []).filter(
    (a) => a.status === 'open' || a.status === 'seen' || a.status === 'in_progress'
  );
  const openConcerns = (params.concerns ?? []).filter(
    (c) => c.status === 'open' || c.status === 'in_progress'
  );
  const activeGoals = (params.goals ?? []).filter(
    (g) => g.status === 'active' || g.status === 'accepted' || g.status === 'proposed'
  );

  const visibleReviews = (params.reviews ?? []).filter((r) =>
    params.role === 'parent' ? r.status === 'published' : true
  );
  const latestReview = visibleReviews[0] ?? null;
  const safeLatestReview: ClinicalReview | null = latestReview
    ? params.role === 'parent'
      ? { ...latestReview, admin_notes: undefined }
      : latestReview
    : null;

  const latestAssessment = (params.assessments ?? [])[0] ?? null;

  return {
    nextSession: upcoming[0] ?? null,
    upcomingCount: upcoming.length,
    completedSessionsCount: completed.length,
    openAlertsCount: openAlerts.length,
    openConcernsCount: openConcerns.length,
    activeGoalsCount: activeGoals.length,
    latestReview: safeLatestReview,
    latestAssessment,
  };
}
