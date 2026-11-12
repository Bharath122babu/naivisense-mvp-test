/**
 * Pure TypeScript Analytics, Assessment Comparison, Timeline, Draft Validation,
 * and Clinical Report View-Model Logic for NaiviSense Step 07.
 *
 * Strictly zero React/React Native runtime imports so all math, scale boundaries,
 * role privacy redactions, compatibility warnings, and draft validators are verified
 * directly via `npm run test:contracts`.
 */
import { ASSESSMENT_DOMAINS } from '../../data/assessmentCatalog';
import type { AssessmentAnswer, AssessmentAnswers, AssessmentType } from '../../api/assessmentAuthoring';
import type { WeeklyProgress } from '../../api/progressReports';
import {
  recordId,
  sessionCentreDate,
  type AssessmentRecord,
  type Child,
  type ClinicalReview,
  type GoalItem,
  type Role,
  type Session,
} from '../../data/domain';
import type { IconName } from '../iconNames';
import { formatShortTimestamp, type DashboardTone } from '../dashboards/helpers';
import type { ProgressPeriodKey } from '../child/helpers';

export type DomainCatalogEntry = (typeof ASSESSMENT_DOMAINS)[number];
export type DomainType = DomainCatalogEntry['type'];

export type AssessmentCadenceFilter = 'all' | AssessmentType;
export type TimelineCategory = 'all' | 'assessment' | 'session' | 'goal' | 'review';

export const CLINICAL_SCALE_GUIDE = {
  assessmentTitle: '15-Domain Developmental Assessment (0–100%)',
  assessmentDetail:
    'Calculated on the server as a normalized item-score percentage across evaluated items only. Skipped domains remain unmeasured and are never counted as 0%.',
  proxyDqNote:
    'Developmental Quotient (DQ) on this screen is a normalized item-score proxy derived from the evaluated domains—not an independent standardized developmental-age quotient.',
  sessionTitle: 'Therapy Session Ratings (0–10 Scale)',
  sessionDetail:
    'Session attention, communication, motor, and behavior ratings use a 0–10 clinician rating scale and should not be merged onto the 0–100% assessment axis.',
  adherenceTitle: 'Adherence & Attendance (%)',
  adherenceDetail:
    'Home/diet adherence reflects verified recorded logs; session attendance reflects completed vs scheduled visits in the selected reporting window.',
} as const;

export const DOMAIN_SCORING_EXPLANATIONS: Record<
  DomainType,
  { badge: string; scaleLabel: string; explanation: string; higherMeaning: string }
> = {
  standard: {
    badge: 'Standard 0–3',
    scaleLabel: '0 (Not present) · 1 (Emerging) · 2 (Partial) · 3 (Independent)',
    explanation: 'Server computes round(sum(item scores) / (evaluated items × 3) × 100).',
    higherMeaning: 'Higher percentages reflect greater observed skill independence.',
  },
  behavioral: {
    badge: 'Behavioral Regulation',
    scaleLabel: 'Not observed (3/3) · Intensity 0–2 (1/3) · Intensity 3–5 (0/3)',
    explanation:
      'Lower behavioral intensity yields a higher normalized score so rising percentages consistently represent clinical improvement.',
    higherMeaning: 'Higher percentages indicate fewer or lower-intensity challenging behaviors.',
  },
  sensory: {
    badge: 'Sensory Profile',
    scaleLabel: 'Typical (3/3) · Mild sev 0–2 (2/3) · Moderate sev 3–4 (1/3) · High sev 5 (0/3)',
    explanation:
      'Lower sensory reactivity severity yields a higher normalized score, aligning directionally with standard functional domains.',
    higherMeaning: 'Higher percentages indicate milder sensory reactivity or typical regulation.',
  },
};

export interface AssessmentTrajectoryPoint {
  assessmentId: string;
  dateIso: string;
  shortDate: string;
  type: AssessmentType | string;
  typeLabel: string;
  scorePct: number;
  measuredCount: number;
  riskLevel: string;
}

