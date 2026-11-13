import { api } from '../api/session';
import type {
  AiDraftRecord,
  AiStatusInfo,
  AssessmentRecord,
  AssistantConfig,
  Child,
  ChildSnapshot,
  ChatMessage,
  ChatThread,
  ClinicalReview,
  DietPlan,
  DietRequestItem,
  GoalItem,
  HomePlan,
  Notice,
  Session,
  SessionFeedback,
  TaskLog,
  User,
  Concern,
  VideoItem,
  AiHomePlanDraft,
  AlertItem,
  CalendarBookingPreview,
  CalendarContext,
  CentreProfile,
  FeedbackSummaryData,
  FollowUpOption,
  GoogleCalendarStatus,
  TherapistDocumentType,
  AuditLogItem,
  ClinicalRevisionItem,
  RevisionDiffResponse,
  ConsentPolicyItem,
  ChildConsentPermissionItem,
  ChildConsentOverview,
  GuardianVerificationInfo,
  ConsentEventItem,
  NotificationPreferenceItem,
  DevicePushTokenItem,
  SmartReminderItem,
  EscalationPolicyItem,
  EscalationEventItem,
} from './domain';
import { paths } from './paths';

/** The server remains the source of truth; all roles use the same API with RBAC. */
export const data = {
  children: {
    list: () => api.get<Child[]>(paths.children, { directory: true }),
    one: (id: string) => api.get<Child>(`/children/${encodeURIComponent(id)}`),
    snapshot: (id: string) => api.get<ChildSnapshot>(`/children/${encodeURIComponent(id)}/snapshot`),
    deleted: () => api.get<Child[]>('/children/deleted'),
    update: (id: string, values: Record<string, unknown>) => api.patch<Child>(`/children/${encodeURIComponent(id)}`, values),
    create: (values: Record<string, unknown>) => api.post<Child>('/children', values),
    restore: (id: string) => api.post<Child>(`/children/${encodeURIComponent(id)}/restore`),
  },
  sessions: {
    list: (childId?: string) => api.get<Session[]>('/sessions', childId ? { childId } : undefined),
    upcoming: () => api.get<Session[]>('/sessions/upcoming'),
    today: () => api.get<Session[]>('/sessions/today'),
    notesOwedCount: () => api.get<{ count: number }>('/sessions/notes-owed-count'),
    one: (id: string) => api.get<Session>(`/sessions/${encodeURIComponent(id)}`),
    calendar: (query: { from_date: string; to_date: string; child_id?: string; therapist_id?: string; mode?: string; status?: string }) =>
      api.get<Session[]>('/sessions/calendar', query),
    calendarContext: () => api.get<CalendarContext>('/sessions/calendar-context'),
    calendarBookingPreview: (query: { child_id: string; mode: 'online' | 'offline'; therapist_id?: string }) =>
      api.get<CalendarBookingPreview>('/sessions/calendar-booking-preview', query),
    calendarDetail: (sid: string) => api.get<Session & { calendar_detail?: Record<string, unknown> }>(`/sessions/${encodeURIComponent(sid)}/calendar-detail`),
    calendarRetry: (sid: string) => api.post<Session>(`/sessions/${encodeURIComponent(sid)}/calendar-retry`, undefined, { idempotent: false }),
    calendarRestore: (sid: string) => api.post<Session>(`/sessions/${encodeURIComponent(sid)}/calendar-restore`, undefined, { idempotent: false }),
    followUpOptions: (sid: string) => api.get<FollowUpOption[]>(`/sessions/${encodeURIComponent(sid)}/follow-up-options`),
    updateFollowUp: (
      sid: string,
      payload: {
        owner_id: string;
        due_at: string;
        status: 'open' | 'resolved';
        resolution?: string | null;
        expected_edit_version: string;
      }
    ) => api.patch<Session>(`/sessions/${encodeURIComponent(sid)}/follow-up`, payload),
    create: (payload: Record<string, unknown>) => api.post<Session>('/sessions', payload),
    update: (id: string, values: Record<string, unknown>) => api.patch<Session>(`/sessions/${encodeURIComponent(id)}`, values),
    cancel: (id: string, ifMatch?: string) => api.delete<Session>(`/sessions/${encodeURIComponent(id)}`, ifMatch ? { ifMatch } : undefined),
    pending: (childId: string) => api.get<Session[]>(`/parent/child/${encodeURIComponent(childId)}/sessions/pending-attendance`),
    notes: (id: string) => api.get<Record<string, unknown>>(`/parent/session/${encodeURIComponent(id)}/notes`),
    feedback: (id: string) => api.get<SessionFeedback>(`/sessions/${encodeURIComponent(id)}/feedback`),
    pendingFeedback: () => api.get<Session[]>('/session-feedback/pending'),
    myFeedback: () => api.get<SessionFeedback[]>('/session-feedback/mine'),
    feedbackList: () => api.get<SessionFeedback[]>('/session-feedback'),
    feedbackSummary: (days?: number) => api.get<FeedbackSummaryData>('/session-feedback/summary', days ? { days } : undefined),
    followups: () => api.get<Record<string, unknown>[]>('/session-follow-ups'),
    changes: () => api.get<Record<string, unknown>[]>('/session-change-requests'),
    submitFeedback: (id: string, rating: number, comment: string) => api.post<SessionFeedback>(`/sessions/${encodeURIComponent(id)}/feedback`, { rating, comment }),
    updateFeedback: (id: string, rating: number, comment: string, expectedVersion: string) => api.patch<SessionFeedback>(`/sessions/${encodeURIComponent(id)}/feedback`, { rating, comment, expected_edit_version: expectedVersion }),
  },
  care: {
    homePlan: (childId: string) => api.get<HomePlan>('/home-plans/active', { childId }),
    dietPlan: (childId: string) => api.get<DietPlan>('/diet-plans/active', { childId }),
    homework: (childId: string) => api.get<TaskLog[]>(`/parent/child/${encodeURIComponent(childId)}/homework`),
    mealLogs: (planId: string) => api.get<Record<string, unknown>[]>(`/diet-plans/${encodeURIComponent(planId)}/meal-logs`),
    taskLogs: (planId: string) => api.get<TaskLog[]>(`/home-plans/${encodeURIComponent(planId)}/task-logs`),
    completeTask: (planId: string, taskId: string, note: string) => {
      const form = new FormData(); form.append('note', note);
      // This endpoint is not on the original POST idempotency allowlist.
      return api.post<unknown>(`/home-plans/${encodeURIComponent(planId)}/tasks/${encodeURIComponent(taskId)}/log`, form, { idempotent: false });
    },
    undoTask: (planId: string, taskId: string) => api.delete<unknown>(`/home-plans/${encodeURIComponent(planId)}/tasks/${encodeURIComponent(taskId)}/log`),
    assessment: (childId: string) => api.get<AssessmentRecord[]>('/assessments', { childId }),
    goals: (childId: string) => api.get<GoalItem[]>('/goals', { childId }),
    createGoal: (payload: Record<string, unknown>) => api.post<GoalItem>('/goals', payload),
    updateGoal: (id: string, payload: Record<string, unknown>) =>
      api.patch<GoalItem>(`/goals/${encodeURIComponent(id)}`, payload),
    alerts: (childId: string) => api.get<Record<string, unknown>[]>('/alerts', { childId }),
    progress: (childId: string) => api.get<Record<string, unknown>>(`/parent/child/${encodeURIComponent(childId)}/progress`),
    raiseAlert: (childId: string, type: string, severity: string, description: string) => api.post<Record<string,unknown>>('/alerts', { child_id: childId, type, severity, description }),
  },
  users: {
    me: () => api.get<User>('/auth/me'),
    profile: () => api.get<User>('/users/me'),
    updateName: (name: string) => api.patch<User>('/users/me', { name }),
    staff: (role?: string) => api.get<User[]>('/users/staff', role ? { role } : undefined),
    therapists: () => api.get<Record<string, unknown>[]>('/users/therapists-overview'),
    deleted: (role?: string) => api.get<User[]>('/users/deleted', role ? { role } : undefined),
    restore: (id: string) => api.post<User>(`/users/${encodeURIComponent(id)}/restore`, undefined, { idempotent: false }),
    delete: (id: string) => api.delete<{ success: boolean }>(`/users/${encodeURIComponent(id)}`),
    resendInvite: (id: string) => api.post<{ _id: string; invite_url: string }>(`/users/${encodeURIComponent(id)}/resend-invite`, undefined, { idempotent: false }),
    therapistDoc: (userId: string, docType: TherapistDocumentType, formData: FormData) =>
      api.post<Record<string, unknown>>(`/users/therapists/${encodeURIComponent(userId)}/${encodeURIComponent(docType)}`, formData, { idempotent: false }),
  },
  centre: {
    profile: () => api.get<CentreProfile>('/centre'),
    update: (values: Record<string, unknown>) => api.patch<CentreProfile>('/centre', values),
    uploadDoc: (formData: FormData) => api.post<CentreProfile>('/centre/registration-doc', formData, { idempotent: false }),
    requests: () => api.get<Record<string, unknown>[]>('/centre/join-requests'),
    referenceJobs: () => api.get<Record<string, unknown>[]>('/rag/jobs'),
    paymentsSummary: () => api.get<Record<string, unknown>>('/payments/summary'),
    approvals: () => api.get<Record<string, unknown>[]>('/admin/centres'),
    adminJobs: (status: 'failed' | 'pending' | 'processing' | 'discarded' = 'failed') =>
      api.get<Record<string, unknown>[]>('/admin/jobs', { status }),
  },
  google: {
    auth: (platform?: 'web' | 'android') => api.get<{ url: string }>('/google/auth', { platform: platform || 'web' }),
    status: () => api.get<GoogleCalendarStatus>('/google/status'),
    preferences: (data: { sync_offline: boolean }) => api.put<{ sync_offline: boolean; queued: number }>('/google/preferences', data),
    disconnect: () => api.delete<Record<string, unknown>>('/google/connection'),
    syncUpcoming: () => api.post<{ queued: number; skipped: number }>('/google/sync-upcoming'),
  },
  utility: {
    notifications: () => api.get<Notice[]>('/notifications'),
    notificationsPage: (limit = 25, offset = 0) =>
      api.request<Notice[]>('GET', '/notifications', { query: { limit, offset } }),
    markNotificationRead: (id: string) => api.patch<Notice>(`/notifications/${encodeURIComponent(id)}/read`),
    payments: (childId?: string) => api.get<Record<string, unknown>[]>('/payments', childId ? { childId } : undefined),
    verification: () => api.get<Record<string, unknown>[]>('/verification/pending'),
    dietRequests: (childId?: string) => api.get<Record<string, unknown>[]>('/diet-requests', childId ? { childId } : undefined),
    googleStatus: () => api.get<Record<string, unknown>>('/google/status'),
  },
  concerns: {
    list: (childId?: string, status?: string) => api.get<Concern[]>('/concerns', {
      ...(childId ? { childId } : {}),
      ...(status ? { status } : {}),
    }),
    create: (childId: string, category: string, description: string) =>
      api.post<Concern>('/concerns', { child_id: childId, category, description }),
    resolve: (id: string, resolution: string) =>
      api.patch<Concern>(`/concerns/${encodeURIComponent(id)}`, { status: 'resolved', resolution }),
    dismiss: (id: string, resolution?: string) =>
      api.patch<Concern>(`/concerns/${encodeURIComponent(id)}`, {
        status: 'dismissed',
        resolution: resolution || 'Dismissed by lead clinician',
      }),
  },
  videos: {
    list: (childId?: string, category?: string) => api.get<VideoItem[]>('/videos', {
      ...(childId ? { childId } : {}),
      ...(category ? { category } : {}),
    }),
    listPage: (params?: { childId?: string; category?: string; limit?: number; offset?: number }) =>
      api.request<VideoItem[]>('GET', '/videos', {
        query: {
          ...(params?.childId ? { childId: params.childId } : {}),
          ...(params?.category ? { category: params.category } : {}),
          limit: params?.limit ?? 20,
          offset: params?.offset ?? 0,
        },
      }),
    one: (id: string) => api.get<VideoItem>(`/videos/${encodeURIComponent(id)}`),
    upload: (formData: FormData) =>
      api.post<VideoItem>('/videos', formData, { idempotent: false }),
    update: (id: string, values: Record<string, unknown>) =>
      api.patch<VideoItem>(`/videos/${encodeURIComponent(id)}`, values),
    delete: (id: string) =>
      api.delete<unknown>(`/videos/${encodeURIComponent(id)}`),
  },
  reviews: {
    list: (childId: string) => api.get<ClinicalReview[]>('/reviews', { childId }),
    create: (payload: Record<string, unknown>) => api.post<ClinicalReview>('/reviews', payload),
    update: (id: string, payload: Record<string, unknown>) =>
      api.patch<ClinicalReview>(`/reviews/${encodeURIComponent(id)}`, payload),
  },
  dietRequests: {
    list: (childId?: string) =>
      api.get<DietRequestItem[]>('/diet-requests', childId ? { childId } : undefined),
    create: (payload: Record<string, unknown>) => api.post<DietRequestItem>('/diet-requests', payload),
    update: (id: string, payload: Record<string, unknown>) =>
      api.patch<DietRequestItem>(`/diet-requests/${encodeURIComponent(id)}`, payload),
  },
  homePlans: {
    active: (childId: string) => api.get<HomePlan>('/home-plans/active', { childId }),
    pendingDraft: (childId: string) => api.get<AiHomePlanDraft>('/home-plans/pending', { childId }),
    generateDraft: (childId: string) => api.post<AiHomePlanDraft>(`/home-plans/${encodeURIComponent(childId)}/ai-draft`),
    updateDraft: (draftId: string, plan: Record<string, unknown>, expectedEditVersion?: string) =>
      api.patch<AiHomePlanDraft>(`/home-plans/drafts/${encodeURIComponent(draftId)}`, {
        structured_content: plan,
        ...(expectedEditVersion ? { expected_edit_version: expectedEditVersion } : {}),
      }),
    approveDraft: (draftId: string) =>
      api.post<HomePlan>(`/home-plans/drafts/${encodeURIComponent(draftId)}/approve`),
    updateApprovedPlan: (planId: string, plan: Record<string, unknown>, expectedEditVersion?: string) =>
      api.patch<HomePlan>(`/home-plans/${encodeURIComponent(planId)}`, {
        ...plan,
        ...(expectedEditVersion ? { expected_edit_version: expectedEditVersion } : {}),
      }),
  },
  alerts: {
    list: (childId?: string, status?: string) => api.get<AlertItem[]>('/alerts', {
      ...(childId ? { childId } : {}),
      ...(status ? { status } : {}),
    }),
    create: (childId: string, type: string, severity: string, description: string, category?: string, priority?: string) =>
      api.post<AlertItem>('/alerts', {
        child_id: childId,
        type,
        severity,
        description,
        ...(category ? { category } : {}),
        ...(priority ? { priority } : {}),
      }),
    resolve: (id: string, resolutionNote: string) =>
      api.patch<AlertItem>(`/alerts/${encodeURIComponent(id)}`, { status: 'resolved', resolution_note: resolutionNote }),
    see: (id: string) =>
      api.patch<AlertItem>(`/alerts/${encodeURIComponent(id)}`, { status: 'seen' }),
  },
  attendance: {
    parentCheckin: (sessionId: string, location?: { lat: number; lng: number }) =>
      api.post<Record<string, unknown>>('/attendance/parent-checkin', { session_id: sessionId, ...(location ? { location } : {}) }),
    manual: (sessionId: string, status: 'present' | 'absent' | 'late', notes?: string) =>
      api.post<Record<string, unknown>>(
        '/attendance/manual',
        { session_id: sessionId, status, ...(notes?.trim() ? { notes: notes.trim() } : {}) },
        { idempotent: false }
      ),
  },
  dietPlans: {
    active: (childId: string) => api.get<DietPlan>('/diet-plans/active', { childId }),
    pendingDraft: (childId: string) => api.get<AiHomePlanDraft>('/diet-plans/pending', { childId }),
    generateDraft: (childId: string) => api.post<AiHomePlanDraft>(`/diet-plans/${encodeURIComponent(childId)}/ai-draft`),
    updateDraft: (draftId: string, plan: Record<string, unknown>, expectedEditVersion?: string) =>
      api.patch<AiHomePlanDraft>(`/diet-plans/drafts/${encodeURIComponent(draftId)}/update`, {
        structured_content: plan,
        ...(expectedEditVersion ? { expected_edit_version: expectedEditVersion } : {}),
      }),
    approveDraft: (draftId: string) =>
      api.post<DietPlan>(`/diet-plans/drafts/${encodeURIComponent(draftId)}/approve`),
    updateApprovedPlan: (planId: string, plan: Record<string, unknown>, expectedEditVersion?: string) =>
      api.patch<DietPlan>(`/diet-plans/${encodeURIComponent(planId)}`, {
        ...plan,
        ...(expectedEditVersion ? { expected_edit_version: expectedEditVersion } : {}),
      }),
  },
  reports: {
    progress: (childId: string, fromDate?: string, toDate?: string) =>
      api.get<Record<string, unknown>>('/reports/progress', { childId, ...(fromDate ? { from: fromDate } : {}), ...(toDate ? { to: toDate } : {}) }),
  },
  chat: {
    config: () => api.get<AssistantConfig>('/chatbot/config'),
    threads: () => api.get<ChatThread[]>('/chatbot'),
    open: (childId?: string, childName?: string, title?: string, newThread = false) => {
      const payload: Record<string, unknown> = {};
      if (childId) payload.child_id = childId;
      if (childName) payload.child_name = childName;
      if (title) payload.title = title;
      if (newThread) payload.new_thread = true;
      return api.post<ChatThread>('/chatbot/thread', payload, { idempotent: false });
    },
    messages: (id: string) => api.get<ChatMessage[]>(`/chatbot/thread/${encodeURIComponent(id)}/messages`),
    send: (id: string, message: string, inputMode: 'text' | 'speech' = 'text') =>
      api.post<ChatMessage>(`/chatbot/thread/${encodeURIComponent(id)}/messages`, { message, input_mode: inputMode }),
    rename: (id: string, title: string) =>
      api.patch<ChatThread>(`/chatbot/thread/${encodeURIComponent(id)}`, { title }),
    delete: (id: string) =>
      api.delete<{ success: boolean; id: string }>(`/chatbot/thread/${encodeURIComponent(id)}`),
    close: (id: string) => api.patch<ChatThread>(`/chatbot/thread/${encodeURIComponent(id)}/close`),
    status: () => api.get<AiStatusInfo>('/ai/status'),
    clinical: (childId: string, message: string, history: ChatMessage[]) => api.post<ChatMessage>('/ai/chat', {
      child_id: childId, message, input_mode: 'text', history: history.slice(-6).map(m => ({ role: m.role, content: m.content.slice(0, 1800) })),
    }, { idempotent: false }),
  },
  ai: {
    drafts: (childId?: string) => api.get<AiDraftRecord[]>('/ai/drafts', childId ? { child_id: childId } : undefined),
    generateTherapyPlan: (childId: string) => api.post<AiDraftRecord>('/ai/therapy-plan', { child_id: childId }),
    generateHomePlanSummary: (childId: string) => api.post<AiDraftRecord>('/ai/home-plan', { child_id: childId }),
    generateDietSummary: (childId: string) => api.post<AiDraftRecord>('/ai/diet-summary', { child_id: childId }),
    generateReinforcementActivities: (childId: string) => api.post<AiDraftRecord>('/ai/reinforcement-activities', { child_id: childId }),
    generateInsights: (childId: string) => api.post<AiDraftRecord>('/ai/insights-v2', { child_id: childId }),
    approveDraft: (draftId: string) => api.patch<AiDraftRecord>(`/ai/drafts/${encodeURIComponent(draftId)}/approve`),
  },
  audit: {
    logs: (params?: { entity_type?: string; action?: string; actor_id?: string; from_date?: string; to_date?: string; page?: number; per_page?: number }) =>
      api.get<{ items: AuditLogItem[]; total: number; page: number; pages: number }>('/audit/logs', params),
    one: (id: string) => api.get<AuditLogItem>(`/audit/logs/${encodeURIComponent(id)}`),
    revisions: (resource: string, resourceId: string, page?: number) =>
      api.get<ClinicalRevisionItem[]>(`/audit/history/${encodeURIComponent(resource)}/${encodeURIComponent(resourceId)}`, page ? { page } : undefined),
    diff: (resource: string, resourceId: string, v1Id: string, v2Id?: string) =>
      api.get<RevisionDiffResponse>(`/audit/history/${encodeURIComponent(resource)}/${encodeURIComponent(resourceId)}/diff`, { v1_id: v1Id, ...(v2Id ? { v2_id: v2Id } : {}) }),
    restore: (resource: string, resourceId: string, revisionId: string, reason: string) =>
      api.post<{ success: boolean; message: string; restored_fields: string[]; resource: string; resource_id: string; revision_id: string }>(
        `/audit/history/${encodeURIComponent(resource)}/${encodeURIComponent(resourceId)}/restore`,
        { revision_id: revisionId, reason },
        { idempotent: false }
      ),
  },
  consent: {
    policies: () => api.get<ConsentPolicyItem[]>('/consent/policies'),
    overview: (childId: string) => api.get<ChildConsentOverview>(`/consent/children/${encodeURIComponent(childId)}`),
    grant: (childId: string, category: string, policyVersion?: string, evidence?: Record<string, unknown>) =>
      api.post<ChildConsentPermissionItem>(`/consent/children/${encodeURIComponent(childId)}/grant`, {
        category,
        policy_version: policyVersion || 'v1.0',
        method: 'digital_app_auth',
        evidence: evidence || {},
      }, { idempotent: false }),
    decline: (childId: string, category: string, policyVersion?: string) =>
      api.post<ChildConsentPermissionItem>(`/consent/children/${encodeURIComponent(childId)}/decline`, {
        category,
        policy_version: policyVersion || 'v1.0',
      }, { idempotent: false }),
    withdraw: (childId: string, category: string, reason: string) =>
      api.post<ChildConsentPermissionItem>(`/consent/children/${encodeURIComponent(childId)}/withdraw`, {
        category,
        reason,
      }, { idempotent: false }),
    history: (childId: string) =>
      api.get<ConsentEventItem[]>(`/consent/children/${encodeURIComponent(childId)}/history`),
    guardianship: (childId: string) =>
      api.get<GuardianVerificationInfo>(`/consent/children/${encodeURIComponent(childId)}/guardianship`),
    dispute: (childId: string, reason: string) =>
      api.post<{ status: string; message: string }>(`/consent/children/${encodeURIComponent(childId)}/guardianship/dispute`, {
        reason,
      }, { idempotent: false }),
    resolve: (childId: string, guardianId: string, status: string, notes?: string) =>
      api.post<{ status: string; message: string }>(`/consent/children/${encodeURIComponent(childId)}/guardianship/resolve`, {
        guardian_id: guardianId,
        status,
        notes,
      }, { idempotent: false }),
  },
  drafts: {
    list: () =>
      api.get<{ items: { id: string; draft_key: string; actor_role: string; created_at: string; updated_at: string }[]; total: number }>('/form-drafts'),
    get: (key: string) =>
      api.get<{ content: Record<string, unknown> | null; updated_at?: string }>(`/form-drafts/${encodeURIComponent(key)}`),
    save: (key: string, content: Record<string, unknown>, expectedEditVersion?: string) =>
      api.put<{ saved: boolean }>(`/form-drafts/${encodeURIComponent(key)}`, {
        content,
        ...(expectedEditVersion ? { expected_edit_version: expectedEditVersion } : {}),
      }, { idempotent: false }),
    delete: (key: string) =>
      api.delete<{ deleted?: boolean }>(`/form-drafts/${encodeURIComponent(key)}`),
    batchSync: (drafts: { local_draft_id?: string; draft_key: string; content: Record<string, unknown>; expected_edit_version?: string }[]) =>
      api.post<{
        results: {
          local_draft_id?: string;
          draft_key: string;
          status: 'synced' | 'conflict' | 'error';
          server_version?: string;
          server_content?: Record<string, unknown>;
          message?: string;
        }[];
        total: number;
      }>('/form-drafts/batch-sync', { drafts }, { idempotent: false }),
  },
  reminders: {
    preferences: () => api.get<NotificationPreferenceItem>('/reminders/preferences'),
    updatePreferences: (updates: Partial<NotificationPreferenceItem>) =>
      api.put<NotificationPreferenceItem>('/reminders/preferences', updates, { idempotent: false }),
    registerDeviceToken: (token: string, platform = 'android', deviceName?: string) =>
      api.post<DevicePushTokenItem>('/reminders/device-token', {
        token,
        platform,
        device_name: deviceName,
      }, { idempotent: false }),
    unregisterDeviceToken: (token: string) =>
      api.delete<{ success: boolean }>(`/reminders/device-token/${encodeURIComponent(token)}`),
    list: (category?: string, status?: string) =>
      api.get<SmartReminderItem[]>('/reminders', {
        ...(category ? { category } : {}),
        ...(status ? { status } : {}),
      }),
    reschedule: (reminderId: string, scheduledAt: string) =>
      api.post<SmartReminderItem>(`/reminders/${encodeURIComponent(reminderId)}/reschedule`, {
        scheduled_at: scheduledAt,
      }, { idempotent: false }),
    cancel: (reminderId: string) =>
      api.post<SmartReminderItem>(`/reminders/${encodeURIComponent(reminderId)}/cancel`, {}, { idempotent: false }),
    escalations: (status?: string) =>
      api.get<EscalationEventItem[]>('/reminders/escalations', status ? { status } : undefined),
    acknowledgeEscalation: (escalationId: string, notes?: string) =>
      api.post<EscalationEventItem>(`/reminders/escalations/${encodeURIComponent(escalationId)}/acknowledge`, {
        notes,
      }, { idempotent: false }),
    resolveEscalation: (escalationId: string, resolutionNotes: string) =>
      api.post<EscalationEventItem>(`/reminders/escalations/${encodeURIComponent(escalationId)}/resolve`, {
        resolution_notes: resolutionNotes,
      }, { idempotent: false }),
    policies: () => api.get<EscalationPolicyItem[]>('/reminders/escalations/policies'),
    updatePolicy: (policyType: string, thresholdHours: number, businessHoursOnly?: boolean) =>
      api.put<EscalationPolicyItem>('/reminders/escalations/policies', {
        policy_type: policyType,
        threshold_hours: thresholdHours,
        business_hours_only: businessHoursOnly,
      }, { idempotent: false }),
  },
};
