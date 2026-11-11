/** FastAPI /reports/progress response contract; no fabricated metrics. */
export interface WeeklyProgress {
  year: number;
  week: number;
  label: string;
  total: number;
  completed: number;
  avgAttention: number | null;
  avgCommunication: number | null;
  avgMotor: number | null;
  avgBehavior: number | null;
  avgOverall: number | null;
}
export interface ProgressReport {
  childId: string;
  totalSessions: number;
  completedSessions: number;
  totalLogged: number;
  approvedLogged: number;
  compliancePct: number;
  complianceMeasure: string;
  weeks: WeeklyProgress[];
}
function object(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('Invalid progress report response.');
  return value as Record<string, unknown>;
}
function integer(value: unknown, label: string, max = Number.MAX_SAFE_INTEGER): number {
  if (typeof value !== 'number' || !Number.isSafeInteger(value) || value < 0 || value > max) {
    throw new Error(`Invalid progress report ${label}.`);
  }
  return value;
}
function score(value: unknown): number | null {
  if (value === null || value === undefined) return null;
  // Scores are documented in Flutter as the 0–10 scale. Reject corrupt API values.
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0 || value > 10) {
    throw new Error('Invalid progress report domain score.');
  }
  return value;
}
export function parseProgressReport(response: unknown, expectedChildId: string): ProgressReport {
  const data = object(response);
  if (typeof data.child_id !== 'string' || data.child_id !== expectedChildId) {
    throw new Error('Progress report child identity does not match the request.');
  }
  if (!Array.isArray(data.sessions_by_week)) throw new Error('Progress report weeks are missing.');
  const weeks: WeeklyProgress[] = data.sessions_by_week.map((entry) => {
    const week = object(entry);
    const year = integer(week.year, 'year', 9999);
    const number = integer(week.week, 'week', 53);
    if (number < 1) throw new Error('Invalid report week.');
    const total = integer(week.total, 'total sessions');
    const completed = integer(week.completed, 'completed sessions');
    if (completed > total) throw new Error('Report has more completed sessions than sessions.');
    const vals = [score(week.avg_attention), score(week.avg_communication),
      score(week.avg_motor), score(week.avg_behavior)];
    const available = vals.filter((value): value is number => value !== null);
    return {
      year, week: number, label: typeof week.week_label === 'string'
        && /^\d{4}-W\d{2}$/.test(week.week_label) ? week.week_label : `${year}-W${String(number).padStart(2,'0')}`,
      total, completed, avgAttention: vals[0] ?? null, avgCommunication: vals[1] ?? null,
      avgMotor: vals[2] ?? null, avgBehavior: vals[3] ?? null,
      avgOverall: available.length ? available.reduce((a,b)=>a+b,0)/available.length : null,
    };
  });
  const compliance = object(data.compliance);
  const totalLogged = integer(compliance.total_logged, 'total logged');
  const approvedLogged = integer(compliance.approved, 'approved logged');
  if (approvedLogged > totalLogged) throw new Error('Approved logs exceed recorded logs.');
  const compliancePct = compliance.percentage;
  if (typeof compliancePct !== 'number' || !Number.isFinite(compliancePct) ||
    compliancePct < 0 || compliancePct > 100) throw new Error('Invalid report compliance percentage.');
  return {
    childId: expectedChildId, weeks, totalSessions: weeks.reduce((n,w)=>n+w.total,0),
    completedSessions: weeks.reduce((n,w)=>n+w.completed,0),
    totalLogged, approvedLogged, compliancePct, complianceMeasure:
      typeof data.compliance_measure === 'string' ? data.compliance_measure : 'approved_share_of_recorded_logs',
  };
}
function localDate(date: Date): string {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth()+1)}-${pad(date.getDate())}`;
}
/** Stable 30-day interval, captured once by the screen on mount; no render-time recalculation. */
export function progressDateRange(now: Date): {from: string; to: string} {
  if (Number.isNaN(now.getTime())) throw new Error('Invalid reporting date.');
  const from = new Date(now.getTime());
  from.setDate(from.getDate()-30);
  return {from: localDate(from), to: localDate(now)};
}