export interface AssessmentTrajectorySummary {
  completedCount: number;
  incompleteCount: number;
  filteredCount: number;
  points: AssessmentTrajectoryPoint[];
  hasMixedTypes: boolean;
  hasVaryingDomainCoverage: boolean;
  compatibilityNote: string | null;
}

export interface DomainHistoryPoint {
  assessmentId: string;
  dateIso: string;
  shortDate: string;
  typeLabel: string;
  scorePct: number;
}

export interface DomainItemDetailRow {
  itemKey: string;
  label: string;
  summary: string;
  detail?: string;
  tone: DashboardTone;
}

export interface MonthlyProgressBucket {
  monthKey: string;
  monthLabel: string;
  totalSessions: number;
  completedSessions: number;
  attendancePct: number | null;
  avgOverall: number | null;
  avgAttention: number | null;
  avgCommunication: number | null;
  avgMotor: number | null;
  avgBehavior: number | null;
  ratedWeekCount: number;
  assessmentCount: number;
  latestAssessmentScorePct: number | null;
}

export interface TimelineEntry {
  id: string;
  category: Exclude<TimelineCategory, 'all'>;
  timestampIso: string;
  timestampMs: number;
  dateLabel: string;
  title: string;
  subtitle: string;
  detail?: string;
  badgeText?: string;
  tone: DashboardTone;
  icon: IconName;
  targetRoute?: { pathname: '/(app)/session/[id]' | '/(app)/assessment/[id]'; id: string };
}

function isObjectRecord(value: unknown): value is Record<string, unknown> {
  return Boolean(value) && typeof value === 'object' && !Array.isArray(value);
}

function toShortDate(iso: string | undefined): string {
  if (!iso) return 'Recorded';
  const parsed = new Date(iso);
  if (Number.isNaN(parsed.getTime())) return String(iso).slice(0, 10);
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return `${parsed.getDate()} ${months[parsed.getMonth()] ?? ''}`.trim();
}

export function formatAssessmentTypeLabel(rawType?: string | null): string {
  const clean = (rawType || 'assessment').trim().toLowerCase();
  if (clean === 'initial') return 'Initial Evaluation';
  if (clean === 'monthly') return 'Monthly Review';
  if (clean === 'quarterly') return 'Quarterly Evaluation';
  return clean.replace(/_/g, ' ').replace(/\b\w/g, (c) => c.toUpperCase());
}

export function getAssessmentDomainMeta(domainKey: string): DomainCatalogEntry | undefined {
  return ASSESSMENT_DOMAINS.find((d) => d.key === domainKey);
}

export function readAssessmentDomainScore(
  record: AssessmentRecord | null | undefined,
  domainKey: string
): number | null {
  if (!record) return null;
  const fromScores = record.domain_scores?.[domainKey];
  if (typeof fromScores === 'number' && Number.isFinite(fromScores) && fromScores >= 0 && fromScores <= 100) {
    return Math.round(fromScores);
  }
  const direct = (record as Record<string, unknown>)[domainKey];
  if (typeof direct === 'number' && Number.isFinite(direct) && direct >= 0 && direct <= 100) {
    return Math.round(direct);
  }
  return null;
}

export function countMeasuredDomains(record: AssessmentRecord | null | undefined): number {
  if (!record) return 0;
  return ASSESSMENT_DOMAINS.filter((d) => readAssessmentDomainScore(record, d.key) !== null).length;
}

