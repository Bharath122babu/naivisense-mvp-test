/** Source shapes mirror the FastAPI serializers; IDs must remain opaque. */
export type Role = 'platform_admin' | 'center_head' | 'lead_therapist' | 'therapist' | 'dietician' | 'clinical_psychologist' | 'parent';
const ACCEPTED_ROLES: readonly string[] = [
  'platform_admin','center_head','lead_therapist','therapist','dietician','clinical_psychologist','parent',
];
/** Runtime boundary: TypeScript generics alone do not validate remote account identity. */
export function assertValidUser(value: unknown): User {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new Error('Invalid account response: expected an object.');
  }
  const user = value as Record<string,unknown>;
  const id = user._id ?? user.id;
  if (typeof id !== 'string' || !/^[a-f\d]{24}$/.test(id) ||
      typeof user.role !== 'string' || !ACCEPTED_ROLES.includes(user.role) ||
      typeof user.name !== 'string' || !user.name.trim() ||
      typeof user.phone !== 'string') {
    throw new Error('Invalid account response: identity fields are missing or unsupported.');
  }
  return value as User;
}
export interface BaseRecord { _id: string; created_at?: string; updated_at?: string }
export interface User extends BaseRecord {
  id?: string; name: string; phone: string; role: Role; email?: string; center_id?: string;
  centreStatus?: string; centreCode?: string; centreReason?: string;
  must_change_password?: boolean; is_verified?: boolean; photo_url_signed?: string;
}
export interface Child extends BaseRecord {
  name: string; age_years?: number; dob?: string; severity?: string; diagnosis?: string[] | string;
  parent_id?: string | { _id: string; name: string }; therapists?: { therapist_id: string | { _id: string; name: string }; therapy_type: string }[];
  avatar_url_signed?: string; center_id?: string; updated_at?: string;
}
export interface Session extends BaseRecord {
  child_id: string | { _id: string; name: string }; therapist_id?: string | { _id: string; name: string };
  session_type?: string; therapy_type?: string; type?: string; status?: string; scheduled_at?: string;
  scheduled_at_utc?: string; date?: string; start_time?: string; end_time?: string;
  notes?: Record<string, unknown>; notes_published?: boolean; center_scheduled_at?: string; duration_min?: number; mode?: string; attendance?: string; center_timezone?: string;
  hasPendingAttendance?: boolean; canMarkAttendanceNow?: boolean;
}
export interface Task {
  task_id?: string; id?: string; title?: string; description?: string; name?: string;
  time_of_day?: string; frequency?: string; days_of_week?: string[];
  icon?: string; duration_min?: number; goals?: string[]; benefits?: string[];
  materials?: string[]; instructions?: string[]; target_count?: number; notes?: string;
}
export interface HomePlanTask {
  task_id: string; title: string; description?: string; icon?: string;
  time_of_day: 'morning' | 'afternoon' | 'evening'; duration_min: number;
  frequency: 'daily' | 'weekly'; days_of_week?: (string | number)[];
  goals?: string[]; benefits?: string[]; materials?: string[]; instructions?: string[];
  target_count?: number; notes?: string;
}
export interface HomePlanGuideline {
  category?: string; title: string; description: string;
}
export interface HomePlan extends BaseRecord {
  child_id: string; title: string; description?: string; tasks?: Task[]; start_date?: string;
  end_date?: string; is_active?: boolean; is_current?: boolean; dos?: string[];
  donts?: string[]; safety?: string[]; center_utc_offset_seconds?: number;
  notes?: string; general_guidelines?: HomePlanGuideline[];
  caregiver_instructions?: Record<string, string[]>; draft_id?: string | null;
}
export interface AiHomePlanDraft extends BaseRecord {
  child_id: string; status: 'pending' | 'approved' | 'rejected';
  structured_content: Record<string, unknown>; model_used?: string;
  generated_by?: string; approved_by?: string; approved_at?: string;
}
export interface Concern extends BaseRecord {
  child_id: string; created_by: string; created_by_role: string;
  category: string; description: string;
  status: 'open' | 'in_progress' | 'resolved' | 'dismissed';
  resolution?: string | null; resolved_by?: string | null; resolved_at?: string | null;
  created_at?: string;
}
export interface VideoItem extends BaseRecord {
  child_id?: string | null; uploaded_by: string; uploaded_by_role: string;
  title: string; description?: string | null; category: string;
  url?: string; url_signed?: string; visibility: 'internal' | 'parent_visible';
  linked_concern_id?: string | null; linked_alert_id?: string | null;
  linked_review_id?: string | null; created_at?: string;
}
export interface AlertItem extends BaseRecord {
  child_id: string; raised_by: string; type: string; category?: string;
  description: string; severity: 'low' | 'medium' | 'high' | 'critical';
  priority?: 'low' | 'normal' | 'high' | 'urgent'; status: 'open' | 'seen' | 'resolved';
  resolution_note?: string | null; resolved_by?: string | null; resolved_at?: string | null;
  acknowledged_at?: string | null; source?: string; linked_video_id?: string | null; created_at?: string;
}
export interface Meal {
  meal_id?: string; id?: string; title?: string; name?: string;
  foods?: (string | { name?: string; portion?: string; notes?: string })[];
  time_of_day?: string; meal_time?: string; scheduled_time?: string;
  description?: string; instructions?: string; calories_approx?: number | string;
  frequency?: string; days_of_week?: (string | number)[];
}
export interface DietPlan extends BaseRecord {
  child_id: string; title?: string; description?: string; notes?: string; meals?: Meal[];
  is_current?: boolean; is_active?: boolean; center_utc_offset_seconds?: number; start_date?: string; end_date?: string;
  general_guidelines?: HomePlanGuideline[]; dos?: string[]; donts?: string[]; safety?: string[];
  caregiver_instructions?: Record<string, string[]>; draft_id?: string | null;
}
export interface WeeklyStat {
  week: number; year?: number; label?: string; week_label?: string;
  total: number; completed: number;
  avg_attention?: number | null; avg_communication?: number | null;
  avg_motor?: number | null; avg_behavior?: number | null; avg_overall?: number | null;
}
export interface ComplianceData { total_logged: number; approved: number; percentage: number; }
export interface ProgressReportData {
  child_id: string; sessions_by_week: WeeklyStat[]; compliance: ComplianceData;
  total_sessions?: number; completed_sessions?: number;
}
export interface TaskLog extends BaseRecord { home_plan_id: string; task_id: string; status?: string; log_date?: string; logged_at?: string }
export interface Notice extends BaseRecord { title?: string; message?: string; body?: string; is_read?: boolean; read_at?: string; created_at?: string }
export interface ChatThread extends BaseRecord { child_id?: string; child_name?: string; title?: string; is_active?: boolean }
export interface ChatMessage extends BaseRecord { role: 'user' | 'assistant' | 'system'; content: string; created_at?: string }
export interface SessionFeedback extends BaseRecord { session_id?: string; rating?: number; comment?: string; parent_comment?: string; therapist_reply?: string; status?: string }
export interface ApiErrorBody { error: { code: string; message: string } }
export function recordId(record: unknown): string {
  if (record && typeof record === 'object') return String((record as { _id?: string; id?: string })._id ?? (record as { id?: string }).id ?? '');
  return record === null || record === undefined ? '' : String(record);
}
export function personName(raw: unknown): string {
  if (raw && typeof raw === 'object') return String((raw as { name?: string }).name ?? '');
  return '';
}
export function firstName(name: string): string { return name.trim().split(/\s+/)[0] ?? name; }
export function roleTitle(role?: Role | string): string {
  switch (role) {
    case 'parent': return 'Parent';
    case 'therapist': return 'Therapist';
    case 'lead_therapist': return 'Lead Therapist';
    case 'center_head': return 'Centre Head';
    case 'dietician': return 'Dietician';
    case 'clinical_psychologist': return 'Clinical Psychologist';
    case 'platform_admin': return 'Platform Administrator';
    default: return 'User';
  }
}
export function prettyDate(raw?: string): string {
  if (!raw) return 'Not scheduled';
  const date = new Date(raw);
  return Number.isNaN(date.getTime()) ? raw : date.toLocaleString();
}
export function childAge(child: Child): number | null {
  if (Number.isInteger(child.age_years) && child.age_years! >= 0) return child.age_years!;
  if (!child.dob) return null;
  const parsed = new Date(child.dob);
  if (Number.isNaN(parsed.getTime())) return null;
  const today = new Date();
  return Math.max(0, today.getFullYear() - parsed.getFullYear() - (today.getMonth() < parsed.getMonth() ||
    (today.getMonth() === parsed.getMonth() && today.getDate() < parsed.getDate()) ? 1 : 0));
}

