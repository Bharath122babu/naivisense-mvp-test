/**
 * Pure TypeScript specifications for the NaiviSense Notification Centre.
 * Matches backend Notification schema (`read: boolean`, real `type` values, and RBAC deep links).
 * Zero React/Native runtime imports so all logic is verified in Node contract suites.
 */
import type { Notice, Role } from '../../data/domain';
import type { IconName } from '../iconNames';

export type NotificationCategoryKey = 'all' | 'sessions' | 'clinical' | 'reviews' | 'general';
export type NotificationReadFilter = 'all' | 'unread' | 'read';

export interface NotificationCategoryMeta {
  key: Exclude<NotificationCategoryKey, 'all'>;
  label: string;
  icon: IconName;
  tone: 'blue' | 'teal' | 'amber' | 'red' | 'neutral';
}

export type NotificationDeepLinkTarget =
  | {
      pathname: '/(app)/session/[id]';
      params: { id: string };
      actionLabel: string;
    }
  | {
      pathname: '/(app)/child/[id]';
      params: { id: string; tab?: string };
      actionLabel: string;
    }
  | {
      pathname: '/(app)/centres';
      params?: undefined;
      actionLabel: string;
    };

const OBJECT_ID_RE = /^[a-f\d]{24}$/i;

/**
 * Critical backend parity helper:
 * FastAPI Notification serializes column `read: bool` (not `is_read` or `read_at`).
 * Check `read` first, falling back to legacy aliases only if present.
 */
export function isNotificationRead(notice: Pick<Notice, 'read' | 'is_read' | 'read_at'>): boolean {
  if (typeof notice.read === 'boolean') return notice.read;
  if (typeof notice.is_read === 'boolean') return notice.is_read;
  return Boolean(notice.read_at);
}

export function countUnreadNotifications(items: readonly Notice[]): number {
  let count = 0;
  for (const item of items) {
    if (!isNotificationRead(item)) count++;
  }
  return count;
}

export function classifyNotification(notice: Pick<Notice, 'type'>): NotificationCategoryMeta {
  const kind = String(notice.type || 'general').trim().toLowerCase();
  if (
    kind === 'session' ||
    kind === 'session_reminder' ||
    kind === 'session_change' ||
    kind === 'session_follow_up'
  ) {
    return {
      key: 'sessions',
      label: kind === 'session_reminder' ? 'Reminder' : 'Session Update',
      icon: 'calendar',
      tone: 'blue',
    };
  }
  if (kind === 'alert' || kind === 'concern') {
    return {
      key: 'clinical',
      label: kind === 'alert' ? 'Clinical Alert' : 'Concern',
      icon: 'alert-triangle',
      tone: kind === 'alert' ? 'red' : 'amber',
    };
  }
  if (kind === 'review_published' || kind === 'session_feedback') {
    return {
      key: 'reviews',
      label: kind === 'review_published' ? 'Progress Review' : 'Feedback',
      icon: 'reviews',
      tone: 'teal',
    };
  }
  return {
    key: 'general',
    label: 'Centre Notice',
    icon: 'bell',
    tone: 'neutral',
  };
}

export function filterNotifications(
  items: readonly Notice[],
  filters: {
    status: NotificationReadFilter;
    category: NotificationCategoryKey;
  }
): Notice[] {
  return items.filter((item) => {
    const read = isNotificationRead(item);
    if (filters.status === 'unread' && read) return false;
    if (filters.status === 'read' && !read) return false;
    if (filters.category !== 'all') {
      const cat = classifyNotification(item);
      if (cat.key !== filters.category) return false;
    }
    return true;
  });
}

/**
 * Resolves a safe destination screen from Notification.data while honoring strict ObjectId format
 * and role-based route authorization. Returns null when the notice has no actionable route.
 */
export function resolveNotificationTarget(
  notice: Pick<Notice, 'type' | 'data'>,
  role?: Role | string
): NotificationDeepLinkTarget | null {
  if (!role) return null;
  const payload =
    notice.data && typeof notice.data === 'object' && !Array.isArray(notice.data)
      ? notice.data
      : {};
  const sessionId = typeof payload.session_id === 'string' ? payload.session_id.trim() : '';
  const childId = typeof payload.child_id === 'string' ? payload.child_id.trim() : '';
  const kind = String(notice.type || 'general').trim().toLowerCase();

  if (role === 'platform_admin') {
    return null;
  }

  if (OBJECT_ID_RE.test(sessionId)) {
    return {
      pathname: '/(app)/session/[id]',
      params: { id: sessionId },
      actionLabel: 'Open Session',
    };
  }

  if (OBJECT_ID_RE.test(childId)) {
    if (kind === 'alert' || kind === 'concern') {
      return {
        pathname: '/(app)/child/[id]',
        params: { id: childId, tab: 'observations_alerts' },
        actionLabel: 'Review Note',
      };
    }
    if (kind === 'review_published') {
      return {
        pathname: '/(app)/child/[id]',
        params: { id: childId, tab: 'progress' },
        actionLabel: 'View Review',
      };
    }
    return {
      pathname: '/(app)/child/[id]',
      params: { id: childId, tab: 'overview' },
      actionLabel: 'Open Child Record',
    };
  }

  return null;
}