export function buildAssessmentTrajectory(
  assessments: AssessmentRecord[] | null | undefined,
  cadenceFilter: AssessmentCadenceFilter = 'all'
): AssessmentTrajectorySummary {
  const all = [...(assessments ?? [])];
  const completed = all.filter((a) => a.is_complete !== false);
  const incompleteCount = all.filter((a) => a.is_complete === false).length;

  const filtered = completed
    .filter((a) => {
      if (cadenceFilter === 'all') return true;
      return String(a.type || '').toLowerCase() === cadenceFilter;
    })
    .sort((a, b) => {
      const ta = new Date(a.date || a.created_at || 0).getTime();
      const tb = new Date(b.date || b.created_at || 0).getTime();
      return ta - tb;
    });

  const points: AssessmentTrajectoryPoint[] = [];
  const distinctTypes = new Set<string>();
  const domainSignatures = new Set<string>();

  for (const item of filtered) {
    const score =
      typeof item.overall_score_pct === 'number' && Number.isFinite(item.overall_score_pct)
        ? Math.round(item.overall_score_pct)
        : null;
    if (score === null) continue;

    const measuredKeys = ASSESSMENT_DOMAINS.filter(
      (d) => readAssessmentDomainScore(item, d.key) !== null
    ).map((d) => d.key);

    const dateIso = String(item.date || item.created_at || '');
    const type = String(item.type || 'initial').toLowerCase();
    distinctTypes.add(type);
    domainSignatures.add(measuredKeys.join(','));

    points.push({
      assessmentId: recordId(item),
      dateIso,
      shortDate: toShortDate(dateIso),
      type,
      typeLabel: formatAssessmentTypeLabel(type),
      scorePct: score,
      measuredCount: measuredKeys.length,
      riskLevel: String(item.risk_level || 'amber').toLowerCase(),
    });
  }

  const hasMixedTypes = distinctTypes.size > 1;
  const hasVaryingDomainCoverage = domainSignatures.size > 1;

  const notes: string[] = [];
  if (hasMixedTypes && points.length >= 2) {
    notes.push(
      'Composite trend spans multiple assessment cadences (Initial / Monthly / Quarterly). Filter by cadence or inspect individual domains for strict comparison.'
    );
  }
  if (hasVaryingDomainCoverage && points.length >= 2) {
    notes.push(
      'Evaluated domain subsets differ between dates; composite averages reflect only domains measured in each evaluation.'
    );
  }

  return {
    completedCount: completed.length,
    incompleteCount,
    filteredCount: filtered.length,
    points,
    hasMixedTypes,
    hasVaryingDomainCoverage,
    compatibilityNote: notes.length > 0 ? notes.join(' ') : null,
  };
}

export function extractDomainHistory(
  assessments: AssessmentRecord[] | null | undefined,
  domainKey: string
): DomainHistoryPoint[] {
  return [...(assessments ?? [])]
    .filter((a) => a.is_complete !== false)
    .sort((a, b) => {
      const ta = new Date(a.date || a.created_at || 0).getTime();
      const tb = new Date(b.date || b.created_at || 0).getTime();
      return ta - tb;
    })
    .map((a) => {
      const pct = readAssessmentDomainScore(a, domainKey);
      if (pct === null) return null;
      const dateIso = String(a.date || a.created_at || '');
      return {
        assessmentId: recordId(a),
        dateIso,
        shortDate: toShortDate(dateIso),
        typeLabel: formatAssessmentTypeLabel(a.type),
        scorePct: pct,
      };
    })
    .filter((pt): pt is DomainHistoryPoint => pt !== null);
}

const STANDARD_SCORE_LABELS = [
  '0 · Not present',
  '1 · Emerging',
  '2 · Partial',
  '3 · Independent',
] as const;

/**
 * Extracts per-item raw clinical entries for an assessment domain.
 * Enforces strict RBAC privacy: `parent` and `platform_admin` NEVER receive item-level domain_data.
 */