export interface CalendarContext {
  timezone: string;
  center_now: string;
  online_booking_requires_google: boolean;
  calendar_authority: string;
}

export interface GoogleCalendarStatus {
  configured: boolean;
  connected: boolean;
  state: string;
  email?: string | null;
  connected_at?: string | null;
  last_success_at?: string | null;
  calendar?: string;
  sync_offline: boolean;
  scope?: string;
  counts?: Record<string, number>;
  connection_verified: boolean;
}

export interface CentreProfile {
  center_name: string;
  address?: string | null;
  city?: string | null;
  contact_phone?: string | null;
  contact_email?: string | null;
  timezone: string;
  centre_code?: string;
  status?: string;
  status_reason?: string | null;
  latitude?: number | null;
  longitude?: number | null;
  geofence_m?: number | null;
  registration_number?: string | null;
  registration_doc_url?: string | null;
  registration_doc_url_signed?: string | null;
}

export type TherapistDocumentType = 'photo' | 'degree' | 'identity';

/** Display the centre's authoritative wall time, not the handset's timezone. */
export function sessionCentreDate(session: Session): string {
  const zone = session.center_timezone?.trim();
  const local = session.center_scheduled_at;
  if (local && /^\d{4}-\d\d-\d\dT\d\d:\d\d/.test(local)) {
    // No Date.parse here: the server explicitly sends an offset-free centre wall time.
    const wall = local.slice(0, 16).replace('T', ' ');
    return zone ? `${wall} (${zone})` : `${wall} (centre local time)`;
  }
  const raw = session.scheduled_at_utc || session.scheduled_at || session.date;
  if (!raw) return 'Not scheduled';
  const instant = new Date(raw);
  if (Number.isNaN(instant.getTime())) return 'Invalid appointment date';
  if (zone) {
    try {
      return `${new Intl.DateTimeFormat('en-GB', { timeZone: zone, dateStyle: 'medium', timeStyle: 'short' }).format(instant)} (${zone})`;
    } catch { /* Unknown timezone; retain the UTC instant without inventing centre time. */ }
  }
  return `${instant.toISOString().slice(0,16).replace('T',' ')} UTC`;
}
