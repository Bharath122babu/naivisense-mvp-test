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
export interface TherapistRoutineSlot {
  enrollment_mode?: string;
  days?: (string | number)[];
  from_time?: string;
  to_time?: string;
}
export interface TherapistUpcomingSession {
  session_id: string;
  scheduled_at: string;
  end_at: string;
  mode?: string;
  status?: string;
}
export interface ChildTherapistAssignment {
  therapist_id: string | { _id: string; name: string };
  therapist_name?: string;
  therapy_type: string;
  schedule?: TherapistRoutineSlot[];
  upcoming_sessions?: TherapistUpcomingSession[];
}
export interface Child extends BaseRecord {
  name: string;
  nickname?: string | null;
  age_years?: number;
  dob?: string;
  gender?: string;
  severity?: string;
  diagnosis?: string[] | string;
  primary_concerns?: string[];
  therapy_targets?: string[];
  parent_id?: string | { _id: string; name: string };
  parent_name?: string;
  parent_email?: string;
  therapists?: ChildTherapistAssignment[];
  home_context?: Record<string, unknown>;
  goals?: Record<string, unknown>;
  medical?: Record<string, unknown>;
  emergency_contact?: Record<string, unknown>;
  functional_baseline?: Record<string, unknown>;
  nutrition_profile?: Record<string, unknown>;
  previous_therapy?: Record<string, unknown>;
  consent_record?: Record<string, unknown>;
  documents?: unknown[];
  photo_url?: string;
  photo_url_signed?: string;
  avatar_url?: string;
  avatar_url_signed?: string;
  center_id?: string;
  updated_at?: string;
}
export interface Session extends BaseRecord {
  child_id: string | { _id: string; name: string }; child_name?: string;
  therapist_id?: string | { _id: string; name: string }; therapist_name?: string;
  session_type?: string; therapy_type?: string; type?: string; status?: string; scheduled_at?: string;
  scheduled_at_utc?: string; date?: string; start_time?: string; end_time?: string;
  notes?: Record<string, unknown>; notes_published?: boolean; center_scheduled_at?: string; center_end_at?: string; duration_min?: number; mode?: string; offline_location?: string; attendance?: string; center_timezone?: string;
  follow_up_owner?: string | null; follow_up_due?: string; follow_up_status?: string; follow_up_resolution?: string | null; outcome_reason?: string; meeting_link?: string | null;
  calendar_sync_status?: string | null; calendar_event_id?: string | null;
  calendar_detail?: {
    error_code?: string | null;
    meet_state?: string | null;
    last_success_at?: string | null;
    delivery_state?: string | null;
    next_retry_at?: string | null;
    invitation_recipients?: string[];
  };
  hasPendingAttendance?: boolean; canMarkAttendanceNow?: boolean;
}
export interface Task {
  task_id?: string; id?: string; title?: string; description?: string; name?: string;
  time_of_day?: string; frequency?: string; days_of_week?: (string | number)[];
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
  priority?: 'low' | 'normal' | 'high' | 'urgent'; status: 'open' | 'seen' | 'in_progress' | 'resolved' | 'dismissed';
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
  general_guidelines?: HomePlanGuideline[];
  dos?: (string | HomePlanGuideline)[];
  donts?: (string | HomePlanGuideline)[];
  safety?: (string | HomePlanGuideline)[];
  caregiver_instructions?: Record<string, string[]>; draft_id?: string | null;
}
export interface ChildSnapshot {
  child_id: string;
  is_current: boolean;
  version?: string;
  updated_at?: string;
  snapshot_token?: string;
  metric_version?: string;
  as_of: string;
  valid_until: string;
  metrics: {
    home_plan_pct: number;
    diet_plan_pct: number;
    attendance_pct: number;
    completed_sessions: number;
  };
}
export interface GoalItem extends BaseRecord {
  child_id: string;
  created_by?: string;
  title: string;
  description?: string | null;
  priority: number;
  status: 'proposed' | 'accepted' | 'active' | 'paused' | 'completed' | 'archived';
  target_date?: string | null;
  accepted_at?: string | null;
  accepted_by?: string | null;
  version?: number;
  [key: string]: unknown;
}
export interface ClinicalReview extends BaseRecord {
  child_id: string;
  review_type: string;
  created_by?: string;
  period_start: string;
  period_end: string;
  text_observations: string;
  admin_notes?: string | null;
  video_ids?: string[];
  assessment_id?: string | null;
  status: 'draft' | 'published' | 'archived';
  version?: number;
}
export interface DietRequestItem extends BaseRecord {
  child_id: string;
  requested_by?: string;
  requested_by_role?: string;
  assigned_dietician_id?: string | null;
  reason: string;
  status: 'requested' | 'accepted' | 'in_progress' | 'completed' | 'rejected' | 'cancelled' | string;
  notes?: string | null;
}
export interface AssessmentRecord extends BaseRecord {
  child_id: string;
  type?: string;
  date?: string;
  assessed_by?: string;
  is_complete?: boolean;
  overall_score_pct?: number;
  developmental_quotient?: number;
  risk_level?: 'green' | 'amber' | 'red' | string;
  general_notes?: string | null;
  domain_scores?: Record<string, number | null>;
  domain_data?: Record<string, unknown>;
  previous?: AssessmentRecord | null;
  has_measurements?: boolean;
  [key: string]: unknown;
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
export interface TaskLog extends BaseRecord {
  home_plan_id: string;
  task_id: string;
  status?: string;
  log_date?: string;
  logged_at?: string;
  notes?: string | null;
  verification_id?: string | null;
  image_url?: string | null;
  evidence_url_signed?: string | null;
}
export interface Notice extends BaseRecord {
  title?: string; message?: string; body?: string; is_read?: boolean; read?: boolean;
  read_at?: string; type?: string; data?: Record<string, unknown>; created_at?: string;
}
export interface PaymentCurrencyGroup {
  currency: string;
  total_paid_paise: number;
  total_pending_paise: number;
  total_refunded_paise: number;
  count: number;
  pending_payments: number;
}
export interface PaymentSummary extends PaymentCurrencyGroup {
  total_payments?: number;
  total_collected_paise?: number;
  totals_by_currency?: Record<string, PaymentCurrencyGroup>;
}
export interface ChatThread extends BaseRecord { child_id?: string; child_name?: string; title?: string; is_active?: boolean }
export interface AiContextSource { label: string; title: string; date?: string | null }
export interface ChatMessage extends BaseRecord {
  role: 'user' | 'assistant' | 'system';
  content: string;
  created_at?: string;
  child_id?: string;
  child_name?: string;
  provider?: string;
  model?: string;
  context_sources?: AiContextSource[];
  notice?: string | null;
  history_persisted?: boolean;
  emergency_detected?: boolean;
}

export interface RoleStarterQuestion {
  id: string;
  label: string;
  prompt: string;
  category?: string;
}

export interface AssistantIdentity {
  name: string;
  role_title: string;
  tagline: string;
  badge: string;
}

export interface AssistantCapabilityCategory {
  category: string;
  items: readonly string[];
}

export interface AssistantConfig {
  role: Role;
  identity: AssistantIdentity;
  personality: readonly string[];
  capabilities: readonly AssistantCapabilityCategory[];
  restrictions: readonly string[];
  starter_questions: readonly RoleStarterQuestion[];
  safety_notice: string;
  emergency_support: boolean;
  requires_review: boolean;
  user_id?: string;
  user_name?: string;
  accessible_children?: { id: string; name: string; age?: number }[];
}
export interface AiDraftRecord extends BaseRecord {
  child_id: string;
  type: string;
  status: 'pending' | 'approved' | 'rejected' | string;
  content?: string;
  structured_content?: Record<string, unknown>;
  model_used?: string;
  generated_by?: string;
  approved_by?: string | null;
  approved_at?: string | null;
}
export interface AiStatusInfo {
  provider?: string;
  model?: string;
  configured?: boolean;
  clinical_tasks_enabled?: boolean;
  tts_enabled?: boolean;
  speech_input_enabled?: boolean;
  limits?: {
    user_per_minute?: number;
    centre_per_minute?: number;
    centre_per_day?: number;
    provider_concurrency?: number;
  };
  [key: string]: unknown;
}
export interface SessionFeedback extends BaseRecord {
  child_id?: string; child_name?: string | null; session_id?: string; scheduled_at?: string | null;
  rating?: number; comment?: string; parent_comment?: string;
  reply?: string | null; replied_by?: string | null; therapist_reply?: string;
  needs_follow_up?: boolean; status?: string;
}
export interface CalendarBookingPreview {
  will_export: boolean;
  google_connected: boolean;
  organizer?: string | null;
  recipients: string[];
  mode: 'online' | 'offline' | string;
}
export interface FollowUpOption {
  _id: string;
  name: string;
  role: string;
}
export interface FeedbackSummaryData {
  days: number;
  since: string;
  count: number;
  average_rating: number | null;
  distribution: Record<string, number>;
  measure: string;
  [key: string]: unknown;
}
export interface ApiErrorBody { error: { code: string; message: string } }
export function recordId(record: unknown): string {
  if (record && typeof record === 'object') return String((record as { _id?: string; id?: string })._id ?? (record as { id?: string }).id ?? '');
  return record === null || record === undefined ? '' : String(record);
}
export function personName(raw: unknown): string {
  if (raw && typeof raw === 'object') return String((raw as { name?: string }).name ?? '');
  return '';
}
const HONORIFIC_PREFIXES = new Set(['dr', 'mr', 'mrs', 'ms', 'mx', 'prof']);
export function firstName(name: string): string {
  const parts = name.trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) return name;
  const firstClean = (parts[0] ?? '').replace(/\.+$/, '').toLowerCase();
  if (parts.length >= 2 && HONORIFIC_PREFIXES.has(firstClean)) {
    return `${parts[0]} ${parts[1]}`;
  }
  return parts[0] ?? name;
}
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