export function summarizeDomainItemsForRecord(
  record: AssessmentRecord | null | undefined,
  domainKey: string,
  role?: Role | string
): DomainItemDetailRow[] {
  if (!record || role === 'parent' || role === 'platform_admin') return [];
  const meta = getAssessmentDomainMeta(domainKey);
  if (!meta) return [];
  const domainData = isObjectRecord(record.domain_data) ? record.domain_data[domainKey] : null;
  if (!isObjectRecord(domainData)) return [];

  const rows: DomainItemDetailRow[] = [];
  for (const item of meta.items) {
    const raw = domainData[item.key];
    if (!isObjectRecord(raw)) continue;

    if (meta.type === 'standard') {
      const score = raw.score;
      if (typeof score !== 'number' || !Number.isFinite(score) || score < 0 || score > 3) continue;
      const idx = Math.round(score);
      const tone: DashboardTone = idx === 3 ? 'teal' : idx === 2 ? 'blue' : idx === 1 ? 'amber' : 'red';
      rows.push({
        itemKey: item.key,
        label: item.label,
        summary: STANDARD_SCORE_LABELS[idx] ?? `${idx}/3`,
        detail: typeof raw.remarks === 'string' && raw.remarks.trim() ? raw.remarks.trim() : undefined,
        tone,
      });
    } else if (meta.type === 'behavioral') {
      if (typeof raw.present !== 'boolean') continue;
      if (!raw.present) {
        rows.push({
          itemKey: item.key,
          label: item.label,
          summary: 'Not observed',
          tone: 'teal',
        });
      } else {
        const intensity = typeof raw.intensity === 'number' && Number.isFinite(raw.intensity) ? raw.intensity : 3;
        const freq = typeof raw.frequency === 'string' && raw.frequency ? raw.frequency : 'recorded';
        const triggers = typeof raw.triggers === 'string' && raw.triggers.trim() ? raw.triggers.trim() : undefined;
        rows.push({
          itemKey: item.key,
          label: item.label,
          summary: `Observed · Intensity ${intensity}/5 (${freq})`,
          detail: triggers ? `Triggers: ${triggers}` : undefined,
          tone: intensity <= 2 ? 'amber' : 'red',
        });
      }
    } else {
      const pattern = typeof raw.pattern === 'string' ? raw.pattern : '';
      if (!pattern) continue;
      if (pattern === 'typical') {
        rows.push({
          itemKey: item.key,
          label: item.label,
          summary: 'Typical sensory response',
          tone: 'teal',
        });
      } else {
        const sev = typeof raw.severity === 'number' && Number.isFinite(raw.severity) ? raw.severity : 3;
        rows.push({
          itemKey: item.key,
          label: item.label,
          summary: `${pattern.charAt(0).toUpperCase() + pattern.slice(1)} · Severity ${sev}/5`,
          detail: typeof raw.remarks === 'string' && raw.remarks.trim() ? raw.remarks.trim() : undefined,
          tone: sev <= 2 ? 'amber' : 'red',
        });
      }
    }
  }
  return rows;
}

const SHORT_MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'] as const;

function isoWeekMonday(year: number, week: number): Date {
  const jan4 = new Date(Date.UTC(year, 0, 4));
  const jan4Day = jan4.getUTCDay() || 7;
  const mondayWeek1 = new Date(jan4.getTime());
  mondayWeek1.setUTCDate(jan4.getUTCDate() - jan4Day + 1);
  const target = new Date(mondayWeek1.getTime());
  target.setUTCDate(mondayWeek1.getUTCDate() + (week - 1) * 7);
  return target;
}

