/**
 * Pure TypeScript clinical workflow rules, validation helpers, RBAC matrices, and
 * centre-timezone schedule formatters for Step 06 (Sessions, Calendar, Documentation,
 * Observations, Concerns, Reviews, and Parent Alerts).
 *
 * Contains zero React/React Native runtime imports so all logic can be executed
 * directly in Node contract tests via `npm run test:contracts`.
 */
import type { SessionNoteFields } from '../../api/workflows';
import type {
  CalendarBookingPreview,
  Child,
  Session,
  SessionFeedback,
} from '../../data/domain';
import type { IconName } from '../iconNames';

export type WorkflowTone = 'blue' | 'green' | 'teal' | 'red' | 'amber' | 'neutral' | 'purple';

export interface ClinicalWorkflowCapabilities {
  canScheduleSession: boolean;
  canOverrideAvailability: boolean;
  canViewWorkspaceGoogleSync: boolean;
  canRetrySessionCalendar: boolean;
  canRestoreSessionCalendar: boolean;
  canEditScheduledSession: boolean;
  canDocumentSessionNotes: boolean;
  canRecordOutcome: boolean;
  canManageFollowUp: boolean;
  canRecordManualAttendance: boolean;
  canRequestSessionChange: boolean;
  canDecideChangeRequest: boolean;
  canSubmitSessionFeedback: boolean;
  canReplySessionFeedback: boolean;
  canCreateConcern: boolean;
  canResolveConcern: boolean;
  canCreateAlert: boolean;
  canTriageAlert: boolean;
}

/**
 * Exact FastAPI RBAC alignment for sessions, calendar sync, feedback, concerns, and alerts.
 */
export function getClinicalWorkflowCapabilities(role?: string): ClinicalWorkflowCapabilities {
  const r = role ?? '';
  const isStaff = r === 'therapist' || r === 'lead_therapist' || r === 'center_head';
  const isScheduler = r === 'therapist' || r === 'center_head';

  return {
    canScheduleSession: isScheduler,
    canOverrideAvailability: r === 'center_head',
    canViewWorkspaceGoogleSync: r === 'center_head',
    canRetrySessionCalendar: isScheduler,
    canRestoreSessionCalendar: r === 'center_head',
    canEditScheduledSession: isScheduler,
    canDocumentSessionNotes: isStaff,
    canRecordOutcome: isStaff,
    canManageFollowUp: isStaff,
    canRecordManualAttendance: isStaff,
    canRequestSessionChange: r === 'parent',
    canDecideChangeRequest: isStaff,
    canSubmitSessionFeedback: r === 'parent',
    canReplySessionFeedback: isStaff,
    canCreateConcern:
      r === 'parent' ||
      r === 'therapist' ||
      r === 'clinical_psychologist' ||
      r === 'lead_therapist' ||
      r === 'center_head',
    canResolveConcern: isStaff,
    canCreateAlert: r === 'parent' || r === 'therapist' || r === 'clinical_psychologist',
    canTriageAlert: isStaff,
  };
}

export const THERAPY_TYPE_OPTIONS = [
  { value: 'speech', label: 'Speech Therapy' },
  { value: 'ot', label: 'Occupational Therapy (OT)' },
  { value: 'behavior', label: 'Behavioral Therapy' },
  { value: 'special_ed', label: 'Special Education' },
  { value: 'physical', label: 'Physical Therapy' },
  { value: 'social_skills', label: 'Social Skills' },
  { value: 'sensory_integration', label: 'Sensory Integration' },
  { value: 'aba', label: 'ABA Therapy' },
] as const;

export const DURATION_PRESETS = [15, 30, 45, 60, 90] as const;

export const TIME_SLOT_SUGGESTIONS = [
  '09:00',
  '09:30',
  '10:00',
  '10:30',
  '11:00',
  '11:30',
  '12:00',
  '14:00',
  '14:30',
  '15:00',
  '15:30',
  '16:00',
  '16:30',
  '17:00',
] as const;

const WEEKDAYS_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'] as const;
const MONTHS_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'] as const;

export function isValidIsoDateKey(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const [y, m, d] = value.split('-').map(Number);
  if (!y || !m || !d) return false;
  const dt = new Date(Date.UTC(y, m - 1, d));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === m - 1 && dt.getUTCDate() === d;
}