export interface AuditLogItem {
  id: string;
  actor_id?: string | null;
  actor_name: string;
  actor_role: string;
  action: string;
  entity_type?: string | null;
  target_id?: string | null;
  center_id: string;
  timestamp: string;
  outcome: 'success' | 'failure';
  request_id?: string | null;
  details: Record<string, unknown>;
}

export interface ClinicalRevisionItem {
  id: string;
  resource: string;
  resource_id: string;
  child_id?: string | null;
  operation: 'create' | 'update' | 'delete';
  changed_fields: string[];
  actor_id?: string | null;
  actor_name: string;
  actor_role: string;
  created_at: string;
  correction_reason?: string | null;
  changes: Record<string, { before: unknown; after: unknown }>;
  record_snapshot: Record<string, unknown>;
}

export interface RevisionDiffResponse {
  resource: string;
  resource_id: string;
  v1_id: string;
  v1_label: string;
  v2_id?: string | null;
  v2_label: string;
  changed_fields: string[];
  diff: Record<string, { before: unknown; after: unknown }>;
}

export interface ConsentPolicyItem {
  category: string;
  name: string;
  description: string;
  purpose: string;
  is_required: boolean;
  current_version: string;
  summary_points: string[];
  retention_period_days: number;
  requires_supervision: boolean;
}