export function aggregateMonthlyProgress(
  weeks: WeeklyProgress[],
  assessments: AssessmentRecord[] | null | undefined = []
): MonthlyProgressBucket[] {
  const map = new Map<
    string,
    {
      monthKey: string;
      monthLabel: string;
      totalSessions: number;
      completedSessions: number;
      overallSum: number;
      overallCount: number;
      attentionSum: number;
      attentionCount: number;
      commSum: number;
      commCount: number;
      motorSum: number;
      motorCount: number;
      behaviorSum: number;
      behaviorCount: number;
      assessmentCount: number;
      latestAssessmentMs: number;
      latestAssessmentScorePct: number | null;
    }
  >();

  const ensureBucket = (monthKey: string) => {
    const existing = map.get(monthKey);
    if (existing) return existing;
    const [yrStr, moStr] = monthKey.split('-');
    const moIdx = Number(moStr) - 1;
    const label = `${SHORT_MONTHS[moIdx] ?? moStr} ${yrStr}`;
    const created = {
      monthKey,
      monthLabel: label,
      totalSessions: 0,
      completedSessions: 0,
      overallSum: 0,
      overallCount: 0,
      attentionSum: 0,
      attentionCount: 0,
      commSum: 0,
      commCount: 0,
      motorSum: 0,
      motorCount: 0,
      behaviorSum: 0,
      behaviorCount: 0,
      assessmentCount: 0,
      latestAssessmentMs: -1,
      latestAssessmentScorePct: null as number | null,
    };
    map.set(monthKey, created);
    return created;
  };

  for (const w of weeks) {
    const dt = isoWeekMonday(w.year, w.week);
    const key = `${dt.getUTCFullYear()}-${String(dt.getUTCMonth() + 1).padStart(2, '0')}`;
    const bucket = ensureBucket(key);
    bucket.totalSessions += w.total;
    bucket.completedSessions += w.completed;

    if (w.avgOverall !== null) {
      bucket.overallSum += w.avgOverall;
      bucket.overallCount += 1;
    }
    if (w.avgAttention !== null) {
      bucket.attentionSum += w.avgAttention;
      bucket.attentionCount += 1;
    }
    if (w.avgCommunication !== null) {
      bucket.commSum += w.avgCommunication;
      bucket.commCount += 1;
    }
    if (w.avgMotor !== null) {
      bucket.motorSum += w.avgMotor;
      bucket.motorCount += 1;
    }
    if (w.avgBehavior !== null) {
      bucket.behaviorSum += w.avgBehavior;
      bucket.behaviorCount += 1;
    }
  }

  for (const a of assessments ?? []) {
    if (a.is_complete === false) continue;
    const rawDate = a.date || a.created_at;
    if (!rawDate) continue;
    const dt = new Date(rawDate);
    if (Number.isNaN(dt.getTime())) continue;
    const key = `${dt.getUTCFullYear()}-${String(dt.getUTCMonth() + 1).padStart(2, '0')}`;
    const bucket = ensureBucket(key);
    bucket.assessmentCount += 1;
    const pct =
      typeof a.overall_score_pct === 'number' && Number.isFinite(a.overall_score_pct)
        ? Math.round(a.overall_score_pct)
        : null;
    if (pct !== null && dt.getTime() >= bucket.latestAssessmentMs) {
      bucket.latestAssessmentMs = dt.getTime();
      bucket.latestAssessmentScorePct = pct;
    }
  }

  const avg = (sum: number, count: number): number | null =>
    count > 0 ? Math.round((sum / count) * 10) / 10 : null;

  return Array.from(map.values())
    .sort((a, b) => a.monthKey.localeCompare(b.monthKey))
    .map((b) => ({
      monthKey: b.monthKey,
      monthLabel: b.monthLabel,
      totalSessions: b.totalSessions,
      completedSessions: b.completedSessions,
      attendancePct:
        b.totalSessions > 0 ? Math.round((b.completedSessions / b.totalSessions) * 100) : null,
      avgOverall: avg(b.overallSum, b.overallCount),
      avgAttention: avg(b.attentionSum, b.attentionCount),
      avgCommunication: avg(b.commSum, b.commCount),
      avgMotor: avg(b.motorSum, b.motorCount),
      avgBehavior: avg(b.behaviorSum, b.behaviorCount),
      ratedWeekCount: b.overallCount,
      assessmentCount: b.assessmentCount,
      latestAssessmentScorePct: b.latestAssessmentScorePct,
    }));
}

export function isTimestampWithinPeriod(
  rawDate: string | undefined | null,
  period: ProgressPeriodKey,
  now: Date = new Date()
): boolean {
  if (period === 'all') return true;
  if (!rawDate) return false;
  const ts = new Date(rawDate).getTime();
  if (!Number.isFinite(ts)) return false;
  const days = period === '7d' ? 7 : period === '90d' ? 90 : period === '180d' ? 180 : 30;
  const cutoff = new Date(now.getTime());
  cutoff.setDate(cutoff.getDate() - days);
  cutoff.setHours(0, 0, 0, 0);
  return ts >= cutoff.getTime();
}