export function isValidTimeHHMM(value: string): boolean {
  return /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(value.trim());
}

export function isValidCentreDateTime(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(value.trim())) return false;
  const [datePart, timePart] = value.trim().split('T');
  return Boolean(datePart && timePart && isValidIsoDateKey(datePart) && isValidTimeHHMM(timePart));
}

export function parseDateKeyUTC(key: string): Date {
  if (!isValidIsoDateKey(key)) {
    const now = new Date();
    return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  }
  const [y, m, d] = key.split('-').map(Number);
  return new Date(Date.UTC(y!, m! - 1, d!));
}

export function formatUtcDateKey(date: Date): string {
  const y = date.getUTCFullYear();
  const m = String(date.getUTCMonth() + 1).padStart(2, '0');
  const d = String(date.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export function shiftDateKey(key: string, deltaDays: number): string {
  const dt = parseDateKeyUTC(key);
  dt.setUTCDate(dt.getUTCDate() + deltaDays);
  return formatUtcDateKey(dt);
}

export function formatDateKeyHeader(key: string): string {
  if (!isValidIsoDateKey(key)) return key;
  const dt = parseDateKeyUTC(key);
  const weekday = WEEKDAYS_SHORT[dt.getUTCDay()];
  const month = MONTHS_SHORT[dt.getUTCMonth()];
  return `${weekday}, ${month} ${dt.getUTCDate()}`;
}

export function formatMonthYearFromKey(key: string): string {
  const dt = parseDateKeyUTC(key);
  return `${MONTHS_SHORT[dt.getUTCMonth()]} ${dt.getUTCFullYear()}`;
}

export interface CalendarWeekDayItem {
  key: string;
  dayName: string;
  dayNum: number;
  monthLabel: string;
  isToday: boolean;
  isSelected: boolean;
}

/**
 * Builds the Sunday-Saturday strip around `selectedDateKey` using pure UTC date math
 * anchored against server `centerTodayKey` (never handset clock drift).
 */
export function buildWeekDaysStrip(
  selectedDateKey: string,
  centerTodayKey: string
): CalendarWeekDayItem[] {
  const selected = parseDateKeyUTC(selectedDateKey);
  const start = new Date(selected.getTime());
  start.setUTCDate(start.getUTCDate() - start.getUTCDay());

  return Array.from({ length: 7 }, (_, i) => {
    const day = new Date(start.getTime());
    day.setUTCDate(day.getUTCDate() + i);
    const key = formatUtcDateKey(day);
    return {
      key,
      dayName: WEEKDAYS_SHORT[day.getUTCDay()] ?? '',
      dayNum: day.getUTCDate(),
      monthLabel: MONTHS_SHORT[day.getUTCMonth()] ?? '',
      isToday: key === centerTodayKey,
      isSelected: key === selectedDateKey,
    };
  });
}

export function extractCentreDateKey(session: Session): string {
  const local = session.center_scheduled_at || '';
  if (/^\d{4}-\d{2}-\d{2}/.test(local)) {
    return local.slice(0, 10);
  }
  const fallback = session.scheduled_at_utc || session.scheduled_at || session.date || '';
  if (/^\d{4}-\d{2}-\d{2}/.test(fallback)) {
    return fallback.slice(0, 10);
  }
  return '';
}

export function extractCentreLocalDateTime(session: Session): string {
  const local = session.center_scheduled_at || '';
  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(local)) {
    return local.slice(0, 16);
  }
  return '';
}

export function sortSessionsChronological(sessions: Session[]): Session[] {
  return [...sessions].sort((a, b) => {
    const ka = a.center_scheduled_at || a.scheduled_at_utc || a.scheduled_at || '';
    const kb = b.center_scheduled_at || b.scheduled_at_utc || b.scheduled_at || '';
    return ka.localeCompare(kb);
  });
}

export function hasSubmittedNotes(session: Session): boolean {
  if (!session.notes || typeof session.notes !== 'object') return false;
  const n = session.notes as Record<string, unknown>;
  if (typeof n.submitted_at === 'string' && n.submitted_at.trim().length > 0) {
    return true;
  }
  return Object.keys(n).some((k) => {
    const val = n[k];
    if (typeof val === 'string') return val.trim().length > 0;
    if (typeof val === 'number') return true;
    if (Array.isArray(val)) return val.length > 0;
    return false;
  });
}

/**
 * Compares server-supplied centre wall end time against `center_now` cleanly without browser/handset TZ distortion.
 */
export function hasSessionEnded(session: Session, centerNowIso?: string): boolean {
  const endWall = session.center_end_at?.slice(0, 16);
  const nowWall = centerNowIso?.slice(0, 16);
  if (endWall && nowWall && /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(endWall) && /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(nowWall)) {
    return nowWall >= endWall;
  }
  const endIso = session.scheduled_at_utc || session.scheduled_at;
  if (endIso) {
    const startMs = Date.parse(endIso);
    if (!Number.isNaN(startMs)) {
      const durationMs = (session.duration_min ?? 45) * 60 * 1000;
      return Date.now() >= startMs + durationMs;
    }
  }
  return false;
}

export function isSessionPendingDocumentation(session: Session, centerNowIso?: string): boolean {
  const status = (session.status || '').toLowerCase();
  if (status === 'cancelled' || status === 'no_show') return false;
  if (hasSubmittedNotes(session)) return false;
  if (status === 'completed') return true;
  if (status === 'scheduled') {
    return hasSessionEnded(session, centerNowIso);
  }
  return false;
}

export interface SessionCategorySummary {
  all: number;
  upcoming: number;
  pendingDocs: number;
  completed: number;
  missedOrCancelled: number;
}

export function summarizeSessionCategories(
  sessions: Session[],
  centerNowIso?: string
): SessionCategorySummary {
  let upcoming = 0;
  let pendingDocs = 0;
  let completed = 0;
  let missedOrCancelled = 0;

  for (const s of sessions) {
    const st = (s.status || '').toLowerCase();
    if (st === 'cancelled' || st === 'no_show') {
      missedOrCancelled += 1;
    } else if (st === 'completed') {
      completed += 1;
    } else if (st === 'scheduled') {
      upcoming += 1;
    }
    if (isSessionPendingDocumentation(s, centerNowIso)) {
      pendingDocs += 1;
    }
  }

  return {
    all: sessions.length,
    upcoming,
    pendingDocs,
    completed,
    missedOrCancelled,
  };
}

export function buildBookingPreviewMessage(preview: CalendarBookingPreview | null): string {
  if (!preview) return 'Select child, clinician, and delivery mode to preview Google Calendar delivery.';
  if (preview.mode === 'offline' && !preview.will_export) {
    return preview.google_connected
      ? 'In-centre session stays on the NaiviSense schedule (offline Google export is disabled in centre settings).'
      : 'In-centre session is managed locally in NaiviSense.';
  }
  if (!preview.google_connected) {
    return 'Online booking succeeds on NaiviSense. Connect Google Calendar in Calendar -> Google Sync to generate Meet links automatically.';
  }
  if (preview.will_export) {
    const recipientText = preview.recipients.length > 0
      ? `Calendar invite queued for ${preview.recipients.join(', ')}.`
      : 'Synced to centre Google Calendar.';
    return `Google Meet link will be generated automatically. ${recipientText}`;
  }
  return 'Managed by the NaiviSense schedule.';
}

/** Resolves therapist reply preferring backend canonical `reply`, falling back to `therapist_reply`. */
export function resolveFeedbackReplyText(fb: SessionFeedback | Record<string, unknown> | null | undefined): string | null {
  if (!fb) return null;
  const r = (fb as SessionFeedback).reply;
  if (typeof r === 'string' && r.trim()) return r.trim();
  const legacy = (fb as SessionFeedback).therapist_reply;
  if (typeof legacy === 'string' && legacy.trim()) return legacy.trim();
  return null;
}

export function isFeedbackNeedsFollowUp(fb: SessionFeedback | Record<string, unknown> | null | undefined): boolean {
  if (!fb) return false;
  const row = fb as SessionFeedback;
  if (typeof row.needs_follow_up === 'boolean') return row.needs_follow_up;
  const replyText = resolveFeedbackReplyText(row);
  return typeof row.rating === 'number' && row.rating <= 2 && !replyText;
}

export interface AlertCategoryMeta {
  key: string;
  label: string;
  icon: IconName;
  defaultSeverity: 'low' | 'medium' | 'high' | 'critical';
  guidance: string;
}

/** 8 structured parent & clinician alert categories harmonized with Flutter AlertTypeGrid & FastAPI AlertWrite. */
export const ALERT_CATEGORIES: readonly AlertCategoryMeta[] = [
  {
    key: 'fever',
    label: 'Fever',
    icon: 'activity',
    defaultSeverity: 'high',
    guidance: 'Sudden temperature elevation or signs of acute illness before/after therapy.',
  },
  {
    key: 'regression',
    label: 'Regression',
    icon: 'trending-up',
    defaultSeverity: 'medium',
    guidance: 'Noticeable setback in speech, motor coordination, toileting, or daily routines.',
  },
  {
    key: 'aggression',
    label: 'Aggression',
    icon: 'alert-triangle',
    defaultSeverity: 'high',
    guidance: 'Hitting, biting, self-injury, or severe behavioral escalation.',
  },
  {
    key: 'seizure',
    label: 'Seizure',
    icon: 'alert-circle',
    defaultSeverity: 'critical',
    guidance: 'Observed seizure episode or sudden unresponsiveness. Seek immediate medical care if active.',
  },
  {
    key: 'sleep_issue',
    label: 'Sleep Problems',
    icon: 'clock',
    defaultSeverity: 'medium',
    guidance: 'Severe insomnia, night waking, or distress affecting daytime focus and energy.',
  },
  {
    key: 'injury',
    label: 'Injury',
    icon: 'shield',
    defaultSeverity: 'high',
    guidance: 'Fall, bump, or physical injury the care team should account for during sessions.',
  },
  {
    key: 'emotional_stress',
    label: 'Emotional Stress',
    icon: 'heart',
    defaultSeverity: 'medium',
    guidance: 'Prolonged crying, panic, sensory overload, or sudden emotional withdrawal.',
  },
  {
    key: 'other',
    label: 'Other Alert',
    icon: 'bell',
    defaultSeverity: 'medium',
    guidance: 'Any other time-sensitive care or safety update for the clinical team.',
  },
] as const;

export const ALERT_SEVERITIES: readonly { value: 'low' | 'medium' | 'high' | 'critical'; label: string; tone: WorkflowTone }[] = [
  { value: 'low', label: 'Low', tone: 'teal' },
  { value: 'medium', label: 'Medium', tone: 'amber' },
  { value: 'high', label: 'High', tone: 'red' },
  { value: 'critical', label: 'Critical', tone: 'red' },
] as const;

export const ALERT_PRIORITIES: readonly { value: 'low' | 'normal' | 'high' | 'urgent'; label: string; tone: WorkflowTone }[] = [
  { value: 'low', label: 'Low', tone: 'neutral' },
  { value: 'normal', label: 'Normal', tone: 'blue' },
  { value: 'high', label: 'High', tone: 'amber' },
  { value: 'urgent', label: 'Urgent', tone: 'red' },
] as const;

export function validateAlertInput(input: {
  type: string;
  severity: string;
  priority: string;
  description: string;
}): string | null {
  if (!input.type.trim() || input.type.trim().length > 40) {
    return 'Select an alert category.';
  }
  if (!['low', 'medium', 'high', 'critical'].includes(input.severity)) {
    return 'Select a valid severity level.';
  }
  if (!['low', 'normal', 'high', 'urgent'].includes(input.priority)) {
    return 'Select a valid response priority.';
  }
  const trimmed = input.description.trim();
  if (trimmed.length < 10) {
    return 'Enter at least 10 characters so the clinical team has clear context.';
  }
  if (trimmed.length > 5000) {
    return 'Description must be 5,000 characters or fewer.';
  }
  return null;
}

export interface ConcernCategoryMeta {
  key: string;
  label: string;
  tone: WorkflowTone;
}

export const CONCERN_CATEGORIES: readonly ConcernCategoryMeta[] = [
  { key: 'behavior', label: 'Behavior', tone: 'amber' },
  { key: 'sensory', label: 'Sensory', tone: 'purple' },
  { key: 'health', label: 'Health', tone: 'red' },
  { key: 'regression', label: 'Regression', tone: 'amber' },
  { key: 'tantrum', label: 'Tantrum', tone: 'red' },
  { key: 'activity', label: 'Activity', tone: 'teal' },
  { key: 'other', label: 'Other', tone: 'neutral' },
] as const;

export function findConcernCategoryMeta(key: string): ConcernCategoryMeta {
  return (
    CONCERN_CATEGORIES.find((c) => c.key === key) ?? {
      key,
      label: key ? key.replace(/_/g, ' ') : 'Concern',
      tone: 'neutral',
    }
  );
}

export function findAlertCategoryMeta(key: string): AlertCategoryMeta {
  return (
    ALERT_CATEGORIES.find((a) => a.key === key) ?? {
      key,
      label: key ? key.replace(/_/g, ' ') : 'Care Alert',
      icon: 'bell',
      defaultSeverity: 'medium',
      guidance: 'Urgent care or safety note.',
    }
  );
}

export const MOOD_OPTIONS = ['Happy', 'Calm', 'Engaged', 'Neutral', 'Frustrated', 'Upset'] as const;

export const STANDARD_SESSION_ACTIVITIES = [
  'Sensory Processing',
  'Fine Motor Grasp',
  'Gross Motor Obstacle',
  'Receptive Language',
  'Turn Taking & Sharing',
  'Speech Articulation',
  'Visual Tracking',
  'Self-Regulation Break',
  'Symbolic Play',
  'Focus & Attention Task',
] as const;

export const SESSION_SCORE_FIELDS = [
  { key: 'attention_score', label: 'Attention' },
  { key: 'communication_score', label: 'Communication' },
  { key: 'motor_score', label: 'Motor Skills' },
  { key: 'behavior_score', label: 'Behavior' },
] as const;

export function parseOptionalScore(raw: string): number | null {
  const trimmed = raw.trim();
  if (!trimmed) return null;
  const n = Number(trimmed);
  if (!Number.isInteger(n) || n < 0 || n > 10) {
    throw new Error('Milestone scores must be whole numbers between 0 and 10.');
  }
  return n;
}

export function validateAllSessionScores(scores: Record<string, string>): string | null {
  for (const field of SESSION_SCORE_FIELDS) {
    const raw = (scores[field.key] ?? '').trim();
    if (!raw) continue;
    const n = Number(raw);
    if (!Number.isInteger(n) || n < 0 || n > 10) {
      return `${field.label} score must be an integer from 0 to 10.`;
    }
  }
  return null;
}

export function countDocumentedNoteSections(
  fields: SessionNoteFields,
  scores: Record<string, string>,
  activities: string[]
): { populated: number; total: number } {
  const hasMood = Boolean(fields.mood?.trim());
  const hasScores = SESSION_SCORE_FIELDS.some((s) => Boolean((scores[s.key] ?? '').trim()));
  const hasActivities = activities.length > 0;
  const hasGuidance = Boolean(
    fields.observations?.trim() || fields.what_worked?.trim() || fields.homework?.trim()
  );
  const hasInternal = Boolean(
    fields.tantrums_observed?.trim() ||
      fields.resolution_notes?.trim() ||
      fields.what_didnt_work?.trim() ||
      fields.progress_log?.trim() ||
      fields.notes?.trim()
  );

  const flags = [hasMood, hasScores, hasActivities, hasGuidance, hasInternal];
  return {
    populated: flags.filter(Boolean).length,
    total: flags.length,
  };
}

/** Extracts display therapy assignments for a child, helpful on booking & session forms. */
export function resolveChildAssignedTherapies(child: Child | undefined): {
  therapistId: string;
  therapistName: string;
  therapyType: string;
}[] {
  if (!child || !Array.isArray(child.therapists)) return [];
  return child.therapists.map((t) => ({
    therapistId:
      typeof t.therapist_id === 'string'
        ? t.therapist_id
        : String(t.therapist_id?._id ?? ''),
    therapistName:
      t.therapist_name ||
      (typeof t.therapist_id === 'object' ? t.therapist_id?.name : '') ||
      'Assigned clinician',
    therapyType: t.therapy_type,
  }));
}
