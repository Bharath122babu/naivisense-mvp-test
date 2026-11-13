/**
 * Centralized Application Navigation & Route Authorization Configuration
 *
 * Pure TypeScript module (zero React Native runtime imports) serving as the
 * single source of truth for:
 * - Mobile bottom navigation tabs per role (<= 5 items)
 * - Tablet & Desktop structured sidebar navigation sections per role
 * - Mobile `More` directory menu groups per role
 * - Route RBAC guards matching FastAPI backend endpoint authorization
 * - Contextual header titles/subtitles, active tab highlighting, and safe-back fallbacks
 */

import type { Role } from '../data/domain';
import type { IconName } from '../components/iconNames';

export interface NavLink {
  label: string;
  href: string;
  icon: IconName;
  description?: string;
}

export interface SidebarGroup {
  id: string;
  title: string;
  items: NavLink[];
}

export interface RouteHeaderMeta {
  title: string;
  subtitle?: string;
  detailRoute: boolean;
  showBackOnDesktop: boolean;
  activeNavHref: string;
  fallbackBackHref: string;
  allowedRoles: readonly Role[];
}

interface CatalogNavItem {
  id: string;
  section: 'overview' | 'care' | 'operations';
  label: string;
  roleLabels?: Partial<Record<Role, string>>;
  description: string;
  href: string;
  icon: IconName;
  roles: readonly Role[];
}

interface RouteRule {
  pattern: RegExp;
  exactPath?: string;
  allowedRoles: readonly Role[];
  title: string;
  subtitle?: string;
  roleTitles?: Partial<Record<Role, string>>;
  roleSubtitles?: Partial<Record<Role, string>>;
  detailRoute: boolean;
  showBackOnDesktop: boolean;
  activeNavHref: string;
  mobileFallbackHref: string;
  fallbackBackHref: string;
}

export const ALL_ROLES: readonly Role[] = [
  'parent',
  'therapist',
  'lead_therapist',
  'center_head',
  'dietician',
  'clinical_psychologist',
  'platform_admin',
] as const;

export const CENTRE_ROLES: readonly Role[] = [
  'parent',
  'therapist',
  'lead_therapist',
  'center_head',
  'dietician',
  'clinical_psychologist',
] as const;

export const ROLE_PORTAL_SUBTITLES: Record<Role, string> = {
  parent: 'Family Care Portal',
  therapist: 'Clinical Therapy Portal',
  lead_therapist: 'Clinical Supervision',
  center_head: 'Centre Operations',
  dietician: 'Nutrition & Dietetics',
  clinical_psychologist: 'Psychological Care',
  platform_admin: 'Platform Governance',
};

/**
 * Primary bottom-bar tabs for mobile viewports (`width < layout.tabletBreakpoint`).
 * Strictly <= 5 items per role.
 */