export function buildClinicalTimeline({
  role,
  period = 'all',
  sessions,
  assessments,
  goals,
  reviews,
  now = new Date(),
}: {
  role?: Role | string;
  period?: ProgressPeriodKey;
  sessions?: Session[] | null;
  assessments?: AssessmentRecord[] | null;
  goals?: GoalItem[] | null;
  reviews?: ClinicalReview[] | null;
  now?: Date;
}): TimelineEntry[] {
  if (role === 'platform_admin') return [];
  const isParent = role === 'parent';
  const entries: TimelineEntry[] = [];

  for (const a of assessments ?? []) {
    if (a.is_complete === false) continue;
    const rawDate = String(a.date || a.created_at || '');
    if (!rawDate || !isTimestampWithinPeriod(rawDate, period, now)) continue;
    const id = recordId(a);
    const pct =
      typeof a.overall_score_pct === 'number' && Number.isFinite(a.overall_score_pct)
        ? Math.round(a.overall_score_pct)
        : null;
    const measured = countMeasuredDomains(a);
    const risk = String(a.risk_level || '').toLowerCase();
    const tone: DashboardTone = risk === 'green' ? 'teal' : risk === 'red' ? 'red' : 'amber';
    entries.push({
      id: `assessment-${id || rawDate}`,
      category: 'assessment',
      timestampIso: rawDate,
      timestampMs: new Date(rawDate).getTime(),
      dateLabel: formatShortTimestamp(rawDate),
      title: formatAssessmentTypeLabel(a.type),
      subtitle: `${measured} of ${ASSESSMENT_DOMAINS.length} domains evaluated`,
      detail:
        !isParent && typeof a.general_notes === 'string' && a.general_notes.trim()
          ? a.general_notes.trim()
          : undefined,
      badgeText: pct !== null ? `${pct}%` : undefined,
      tone,
      icon: 'file-text',
      targetRoute: id ? { pathname: '/(app)/assessment/[id]', id } : undefined,
    });
  }

  for (const s of sessions ?? []) {
    if (s.status !== 'completed') continue;
    const rawDate = String(s.scheduled_at_utc || s.scheduled_at || s.date || '');
    if (!rawDate || !isTimestampWithinPeriod(rawDate, period, now)) continue;
    const sid = recordId(s);
    const notesVisible = !isParent || s.notes_published === true;
    const scores = notesVisible && s.notes
      ? [
          s.notes.attention_score,
          s.notes.communication_score,
          s.notes.motor_score,
          s.notes.behavior_score,
        ].filter((v): v is number => typeof v === 'number' && Number.isFinite(v))
      : [];
    const avgScore =
      scores.length > 0
        ? (scores.reduce((acc, v) => acc + v, 0) / scores.length).toFixed(1)
        : null;

    entries.push({
      id: `session-${sid || rawDate}`,
      category: 'session',
      timestampIso: rawDate,
      timestampMs: new Date(rawDate).getTime(),
      dateLabel: sessionCentreDate(s),
      title: `${String(s.therapy_type || s.session_type || 'Therapy Session').replace(/_/g, ' ')} completed`,
      subtitle:
        notesVisible && s.notes?.mood
          ? `Mood: ${String(s.notes.mood)}`
          : 'Attended therapy session',
      detail:
        !isParent && typeof s.notes?.progress_log === 'string' && s.notes.progress_log.trim()
          ? s.notes.progress_log.trim()
          : undefined,
      badgeText: avgScore !== null ? `${avgScore} / 10` : 'Completed',
      tone: 'blue',
      icon: 'activity',
      targetRoute: sid ? { pathname: '/(app)/session/[id]', id: sid } : undefined,
    });
  }

  for (const g of goals ?? []) {
    if (isParent && (g.status === 'proposed' || g.status === 'archived')) continue;
    const rawDate = String(g.accepted_at || g.updated_at || g.created_at || '');
    if (!rawDate || !isTimestampWithinPeriod(rawDate, period, now)) continue;
    const statusLabel =
      g.status === 'completed'
        ? 'Goal achieved'
        : g.status === 'active' || g.status === 'accepted'
          ? 'Active clinical goal'
          : `Goal ${g.status}`;
    entries.push({
      id: `goal-${recordId(g) || rawDate}`,
      category: 'goal',
      timestampIso: rawDate,
      timestampMs: new Date(rawDate).getTime(),
      dateLabel: formatShortTimestamp(rawDate),
      title: g.title,
      subtitle: `${statusLabel}${g.domain ? ` · ${g.domain}` : ''}`,
      detail: typeof g.description === 'string' && g.description.trim() ? g.description.trim() : undefined,
      badgeText: g.status === 'completed' ? 'Achieved' : g.status.toUpperCase(),
      tone: g.status === 'completed' ? 'teal' : g.status === 'paused' ? 'amber' : 'blue',
      icon: 'check-circle',
    });
  }

  for (const r of reviews ?? []) {
    if (isParent && r.status !== 'published') continue;
    const rawDate = String(r.period_end || r.updated_at || r.created_at || '');
    if (!rawDate || !isTimestampWithinPeriod(rawDate, period, now)) continue;
    entries.push({
      id: `review-${recordId(r) || rawDate}`,
      category: 'review',
      timestampIso: rawDate,
      timestampMs: new Date(rawDate).getTime(),
      dateLabel: formatShortTimestamp(rawDate),
      title: `${formatAssessmentTypeLabel(r.review_type)} Observation`,
      subtitle: `${r.period_start?.slice(0, 10) ?? ''} – ${r.period_end?.slice(0, 10) ?? ''}`.replace(
        /^ – | – $/g,
        ''
      ),
      detail: r.text_observations?.trim() || undefined,
      badgeText: r.status === 'draft' ? 'Draft' : 'Published',
      tone: r.status === 'published' ? 'teal' : 'neutral',
      icon: 'reviews',
    });
  }

  return entries
    .filter((entry) => Number.isFinite(entry.timestampMs))
    .sort((a, b) => b.timestampMs - a.timestampMs);
}

