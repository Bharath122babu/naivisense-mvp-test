/**
 * Pure TypeScript domain specifications for the NaiviSense AI Clinical Workspace
 * and Persistent Care Assistant.
 *
 * Strictly runtime-free (zero React/React Native imports) for Node contract testing.
 */
import type { Role } from '../../data/domain';

export type AIGenerationStatusState =
  | 'idle'
  | 'generating'
  | 'completed'
  | 'failed'
  | 'cancelled';

export type AiDraftType =
  | 'therapy_plan'
  | 'home_plan_summary'
  | 'diet_summary'
  | 'reinforcement_activities'
  | 'insights'
  | 'home_plan'
  | 'diet_plan';

export interface AiCapabilitySpec {
  id: 'therapy_plan' | 'home_plan_summary' | 'diet_summary' | 'reinforcement_activities' | 'insights';
  endpoint: '/ai/therapy-plan' | '/ai/home-plan' | '/ai/diet-summary' | '/ai/reinforcement-activities' | '/ai/insights-v2';
  label: string;
  shortLabel: string;
  description: string;
  allowedRoles: readonly Role[];
}

export const AI_WORKSPACE_MAX_MESSAGE_LENGTH = 10000;

export const CLINICAL_AI_NOTICE = {
  title: 'Clinical Decision Support Only',
  message:
    'AI responses and structured drafts are preliminary support tools based on recorded child history and centre reference guidance. Never auto-approved; diagnoses, prescriptions, and care plan changes require licensed clinician review.',
} as const;

export const AI_CAPABILITIES: readonly AiCapabilitySpec[] = [
  {
    id: 'therapy_plan',
    endpoint: '/ai/therapy-plan',
    label: 'Therapy Plan Draft',
    shortLabel: 'Therapy Plan',
    description: 'Goals, interventions, frequency, safety considerations, and review criteria.',
    allowedRoles: ['therapist', 'center_head', 'lead_therapist'],
  },
  {
    id: 'home_plan_summary',
    endpoint: '/ai/home-plan',
    label: 'Home Support Summary',
    shortLabel: 'Home Summary',
    description: 'Caregiver-facing home routine draft with activities, safety notes, and monitoring cues.',
    allowedRoles: ['therapist', 'center_head'],
  },
  {
    id: 'diet_summary',
    endpoint: '/ai/diet-summary',
    label: 'Nutrition & Feeding Summary',
    shortLabel: 'Diet Summary',
    description: 'Allergy-grounded feeding considerations and safe nutrition notes.',
    allowedRoles: ['dietician', 'center_head', 'therapist'],
  },
  {
    id: 'reinforcement_activities',
    endpoint: '/ai/reinforcement-activities',
    label: 'Reinforcement Activities',
    shortLabel: 'Reinforcement',
    description: 'Target-aligned reinforcement ideas with materials, steps, and safety cues.',
    allowedRoles: ['therapist', 'center_head', 'lead_therapist'],
  },
  {
    id: 'insights',
    endpoint: '/ai/insights-v2',
    label: 'Progress Insights',
    shortLabel: 'Insights',
    description: 'Structured synthesis of recent observations, uncertainties, and review questions.',
    allowedRoles: ['therapist', 'center_head', 'lead_therapist'],
  },
] as const;

const WORKSPACE_ROLES: readonly Role[] = [
  'center_head',
  'therapist',
  'lead_therapist',
  'dietician',
  'clinical_psychologist',
];

const GENERAL_DRAFT_VIEW_ROLES: readonly Role[] = [
  'therapist',
  'center_head',
  'dietician',
  'lead_therapist',
];

export function canAccessClinicalAiWorkspace(role?: Role | string): boolean {
  return Boolean(role && WORKSPACE_ROLES.includes(role as Role));
}

export function canGenerateAiDrafts(role?: Role | string): boolean {
  return Boolean(role && GENERAL_DRAFT_VIEW_ROLES.includes(role as Role));
}

export function getAvailableAiCapabilities(role?: Role | string): AiCapabilitySpec[] {
  if (!role) return [];
  return AI_CAPABILITIES.filter((cap) => cap.allowedRoles.includes(role as Role));
}

/**
 * Matches FastAPI PATCH /ai/drafts/{i}/approve and plan-specific endpoints:
 * - home_plan & diet_plan drafts must be approved on their dedicated plan endpoints
 *   (and never approved inline via /ai/drafts/{id}/approve).
 * - Other pending AI drafts require therapist, lead_therapist, dietician, or center_head oversight.
 */
export function resolveAiDraftApprovalRoute(
  role: Role | string | undefined,
  draftType: string | undefined,
  status: string | undefined
): 'ai_draft' | 'child_home_plan' | 'child_diet_plan' | 'none' {
  if (status !== 'pending' || !role) return 'none';
  if (draftType === 'home_plan') {
    return role === 'therapist' || role === 'lead_therapist' ? 'child_home_plan' : 'none';
  }
  if (draftType === 'diet_plan') {
    return role === 'dietician' || role === 'therapist' ? 'child_diet_plan' : 'none';
  }
  if (GENERAL_DRAFT_VIEW_ROLES.includes(role as Role)) {
    return 'ai_draft';
  }
  return 'none';
}

