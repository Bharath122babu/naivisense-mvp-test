/** Backend route map. Compare with Flutter /data/repositories and FastAPI routers. */
export const paths = {
  auth: { login: '/auth/login', refresh: '/auth/refresh', me: '/auth/me', logout: '/auth/logout',
    logoutAll: '/auth/logout-all', forgot: '/auth/forgot-password', reset: '/auth/reset-password',
    verifyEmail: '/auth/verify-email', changePassword: '/auth/change-password',
    acceptInvite: '/auth/accept-invite', joinRequest: '/auth/join-requests', joinStatus: '/auth/join-status' },
  children: '/children', sessions: '/sessions', assessments: '/assessments',
  plans: { home: '/home-plans', diet: '/diet-plans' },
  clinical: { alerts: '/alerts', goals: '/goals', concerns: '/concerns', reviews: '/reviews',
    feedback: '/session-feedback', followups: '/session-follow-ups', changes: '/session-change-requests',
    verification: '/verification/pending' },
  users: '/users', attendance: '/attendance', videos: '/videos', payments: '/payments',
  notifications: '/notifications', dietRequests: '/diet-requests',
  chat: { threads: '/chatbot', createThread: '/chatbot/thread', ai: '/ai/chat', status: '/ai/status', drafts: '/ai/drafts' },
  aiReferences: '/knowledge-jobs', centre: '/centre', centerRequests: '/centre/join-requests',
  settings: '/settings', reports: '/reports/progress', google: '/google', admin: '/admin',
} as const;