const VALID_ASSESSMENT_ID = /^[a-f\d]{24}$/;

export function assessmentDraftKey(childId: string, type: AssessmentType): string {
  if (!VALID_ASSESSMENT_ID.test(childId)) {
    throw new Error('Invalid child identifier for assessment draft.');
  }
  if (!(['initial', 'monthly', 'quarterly'] as const).includes(type)) {
    throw new Error('Invalid assessment cadence for draft.');
  }
  return `assessment:${childId}:${type}`;
}

/**
 * Safely validates and restores a private server-encrypted assessment draft without trusting raw JSON.
 */
export function parseSavedAssessmentDraft(content: Record<string, unknown>): {
  page: number;
  type: AssessmentType;
  answers: AssessmentAnswers;
  notes: string;
} {
  if (content.version !== 1) {
    throw new Error('Unsupported saved assessment draft version.');
  }
  const page = typeof content.page === 'number' && Number.isInteger(content.page) ? content.page : 0;
  if (page < 0 || page > ASSESSMENT_DOMAINS.length) {
    throw new Error('Invalid assessment draft page.');
  }
  const rawType = String(content.type ?? 'initial');
  if (!(['initial', 'monthly', 'quarterly'] as const).includes(rawType as AssessmentType)) {
    throw new Error('Invalid assessment cadence in draft.');
  }
  const notes = typeof content.notes === 'string' && content.notes.length <= 5000 ? content.notes : '';
  if (!isObjectRecord(content.answers)) {
    throw new Error('Invalid answers structure in saved draft.');
  }

  const sanitized: AssessmentAnswers = {};
  for (const domain of ASSESSMENT_DOMAINS) {
    const rawDomain = content.answers[domain.key];
    if (!isObjectRecord(rawDomain)) continue;
    const itemKeys = new Set<string>(domain.items.map((i) => i.key));
    const cleanDomain: Record<string, AssessmentAnswer> = {};

    for (const [k, rawAns] of Object.entries(rawDomain)) {
      if (!itemKeys.has(k) || !isObjectRecord(rawAns)) continue;
      if (domain.type === 'standard') {
        const s = rawAns.score;
        if (typeof s === 'number' && Number.isInteger(s) && s >= 0 && s <= 3) {
          cleanDomain[k] = {
            score: s,
            ...(typeof rawAns.remarks === 'string' && rawAns.remarks.length <= 3000
              ? { remarks: rawAns.remarks }
              : {}),
          };
        }
      } else if (domain.type === 'behavioral') {
        if (typeof rawAns.present === 'boolean') {
          if (!rawAns.present) {
            cleanDomain[k] = { present: false };
          } else {
            const intensity =
              typeof rawAns.intensity === 'number' &&
              Number.isInteger(rawAns.intensity) &&
              rawAns.intensity >= 0 &&
              rawAns.intensity <= 5
                ? rawAns.intensity
                : 3;
            const frequency = ['daily', 'weekly', 'monthly'].includes(String(rawAns.frequency))
              ? String(rawAns.frequency)
              : 'weekly';
            const triggers =
              typeof rawAns.triggers === 'string' && rawAns.triggers.length <= 3000
                ? rawAns.triggers
                : '';
            cleanDomain[k] = { present: true, intensity, frequency, triggers };
          }
        }
      } else {
        const pattern = String(rawAns.pattern ?? '');
        if (pattern === 'typical') {
          cleanDomain[k] = { pattern: 'typical' };
        } else if (pattern === 'seeking' || pattern === 'avoiding') {
          const severity =
            typeof rawAns.severity === 'number' &&
            Number.isInteger(rawAns.severity) &&
            rawAns.severity >= 0 &&
            rawAns.severity <= 5
              ? rawAns.severity
              : 1;
          cleanDomain[k] = { pattern, severity };
        }
      }
    }

    if (Object.keys(cleanDomain).length > 0) {
      sanitized[domain.key] = cleanDomain;
    }
  }

  return {
    page,
    type: rawType as AssessmentType,
    answers: sanitized,
    notes,
  };
}

