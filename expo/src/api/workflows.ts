/** Typed, server-authoritative workflows. No patient data is persisted in this module. */
import type { ApiClient } from './client';
import type { Session } from '../data/domain';

export interface SessionNoteFields {
  mood?: string | null;
  attention_score?: number | null;
  communication_score?: number | null;
  motor_score?: number | null;
  behavior_score?: number | null;
  activities?: string[] | null;
  what_worked?: string | null;
  what_didnt_work?: string | null;
  homework?: string | null;
  observations?: string | null;
  progress_log?: string | null;
  tantrums_observed?: string | null;
  resolution_notes?: string | null;
  follow_up_required?: boolean | null;
  notes?: string | null;
  publish_to_parent: boolean;
}
export interface NotesDraftResponse { data: SessionNoteFields | null; draft_version: string }
export type SessionChangeKind = 'cancel' | 'reschedule';
export type StaffRole = 'therapist' | 'lead_therapist' | 'dietician' | 'clinical_psychologist';
export type CentreStatusAction = 'approve' | 'reject' | 'suspend' | 'reactivate';

const requireId = (value: string) => {
  if (!/^[a-f\d]{24}$/.test(value)) throw new Error('The record identifier is invalid. Reload the list.');
  return value;
};
const mealPart = (value: string) => {
  if (!value || value.length > 80 || value.includes('/') || value.includes('\\') || value.includes('?') || value.includes('#')) {
    throw new Error('Invalid meal identifier. Reload the current diet plan.');
  }
  return encodeURIComponent(value);
};
const text = (value: string, maximum: number, minimum = 1) => {
  const trimmed = value.trim();
  if (trimmed.length < minimum || trimmed.length > maximum) throw new Error(`Enter ${minimum}–${maximum} characters.`);
  return trimmed;
};
export function requireRevision(value: string | undefined): string {
  if (!value || value.length > 80) throw new Error('Server revision missing. Reload before editing to avoid overwriting changes.');
  return value;
}
export function checkedNotes(fields: SessionNoteFields): SessionNoteFields {
  if (typeof fields.publish_to_parent !== 'boolean') throw new Error('Choose whether to publish notes to the family.');
  const result: SessionNoteFields = { ...fields };
  for (const key of ['notes', 'what_worked', 'what_didnt_work', 'homework', 'observations', 'progress_log', 'tantrums_observed', 'resolution_notes'] as const) {
    if (result[key] !== null && result[key] !== undefined && (typeof result[key] !== 'string' || result[key]!.length > 10000)) {
      throw new Error(`${key.replace(/_/g, ' ')} exceeds 10,000 characters.`);
    }
  }
  if (result.mood && result.mood.length > 80) throw new Error('Mood exceeds 80 characters.');
  for (const key of ['attention_score','communication_score','motor_score','behavior_score'] as const) {
    const score = result[key];
    if (score !== null && score !== undefined && (!Number.isInteger(score) || score < 0 || score > 10)) {
      throw new Error(`${key.replace(/_/g, ' ')} must be an integer from 0–10.`);
    }
  }
  if (result.activities && (result.activities.length > 100 || result.activities.some(a => a.length > 1000))) throw new Error('Too many or oversized activities.');
  return result;
}

export type PaymentKind = 'session_fee' | 'subscription' | 'assessment_fee' | 'other';
export type PaymentStatus = 'pending' | 'paid' | 'failed' | 'refunded';
export interface PendingPaymentInput {
  parentId: string; childId?: string; amountRupees: string;
  kind: PaymentKind; notes?: string;
}
/** Exact decimal string to integer paise; never round binary floats for billing. */
export function parseINRPaise(raw: string): number {
  const value = raw.trim();
  if (!/^\d{1,7}(?:\.\d{1,2})?$/.test(value)) throw new Error('Use a positive INR amount with at most two decimals.');
  const [rupees, fraction = ''] = value.split('.');
  const paise = Number(rupees) * 100 + Number(fraction.padEnd(2,'0'));
  if (!Number.isSafeInteger(paise) || paise < 1 || paise > 100_000_000) {
    throw new Error('Amount must be between ₹0.01 and ₹10,00,000.');
  }
  return paise;
}
export const ALLOWED_MANUAL_TRANSITIONS: Record<PaymentStatus, readonly PaymentStatus[]> = {
  pending:['paid','failed'], failed:['pending'], paid:['refunded'], refunded:[],
};
export function assertManualPaymentTransition(previous: PaymentStatus, next: PaymentStatus): void {
  if (!Object.prototype.hasOwnProperty.call(ALLOWED_MANUAL_TRANSITIONS,previous) ||
      !Object.prototype.hasOwnProperty.call(ALLOWED_MANUAL_TRANSITIONS,next) ||
      !ALLOWED_MANUAL_TRANSITIONS[previous].includes(next)) {
    throw new Error('This payment state transition is not allowed. Reload the current status.');
  }
}