export function draftTypeLabel(type?: string): string {
  switch (type) {
    case 'therapy_plan':
      return 'Therapy Plan Draft';
    case 'home_plan_summary':
      return 'Home Support Draft';
    case 'home_plan':
      return 'Home Plan Draft';
    case 'diet_summary':
      return 'Nutrition Summary Draft';
    case 'diet_plan':
      return 'Diet Plan Draft';
    case 'reinforcement_activities':
      return 'Reinforcement Activities';
    case 'insights':
      return 'Progress Insights';
    default:
      return (type || 'Clinical Draft').replace(/_/g, ' ');
  }
}

export interface FormattedDraftSection {
  key: string;
  title: string;
  paragraphs: string[];
  bullets: string[];
}

function formatEntryValue(item: unknown): string {
  if (typeof item === 'string') return item.trim();
  if (typeof item === 'number' || typeof item === 'boolean') return String(item);
  if (item && typeof item === 'object' && !Array.isArray(item)) {
    const obj = item as Record<string, unknown>;
    const title = obj.title || obj.name || obj.goal || obj.activity || obj.label || obj.criterion;
    const detail = obj.description || obj.summary || obj.rationale || obj.steps || obj.instructions || obj.safety || obj.frequency;
    const parts: string[] = [];
    if (typeof title === 'string' && title.trim()) parts.push(title.trim());
    if (typeof detail === 'string' && detail.trim()) {
      parts.push(detail.trim());
    } else if (Array.isArray(detail)) {
      const joined = detail.map((x) => (typeof x === 'string' ? x.trim() : '')).filter(Boolean).join('; ');
      if (joined) parts.push(joined);
    }
    if (parts.length > 0) return parts.join(' — ');
    return Object.entries(obj)
      .filter(([, val]) => val !== null && val !== undefined && String(val).trim() !== '')
      .map(([k, val]) => `${k.replace(/_/g, ' ')}: ${Array.isArray(val) ? val.join(', ') : String(val)}`)
      .join(' · ');
  }
  return '';
}

const SECTION_TITLE_MAP: Record<string, string> = {
  title: 'Draft Summary',
  summary: 'Clinical Summary',
  goals: 'Proposed Goals',
  interventions: 'Suggested Interventions',
  activities: 'Proposed Activities',
  frequency: 'Suggested Frequency',
  routine: 'Caregiver Routine',
  supporting_observations: 'Supporting Observations',
  uncertainty: 'Evidence Limitations & Uncertainty',
  next_review_questions: 'Questions for Clinical Review',
  measurable_outcomes: 'Measurable Outcomes',
  review_criteria: 'Review Criteria',
  monitoring_points: 'Monitoring Points',
  safety: 'Safety Considerations',
  safety_notes: 'Safety Considerations',
  allergies_considered: 'Allergies & Feeding Context Considered',
  recommendations: 'Recommendations',
  notes: 'Clinical Notes',
};

export function formatAiDraftSections(structured: unknown): FormattedDraftSection[] {
  if (!structured || typeof structured !== 'object' || Array.isArray(structured)) {
    return [];
  }
  const obj = structured as Record<string, unknown>;
  const sections: FormattedDraftSection[] = [];

  for (const [key, rawValue] of Object.entries(obj)) {
    if (rawValue === null || rawValue === undefined) continue;
    const title = SECTION_TITLE_MAP[key] ?? key.replace(/_/g, ' ').replace(/\b\w/g, (c) => c.toUpperCase());

    if (typeof rawValue === 'string') {
      const clean = rawValue.trim();
      if (!clean) continue;
      sections.push({ key, title, paragraphs: [clean], bullets: [] });
      continue;
    }

    if (typeof rawValue === 'number' || typeof rawValue === 'boolean') {
      sections.push({ key, title, paragraphs: [String(rawValue)], bullets: [] });
      continue;
    }

    if (Array.isArray(rawValue)) {
      const bullets = rawValue.map(formatEntryValue).filter(Boolean);
      if (bullets.length > 0) {
        sections.push({ key, title, paragraphs: [], bullets });
      }
      continue;
    }

    if (typeof rawValue === 'object') {
      const nestedBullets = Object.entries(rawValue as Record<string, unknown>)
        .map(([nk, nv]) => {
          const formatted = Array.isArray(nv)
            ? nv.map(formatEntryValue).filter(Boolean).join(', ')
            : formatEntryValue(nv);
          return formatted ? `${nk.replace(/_/g, ' ')}: ${formatted}` : '';
        })
        .filter(Boolean);
      if (nestedBullets.length > 0) {
        sections.push({ key, title, paragraphs: [], bullets: nestedBullets });
      }
    }
  }

  return sections;
}

export function validateAiMessageInput(text: string): { valid: boolean; error?: string } {
  const trimmed = text.trim();
  if (!trimmed) return { valid: false, error: 'Enter a clinical question or instruction.' };
  if (trimmed.length > AI_WORKSPACE_MAX_MESSAGE_LENGTH) {
    return {
      valid: false,
      error: `Message must be ${AI_WORKSPACE_MAX_MESSAGE_LENGTH} characters or fewer.`,
    };
  }
  return { valid: true };
}