export interface ChildConsentPermissionItem {
  category: string;
  name: string;
  description: string;
  purpose: string;
  is_required: boolean;
  status: 'granted' | 'declined' | 'withdrawn' | 'pending';
  policy_version: string;
  granted_at: string | null;
  declined_at: string | null;
  revoked_at: string | null;
  revocation_reason: string | null;
  evidence_meta: Record<string, unknown> | null;
}

export interface ChildConsentOverview {
  child_id: string;
  child_name: string;
  guardian_verified: boolean;
  guardian_status: string;
  pending_required_count: number;
  permissions: ChildConsentPermissionItem[];
}

export interface GuardianVerificationInfo {
  id: string;
  child_id: string;
  guardian_user_id: string;
  verification_status: 'verified' | 'pending' | 'rejected' | 'disputed';
  relationship: string;
  disputed_reason?: string | null;
}

export interface ConsentEventItem {
  id: string;
  child_id: string;
  user_id: string;
  user_role: string;
  center_id: string;
  decision: string;
  purpose: string;
  policy_version: string;
  recorded_at: string;
  method: string;
  evidence?: Record<string, unknown> | null;
  reason?: string | null;
}

export interface NotificationPreferenceItem {
  id: string;
  _id?: string;
  user_id: string;
  center_id: string;
  appointment_reminders: boolean;
  home_activity_reminders: boolean;
  documentation_reminders: boolean;
  clinical_review_reminders: boolean;
  diet_reminders: boolean;
  in_app_enabled: boolean;
  push_enabled: boolean;
  email_enabled: boolean;
  quiet_hours_enabled: boolean;
  quiet_hours_start: string;
  quiet_hours_end: string;
  timezone: string;
  created_at?: string;
  updated_at?: string;
}

export interface DevicePushTokenItem {
  id: string;
  _id?: string;
  user_id: string;
  token: string;
  platform: string;
  device_name?: string | null;
  is_active: boolean;
  last_used_at?: string | null;
  created_at?: string;
}

export interface SmartReminderItem {
  id: string;
  _id?: string;
  center_id: string;
  recipient_id: string;
  entity_type: string;
  entity_id: string;
  child_id?: string | null;
  category: string;
  title: string;
  body: string;
  scheduled_at: string;
  recipient_timezone: string;
  channel: string;
  status: 'scheduled' | 'pending' | 'delivered' | 'failed' | 'cancelled' | 'expired';
  delivery_confirmed_at?: string | null;
  failure_reason?: string | null;
  retry_count?: number;
  dedupe_key?: string;
  metadata_json?: Record<string, unknown>;
  created_at: string;
  updated_at?: string;
}

export interface EscalationPolicyItem {
  id: string;
  _id?: string;
  center_id: string;
  policy_type: string;
  target_role: string;
  escalate_to_role: string;
  threshold_hours: number;
  business_hours_only: boolean;
  is_active: boolean;
  created_at?: string;
  updated_at?: string;
}

export interface EscalationEventItem {
  id: string;
  _id?: string;
  center_id: string;
  policy_id?: string | null;
  entity_type: string;
  entity_id: string;
  from_user_id?: string | null;
  escalated_to_user_id: string;
  reason: string;
  status: 'active' | 'acknowledged' | 'resolved' | 'dismissed';
  acknowledged_at?: string | null;
  acknowledged_by?: string | null;
  resolution_notes?: string | null;
  created_at: string;
  updated_at: string;
}

