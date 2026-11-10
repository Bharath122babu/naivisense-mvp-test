import { api } from '../api/session';
import type { Child, ChatMessage, ChatThread, DietPlan, HomePlan, Notice, Session, SessionFeedback, TaskLog, User } from './domain';
import { paths } from './paths';

/** The server remains the source of truth; all roles use the same API with RBAC. */
export const data = {
  children: {
    list: () => api.get<Child[]>(paths.children, { directory: true }),
    one: (id: string) => api.get<Child>(`/children/${encodeURIComponent(id)}`),
    deleted: () => api.get<Child[]>('/children/deleted'),
    update: (id: string, values: Record<string, unknown>) => api.patch<Child>(`/children/${encodeURIComponent(id)}`, values),
    create: (values: Record<string, unknown>) => api.post<Child>('/children', values),
    restore: (id: string) => api.post<Child>(`/children/${encodeURIComponent(id)}/restore`),
  },
  sessions: {
    list: (childId?: string) => api.get<Session[]>('/sessions', childId ? { childId } : undefined),
    upcoming: () => api.get<Session[]>('/sessions/upcoming'),
    today: () => api.get<Session[]>('/sessions/today'),
    one: (id: string) => api.get<Session>(`/sessions/${encodeURIComponent(id)}`),
    pending: (childId: string) => api.get<Session[]>(`/parent/child/${encodeURIComponent(childId)}/sessions/pending-attendance`),
    notes: (id: string) => api.get<Record<string, unknown>>(`/parent/session/${encodeURIComponent(id)}/notes`),
    feedback: (id: string) => api.get<SessionFeedback>(`/sessions/${encodeURIComponent(id)}/feedback`),
    pendingFeedback: () => api.get<Session[]>('/session-feedback/pending'),
    feedbackList: () => api.get<SessionFeedback[]>('/session-feedback'),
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
    assessment: (childId: string) => api.get<Record<string, unknown>[]>('/assessments', { childId }),
    goals: (childId: string) => api.get<Record<string, unknown>[]>('/goals', { childId }),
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
    deleted: () => api.get<User[]>('/users/deleted'),
  },
  centre: {
    profile: () => api.get<Record<string, unknown>>('/centre'),
    requests: () => api.get<Record<string, unknown>[]>('/centre/join-requests'),
    referenceJobs: () => api.get<Record<string, unknown>[]>('/rag/jobs'),
    paymentsSummary: () => api.get<Record<string, unknown>>('/payments/summary'),
    approvals: () => api.get<Record<string, unknown>[]>('/admin/centres'),
  },
  utility: {
    notifications: () => api.get<Notice[]>('/notifications'),
    markNotificationRead: (id: string) => api.patch<Notice>(`/notifications/${encodeURIComponent(id)}/read`),
    payments: (childId?: string) => api.get<Record<string, unknown>[]>('/payments', childId ? { childId } : undefined),
    verification: () => api.get<Record<string, unknown>[]>('/verification/pending'),
    dietRequests: (childId?: string) => api.get<Record<string, unknown>[]>('/diet-requests', childId ? { childId } : undefined),
    googleStatus: () => api.get<Record<string, unknown>>('/google/status'),
  },
  chat: {
    threads: () => api.get<ChatThread[]>('/chatbot'),
    open: (childId?: string, childName?: string) => api.post<ChatThread>('/chatbot/thread', { child_id: childId ?? null, child_name: childName ?? null }, { idempotent: false }),
    messages: (id: string) => api.get<ChatMessage[]>(`/chatbot/thread/${encodeURIComponent(id)}/messages`),
    send: (id: string, message: string) => api.post<ChatMessage>(`/chatbot/thread/${encodeURIComponent(id)}/messages`, { message, input_mode: 'text' }),
    status: () => api.get<Record<string, unknown>>('/ai/status'),
    clinical: (childId: string, message: string, history: ChatMessage[]) => api.post<ChatMessage>('/ai/chat', {
      child_id: childId, message, input_mode: 'text', history: history.slice(-6).map(m => ({ role: m.role, content: m.content.slice(0, 1800) })),
    }, { idempotent: false }),
  },
};