export function createWorkflows(client: Pick<ApiClient, 'get'|'post'|'patch'|'put'|'delete'>) {
  return {
    createPendingPayment: (input: PendingPaymentInput) => {
      const kind: PaymentKind[]=['session_fee','subscription','assessment_fee','other'];
      if (!kind.includes(input.kind)) throw new Error('Choose a valid billing category.');
      return client.post<Record<string,unknown>>('/payments', {
        parent_id: requireId(input.parentId),
        ...(input.childId ? {child_id:requireId(input.childId)} : {}),
        amount_paise:parseINRPaise(input.amountRupees), type:input.kind,
        currency:'INR', status:'pending',
        ...(input.notes?.trim() ? {notes:text(input.notes,5000)} : {}),
      });
    },
    reconcilePayment: (id:string, previous:PaymentStatus, next:PaymentStatus) => {
      assertManualPaymentTransition(previous,next);
      return client.patch<Record<string,unknown>>(`/payments/${requireId(id)}/status`, {status:next});
    },
    reviewVerification: (logId:string, status:'approved'|'rejected', remarks:string) => {
      if (!['approved','rejected'].includes(status)) throw new Error('Invalid verification decision.');
      // Backend expects the originating log_id, NOT the verification row's _id.
      return client.post<Record<string,unknown>>(`/verification/${requireId(logId)}`, {
        status, remarks:text(remarks,5000,0),
      }, {idempotent:false});
    },
    logMeal: (planId: string, mealId: string, notes: string) =>
      client.post<Record<string,unknown>>(`/diet-plans/${requireId(planId)}/meals/${mealPart(mealId)}/log`,
        {status:'completed',notes:text(notes,5000,0)}, {idempotent:false}),
    getDraft: (sid: string) => client.get<NotesDraftResponse>(`/sessions/${requireId(sid)}/note-draft`),
    getNotes: (sid: string) => client.get<{ data: SessionNoteFields | null }>(`/session-notes/${requireId(sid)}/notes`),
    saveDraft: (sid: string, fields: SessionNoteFields, version: string) =>
      client.put<{saved:boolean;draft_version:string}>(`/sessions/${requireId(sid)}/note-draft`, {
        ...checkedNotes(fields), expected_draft_version: requireRevision(version),
      }),
    deleteDraft: (sid: string, version: string) =>
      client.delete<{deleted:boolean}>(`/sessions/${requireId(sid)}/note-draft`, {ifMatch:requireRevision(version)}),
    submitNotes: (sid: string, fields: SessionNoteFields, editVersion: string, draftVersion: string) =>
      client.post<Session>(`/sessions/${requireId(sid)}/notes`, {
        ...checkedNotes(fields), expected_edit_version: requireRevision(editVersion), expected_draft_version: requireRevision(draftVersion),
      }, {idempotent:false}),
    editNotes: (sid: string, fields: SessionNoteFields, editVersion: string, draftVersion: string) =>
      client.patch<{data:Session}>(`/session-notes/${requireId(sid)}/notes`, {
        ...checkedNotes(fields), expected_edit_version: requireRevision(editVersion), expected_draft_version: requireRevision(draftVersion),
      }),
    updateSession: (sid: string, version: string, scheduledLocal: string, durationMin: number) => {
      if (!/^\d{4}-\d\d-\d\dT\d\d:\d\d$/.test(scheduledLocal)) throw new Error('Use centre-local date and time YYYY-MM-DDTHH:MM.');
      if (!Number.isInteger(durationMin) || durationMin < 15 || durationMin > 240) throw new Error('Duration must be 15–240 minutes.');
      return client.patch<Session>(`/sessions/${requireId(sid)}`, {
        scheduled_local:scheduledLocal, duration_min:durationMin, expected_edit_version:requireRevision(version),
        override_availability:false,
      });
    },
    cancelSession: (sid: string, version: string) =>
      client.delete<Session>(`/sessions/${requireId(sid)}`, {ifMatch:requireRevision(version)}),
    outcome: (sid: string, status: 'completed' | 'no_show', reason: string, version: string) =>
      client.post<Session>(`/sessions/${requireId(sid)}/outcome`, {
        status, reason:text(reason,2000), expected_edit_version:requireRevision(version),
      }, {idempotent:false}),
    requestChange: (sid: string, kind: SessionChangeKind, reason: string, requestedLocal?: string) => {
      if (kind === 'reschedule' && (!requestedLocal || !/^\d{4}-\d\d-\d\dT\d\d:\d\d$/.test(requestedLocal))) {
        throw new Error('Provide a centre-local date and time in YYYY-MM-DDTHH:MM format.');
      }
      return client.post<Record<string,unknown>>(`/sessions/${requireId(sid)}/change-requests`, {
        kind, reason: text(reason,2000), ...(kind==='reschedule' ? {requested_local:requestedLocal} : {}),
      }, {idempotent:false});
    },
    decideChange: (rid: string, status: 'accepted'|'declined', resolution: string) =>
      client.patch<Record<string,unknown>>(`/session-change-requests/${requireId(rid)}`, {status,resolution:text(resolution,2000)}),
    replyFeedback: (fid: string, reply: string) =>
      client.patch<Record<string,unknown>>(`/session-feedback/${requireId(fid)}/reply`, {reply:text(reply,2000)}),
    decideMembership: (rid: string, decision:'approve'|'reject', identityConfirmed:boolean, role?:'parent'|StaffRole) => {
      if (decision==='approve' && (!identityConfirmed || !role)) throw new Error('Verify the applicant identity and select their authorized role.');
      return client.post<{status:string;user_id?:string;invite_url?:string}>(`/centre/join-requests/${requireId(rid)}/decision`, {
        decision, identity_confirmed:decision==='approve' && identityConfirmed,
        ...(decision==='approve' ? {role} : {}),
      }, {idempotent:false});
    },
    transitionCentre: (cid: string, action: CentreStatusAction, reason?: string) => {
      const withReason = action==='reject'||action==='suspend';
      return client.post<Record<string,unknown>>(`/admin/centres/${requireId(cid)}/${action}`,
        withReason ? {reason:text(reason??'',1000,5)} : undefined, {idempotent:false});
    },
  };
}