export const ROLE_PRIMARY_NAV: Record<Role, NavLink[]> = {
  parent: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Sessions', href: '/(app)/sessions', icon: 'calendar' },
    { label: 'Chat', href: '/(app)/chat', icon: 'chat' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  therapist: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Sessions', href: '/(app)/sessions', icon: 'calendar' },
    { label: 'Clinical', href: '/(app)/workspace', icon: 'activity' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  lead_therapist: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Sessions', href: '/(app)/sessions', icon: 'calendar' },
    { label: 'Reviews', href: '/(app)/reviews', icon: 'reviews' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  center_head: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'AI Workspace', href: '/(app)/workspace', icon: 'workspace' },
    { label: 'Reviews', href: '/(app)/reviews', icon: 'reviews' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  dietician: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Diet Plans', href: '/(app)/workspace', icon: 'diet' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  clinical_psychologist: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Assessments', href: '/(app)/workspace', icon: 'file-text' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  platform_admin: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Centres', href: '/(app)/centres', icon: 'centres' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
};

/**
 * Authoritative navigation catalog shared between the Tablet/Desktop Sidebar
 * and Mobile `More` directory screen so RBAC rules cannot diverge.
 */
const SIDEBAR_AND_MORE_CATALOG: readonly CatalogNavItem[] = [
  // Overview & Account
  {
    id: 'home',
    section: 'overview',
    label: 'Home',
    description: 'Role dashboard and daily priorities',
    href: '/(app)',
    icon: 'home',
    roles: ALL_ROLES,
  },
  {
    id: 'profile',
    section: 'overview',
    label: 'My Profile',
    description: 'Personal details and account security',
    href: '/(app)/profile',
    icon: 'user',
    roles: ALL_ROLES,
  },
  {
    id: 'notifications',
    section: 'overview',
    label: 'Notifications',
    description: 'Centre announcements, session updates, and alerts',
    href: '/(app)/notifications',
    icon: 'bell',
    roles: ALL_ROLES,
  },

  // Care & Clinical Workflows
  {
    id: 'children',
    section: 'care',
    label: 'Children Directory',
    description: 'View and manage enrolled child care records',
    href: '/(app)/children',
    icon: 'users',
    roles: CENTRE_ROLES,
  },
  {
    id: 'sessions',
    section: 'care',
    label: 'Sessions',
    description: 'Scheduled therapy sessions and attendance logs',
    href: '/(app)/sessions',
    icon: 'calendar',
    roles: CENTRE_ROLES,
  },
  {
    id: 'calendar',
    section: 'care',
    label: 'Calendar & Sync',
    description: 'Clinical agenda, scheduling, and Google Calendar sync',
    href: '/(app)/calendar',
    icon: 'calendar',
    roles: CENTRE_ROLES,
  },
  {
    id: 'chat',
    section: 'care',
    label: 'Care Assistant',
    description: 'Guided care threads and clinical AI assistant',
    href: '/(app)/chat',
    icon: 'chat',
    roles: CENTRE_ROLES,
  },
  {
    id: 'workspace',
    section: 'care',
    label: 'AI Workspace',
    roleLabels: {
      therapist: 'Clinical Workspace',
      dietician: 'AI Diet Plans',
      clinical_psychologist: 'AI Assessments',
    },
    description: 'Clinical assistance, reference retrieval, and care workflows',
    href: '/(app)/workspace',
    icon: 'workspace',
    roles: ['center_head', 'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'],
  },
  {
    id: 'reviews',
    section: 'care',
    label: 'Reviews & Feedback',
    description: 'Session feedback, follow-up actions, and family responses',
    href: '/(app)/reviews',
    icon: 'reviews',
    roles: ['parent', 'therapist', 'lead_therapist', 'center_head'],
  },
  {
    id: 'concerns',
    section: 'care',
    label: 'Clinical Concerns',
    description: 'Review, supervise, and resolve caregiver and therapy concerns',
    href: '/(app)/concerns',
    icon: 'alert-circle',
    roles: ['parent', 'center_head', 'therapist', 'lead_therapist', 'clinical_psychologist'],
  },
  {
    id: 'videos',
    section: 'care',
    label: 'Clinical Videos',
    description: 'Authorised protected therapy observation recordings',
    href: '/(app)/videos',
    icon: 'video',
    roles: CENTRE_ROLES,
  },
  {
    id: 'verification',
    section: 'care',
    label: 'Verifications',
    description: 'Supervisory sign-off and milestone verification',
    href: '/(app)/verification',
    icon: 'shield',
    roles: ['center_head', 'therapist', 'lead_therapist'],
  },
  {
    id: 'diet_requests',
    section: 'care',
    label: 'Diet Requests',
    description: 'Diet consultation requests and meal planning',
    href: '/(app)/diet/requests',
    icon: 'diet',
    roles: ['center_head', 'therapist', 'lead_therapist', 'dietician'],
  },
  {
    id: 'consent',
    section: 'care',
    label: 'Parent Consent',
    description: 'Digital consent, permissions, and guardian verification',
    href: '/(app)/consent',
    icon: 'lock',
    roles: ['parent', 'center_head', 'lead_therapist', 'therapist', 'dietician', 'clinical_psychologist', 'platform_admin'],
  },
  {
    id: 'reminders',
    section: 'care',
    label: 'Smart Reminders',
    description: 'Notification preferences, reminder timeline, and clinical SLA escalation',
    href: '/(app)/reminders',
    icon: 'bell',
    roles: ALL_ROLES,
  },

  // Centre & Platform Operations
  {
    id: 'centres',
    section: 'operations',
    label: 'Partner Centres',
    description: 'Tenant management and partner centre approvals',
    href: '/(app)/centres',
    icon: 'centres',
    roles: ['platform_admin'],
  },
  {
    id: 'centre',
    section: 'operations',
    label: 'Centre Profile',
    description: 'Operating details, address, and centre configuration',
    href: '/(app)/centre',
    icon: 'centres',
    roles: ['center_head'],
  },
  {
    id: 'team',
    section: 'operations',
    label: 'Team & Specialists',
    description: 'Directory of therapists, psychologists, and clinicians',
    href: '/(app)/team',
    icon: 'users',
    roles: ['center_head'],
  },
  {
    id: 'members',
    section: 'operations',
    label: 'Members & Invites',
    description: 'Staff and family invitations, resends, and roster access',
    href: '/(app)/members',
    icon: 'users',
    roles: ['center_head'],
  },
  {
    id: 'enrollments',
    section: 'operations',
    label: 'Manage Enrolments',
    description: 'Search, deactivate, or restore child and staff records',
    href: '/(app)/enrollments',
    icon: 'file-text',
    roles: ['center_head'],
  },
  {
    id: 'join_requests',
    section: 'operations',
    label: 'Join Requests',
    description: 'Review pending parent and specialist join requests',
    href: '/(app)/join-requests',
    icon: 'users',
    roles: ['center_head'],
  },
  {
    id: 'payments',
    section: 'operations',
    label: 'Payments & Billing',
    description: 'Invoice records and parent payment tracking',
    href: '/(app)/payments',
    icon: 'credit-card',
    roles: ['parent', 'center_head'],
  },
  {
    id: 'reference_jobs',
    section: 'operations',
    label: 'AI Knowledge Jobs',
    description: 'Clinical reference ingestion and vector status',
    href: '/(app)/reference-jobs',
    icon: 'activity',
    roles: ['center_head'],
  },
  {
    id: 'audit',
    section: 'operations',
    label: 'Audit & History',
    description: 'Clinical record revision history and security audit trail',
    href: '/(app)/audit',
    icon: 'shield',
    roles: ['center_head', 'lead_therapist', 'therapist', 'dietician', 'clinical_psychologist', 'platform_admin'],
  },
  {
    id: 'offline_drafts',
    section: 'operations',
    label: 'Offline Drafts & Sync',
    description: 'Local persistence, synchronization queue, and conflict resolution',
    href: '/(app)/offline-drafts',
    icon: 'refresh',
    roles: ALL_ROLES,
  },
];

function mapCatalogItems(role: Role, items: readonly CatalogNavItem[]): NavLink[] {
  return items
    .filter((item) => item.roles.includes(role))
    .map((item) => ({
      label: item.roleLabels?.[role] ?? item.label,
      description: item.description,
      href: item.href,
      icon: item.icon,
    }));
}

/**
 * Grouped sidebar sections rendered on Tablet & Desktop viewports (`width >= 768`).
 */
export function getSidebarGroupsForRole(role: Role): SidebarGroup[] {
  const overview = mapCatalogItems(
    role,
    SIDEBAR_AND_MORE_CATALOG.filter((item) => item.section === 'overview')
  );
  const care = mapCatalogItems(
    role,
    SIDEBAR_AND_MORE_CATALOG.filter((item) => item.section === 'care')
  );
  const operations = mapCatalogItems(
    role,
    SIDEBAR_AND_MORE_CATALOG.filter((item) => item.section === 'operations')
  );

  const groups: SidebarGroup[] = [{ id: 'overview', title: 'Overview', items: overview }];
  if (care.length > 0) {
    groups.push({ id: 'care', title: 'Care & Clinical', items: care });
  }
  if (operations.length > 0) {
    groups.push({
      id: 'operations',
      title: role === 'platform_admin' ? 'Platform Governance' : 'Centre Operations',
      items: operations,
    });
  }
  return groups;
}

/**
 * Grouped directory rendered by `app/(app)/more.tsx`.
 * Excludes `Home` because `Home` is always pinned as the first tab in the bottom bar.
 */
export function getMoreMenuGroupsForRole(role: Role): SidebarGroup[] {
  const account = mapCatalogItems(
    role,
    SIDEBAR_AND_MORE_CATALOG.filter(
      (item) => item.section === 'overview' && item.id !== 'home'
    )
  );
  const care = mapCatalogItems(
    role,
    SIDEBAR_AND_MORE_CATALOG.filter((item) => item.section === 'care')
  );
  const operations = mapCatalogItems(
    role,
    SIDEBAR_AND_MORE_CATALOG.filter((item) => item.section === 'operations')
  );

  const groups: SidebarGroup[] = [{ id: 'account', title: 'Account & Alerts', items: account }];
  if (care.length > 0) {
    groups.push({ id: 'care', title: 'Care & Clinical', items: care });
  }
  if (operations.length > 0) {
    groups.push({
      id: 'operations',
      title: role === 'platform_admin' ? 'Platform Governance' : 'Centre Operations',
      items: operations,
    });
  }
  return groups;
}

/**
 * Normalizes Expo Router pathnames and `/(app)/...` href strings into a comparable canonical route path:
 * - `'/(app)'` -> `'/'`
 * - `'/(app)/children/'` -> `'/children'`
 * - `'/members/index'` -> `'/members'`
 */
export function normalizeAppPath(rawPath: string): string {
  const strippedQuery = ((rawPath || '').split(/[?#]/)[0] ?? '').trim();
  if (!strippedQuery) return '/';

  let normalized = strippedQuery.replace(/^\/\(app\)(?=\/|$)/, '');
  if (!normalized || normalized === '/') return '/';

  if (!normalized.startsWith('/')) {
    normalized = `/${normalized}`;
  }
  normalized = normalized.replace(/\/+$/, '');
  if (normalized === '/index') return '/';
  normalized = normalized.replace(/\/index$/, '');
  return normalized || '/';
}

/**
 * Exhaustive route table covering every screen under `app/(app)`.
 * Static routes (`child/new`, `session/new`, etc.) are listed before dynamic `[id]` patterns.
 */
const ROUTE_RULES: readonly RouteRule[] = [
  {
    pattern: /^\/$/,
    exactPath: '/',
    allowedRoles: ALL_ROLES,
    title: 'NaiviSense',
    roleSubtitles: ROLE_PORTAL_SUBTITLES,
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)',
    mobileFallbackHref: '/(app)',
    fallbackBackHref: '/(app)',
  },
  {
    pattern: /^\/more$/,
    exactPath: '/more',
    allowedRoles: ALL_ROLES,
    title: 'More',
    subtitle: 'Clinical Tools & Directory',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/more',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)',
  },
  {
    pattern: /^\/notifications$/,
    exactPath: '/notifications',
    allowedRoles: ALL_ROLES,
    title: 'Notifications',
    subtitle: 'Centre Alerts & Updates',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/notifications',
    mobileFallbackHref: '',
    fallbackBackHref: '/(app)',
  },
  {
    pattern: /^\/profile$/,
    exactPath: '/profile',
    allowedRoles: ALL_ROLES,
    title: 'My Profile',
    subtitle: 'Account & Security',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/profile',
    mobileFallbackHref: '',
    fallbackBackHref: '/(app)',
  },
  {
    pattern: /^\/centres$/,
    exactPath: '/centres',
    allowedRoles: ['platform_admin'],
    title: 'Partner Centres',
    subtitle: 'Tenant Directory & Approvals',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/centres',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)',
  },
  {
    pattern: /^\/children$/,
    exactPath: '/children',
    allowedRoles: CENTRE_ROLES,
    title: 'Children',
    subtitle: 'Care Directory',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/children',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)',
  },
  {
    pattern: /^\/child\/new$/,
    exactPath: '/child/new',
    allowedRoles: ['center_head'],
    title: 'Child Enrolment',
    subtitle: 'Centre Registration',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/children',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/children',
  },
  {
    pattern: /^\/child\/[^/]+$/,
    allowedRoles: CENTRE_ROLES,
    title: 'Child Record',
    subtitle: 'Clinical Profile',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/children',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/children',
  },
  {
    pattern: /^\/admin-child\/[^/]+$/,
    allowedRoles: ['center_head'],
    title: 'Clinical Summary',
    subtitle: 'Facility Oversight',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/children',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/children',
  },
  {
    pattern: /^\/report\/[^/]+$/,
    allowedRoles: CENTRE_ROLES,
    title: 'Progress Report',
    subtitle: 'Clinical Outcomes',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/children',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/children',
  },
  {
    pattern: /^\/assessment\/new$/,
    exactPath: '/assessment/new',
    allowedRoles: ['therapist'],
    title: 'New Assessment',
    subtitle: 'Developmental Evaluation',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/children',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/children',
  },
  {
    pattern: /^\/assessment\/[^/]+$/,
    allowedRoles: CENTRE_ROLES,
    title: 'Assessment Report',
    subtitle: 'Domain Breakdown',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/children',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/children',
  },
  {
    pattern: /^\/sessions$/,
    exactPath: '/sessions',
    allowedRoles: CENTRE_ROLES,
    title: 'Sessions',
    subtitle: 'Therapy Appointments',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/sessions',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)',
  },
  {
    pattern: /^\/session\/new$/,
    exactPath: '/session/new',
    allowedRoles: ['center_head', 'therapist'],
    title: 'Schedule Session',
    subtitle: 'New Clinical Booking',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/sessions',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/sessions',
  },
  {
    pattern: /^\/session\/[^/]+$/,
    allowedRoles: CENTRE_ROLES,
    title: 'Therapy Session',
    subtitle: 'Appointment Details',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/sessions',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/sessions',
  },
  {
    pattern: /^\/calendar$/,
    exactPath: '/calendar',
    allowedRoles: CENTRE_ROLES,
    title: 'Calendar & Sync',
    subtitle: 'Clinical Schedule',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/calendar',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/chat$/,
    exactPath: '/chat',
    allowedRoles: CENTRE_ROLES,
    title: 'Care Assistant',
    subtitle: 'Guided AI Care Threads',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/chat',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)',
  },
  {
    pattern: /^\/workspace$/,
    exactPath: '/workspace',
    allowedRoles: ['center_head', 'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'],
    title: 'AI Workspace',
    roleTitles: {
      therapist: 'Clinical Workspace',
      lead_therapist: 'Clinical Workspace',
      center_head: 'AI Workspace',
      dietician: 'Diet Plans',
      clinical_psychologist: 'Assessments',
    },
    subtitle: 'Clinical Intelligence',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/workspace',
    mobileFallbackHref: '/(app)/workspace',
    fallbackBackHref: '/(app)',
  },
  {
    pattern: /^\/reviews$/,
    exactPath: '/reviews',
    allowedRoles: ['parent', 'therapist', 'lead_therapist', 'center_head'],
    title: 'Reviews & Feedback',
    subtitle: 'Family & Clinical Notes',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/reviews',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/concerns$/,
    exactPath: '/concerns',
    allowedRoles: ['parent', 'therapist', 'lead_therapist', 'center_head', 'clinical_psychologist'],
    title: 'Clinical Concerns',
    subtitle: 'Care Escalation Queue',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/concerns',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/videos$/,
    exactPath: '/videos',
    allowedRoles: CENTRE_ROLES,
    title: 'Clinical Videos',
    subtitle: 'Authorised Recordings',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/videos',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/video\/[^/]+$/,
    allowedRoles: CENTRE_ROLES,
    title: 'Observation Video',
    subtitle: 'Protected Clinical Stream',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/videos',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/videos',
  },
  {
    pattern: /^\/verification$/,
    exactPath: '/verification',
    allowedRoles: ['center_head', 'therapist', 'lead_therapist'],
    title: 'Verifications',
    subtitle: 'Supervisory Sign-Off',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/verification',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/diet\/requests$/,
    exactPath: '/diet/requests',
    allowedRoles: ['center_head', 'therapist', 'lead_therapist', 'dietician'],
    title: 'Diet Requests',
    subtitle: 'Nutritional Consultations',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/diet/requests',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/diet\/new$/,
    exactPath: '/diet/new',
    allowedRoles: ['therapist', 'dietician'],
    title: 'Author Diet Plan',
    subtitle: 'Nutrition Prescription',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/diet/requests',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/diet/requests',
  },
  {
    pattern: /^\/centre$/,
    exactPath: '/centre',
    allowedRoles: ['center_head'],
    title: 'Centre Profile',
    subtitle: 'Facility Details & Setup',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/centre',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/team$/,
    exactPath: '/team',
    allowedRoles: ['center_head'],
    title: 'Team & Specialists',
    subtitle: 'Clinical Staff Directory',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/team',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/enrollments$/,
    exactPath: '/enrollments',
    allowedRoles: ['center_head'],
    title: 'Manage Enrolments',
    subtitle: 'Active & Restorable Records',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/enrollments',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/join-requests$/,
    exactPath: '/join-requests',
    allowedRoles: ['center_head'],
    title: 'Join Requests',
    subtitle: 'Membership Applications',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/join-requests',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/members$/,
    exactPath: '/members',
    allowedRoles: ['center_head'],
    title: 'Members & Invites',
    subtitle: 'Access & Credentials',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/members',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/members\/new$/,
    exactPath: '/members/new',
    allowedRoles: ['center_head'],
    title: 'Enrol Member',
    subtitle: 'Invite Clinician or Family',
    detailRoute: true,
    showBackOnDesktop: true,
    activeNavHref: '/(app)/members',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/members',
  },
  {
    pattern: /^\/payments$/,
    exactPath: '/payments',
    allowedRoles: ['parent', 'center_head'],
    title: 'Payments & Billing',
    subtitle: 'Invoices & Transactions',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/payments',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/reference-jobs$/,
    exactPath: '/reference-jobs',
    allowedRoles: ['center_head'],
    title: 'AI Knowledge Jobs',
    subtitle: 'Reference Document Indexing',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/reference-jobs',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/audit$/,
    exactPath: '/audit',
    allowedRoles: ['center_head', 'lead_therapist', 'therapist', 'dietician', 'clinical_psychologist', 'platform_admin'],
    title: 'Audit & History',
    subtitle: 'Clinical Record Trail',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/audit',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/consent$/,
    exactPath: '/consent',
    allowedRoles: ['parent', 'center_head', 'lead_therapist', 'therapist', 'dietician', 'clinical_psychologist', 'platform_admin'],
    title: 'Parent Consent',
    subtitle: 'Permissions & Guardian Verification',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/consent',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/offline-drafts$/,
    exactPath: '/offline-drafts',
    allowedRoles: ALL_ROLES,
    title: 'Offline Drafts & Sync',
    subtitle: 'Local Persistence & Conflict Resolution',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/offline-drafts',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
  {
    pattern: /^\/reminders$/,
    exactPath: '/reminders',
    allowedRoles: ALL_ROLES,
    title: 'Smart Reminders',
    subtitle: 'Preferences & Clinical Escalations',
    detailRoute: false,
    showBackOnDesktop: false,
    activeNavHref: '/(app)/reminders',
    mobileFallbackHref: '/(app)/more',
    fallbackBackHref: '/(app)/more',
  },
];

function findRouteRule(pathname: string): RouteRule | undefined {
  const norm = normalizeAppPath(pathname);
  const exact = ROUTE_RULES.find((r) => r.exactPath === norm);
  if (exact) return exact;
  return ROUTE_RULES.find((r) => r.pattern.test(norm));
}

export function canRoleAccessPath(role: Role | undefined, pathname: string): boolean {
  if (!role) return false;
  const rule = findRouteRule(pathname);
  if (!rule) return true;
  return rule.allowedRoles.includes(role);
}

export function isRouteActive(targetHref: string, pathname: string): boolean {
  return normalizeAppPath(targetHref) === normalizeAppPath(pathname);
}

export function isPrimaryNavPathForRole(role: Role, pathname: string): boolean {
  const norm = normalizeAppPath(pathname);
  const primary = ROLE_PRIMARY_NAV[role] ?? ROLE_PRIMARY_NAV.parent;
  return primary.some((link) => normalizeAppPath(link.href) === norm);
}

export function resolveActiveNavHref(
  role: Role,
  pathname: string,
  availableHrefs: readonly string[]
): string {
  const norm = normalizeAppPath(pathname);
  const exact = availableHrefs.find((href) => normalizeAppPath(href) === norm);
  if (exact) return exact;

  const rule = findRouteRule(norm);
  if (rule) {
    if (availableHrefs.includes(rule.activeNavHref)) {
      return rule.activeNavHref;
    }
    if (rule.mobileFallbackHref && availableHrefs.includes(rule.mobileFallbackHref)) {
      return rule.mobileFallbackHref;
    }
  }
  return '';
}

export function resolveRouteHeaderMeta(role: Role, pathname: string): RouteHeaderMeta {
  const rule = findRouteRule(pathname);
  if (!rule) {
    return {
      title: 'NaiviSense',
      subtitle: ROLE_PORTAL_SUBTITLES[role] ?? 'Clinical Care',
      detailRoute: true,
      showBackOnDesktop: true,
      activeNavHref: '',
      fallbackBackHref: '/(app)',
      allowedRoles: ALL_ROLES,
    };
  }
  return {
    title: rule.roleTitles?.[role] ?? rule.title,
    subtitle: rule.roleSubtitles?.[role] ?? rule.subtitle,
    detailRoute: rule.detailRoute,
    showBackOnDesktop: rule.showBackOnDesktop,
    activeNavHref: rule.activeNavHref,
    fallbackBackHref: rule.fallbackBackHref,
    allowedRoles: rule.allowedRoles,
  };
}

export function resolveSafeBackHref(pathname: string, role?: Role): string {
  const rule = findRouteRule(pathname);
  if (!rule) return '/(app)';
  if (role && !canRoleAccessPath(role, rule.fallbackBackHref)) {
    return '/(app)';
  }
  return rule.fallbackBackHref;
}