export function formatClinicalReportSummary({
  child,
  periodLabel,
  fromDate,
  toDate,
  completedSessions,
  totalSessions,
  approvedLogged,
  totalLogged,
  compliancePct,
  latestAssessment,
  activeGoalsCount,
  completedGoalsCount,
  generatedAtIso,
}: {
  child?: Child | null;
  periodLabel: string;
  fromDate?: string;
  toDate?: string;
  completedSessions: number;
  totalSessions: number;
  approvedLogged: number;
  totalLogged: number;
  compliancePct: number;
  latestAssessment?: AssessmentRecord | null;
  activeGoalsCount: number;
  completedGoalsCount: number;
  generatedAtIso: string;
}): string {
  const windowText = fromDate && toDate ? `${fromDate} to ${toDate}` : periodLabel;
  const assessmentLine =
    latestAssessment && typeof latestAssessment.overall_score_pct === 'number'
      ? `${formatAssessmentTypeLabel(latestAssessment.type)}: ${Math.round(latestAssessment.overall_score_pct)}% (normalized composite)`
      : 'No completed clinical assessment recorded';

  return [
    'NAIVISENSE CLINICAL PROGRESS REPORT',
    `Child: ${child?.name || 'Child Profile'}`,
    `Reporting Window: ${periodLabel} (${windowText})`,
    `Generated: ${formatShortTimestamp(generatedAtIso)}`,
    `Sessions Completed: ${completedSessions} / ${totalSessions}`,
    `Activity Adherence: ${Math.round(compliancePct)}% (${approvedLogged} approved of ${totalLogged} recorded logs)`,
    `Goals: ${activeGoalsCount} active · ${completedGoalsCount} achieved`,
    `Latest Assessment: ${assessmentLine}`,
  ].join('\n');
}
