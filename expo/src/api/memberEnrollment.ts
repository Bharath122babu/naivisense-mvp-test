/**
 * Port of the non-file portions of Flutter parent/therapist enrollment.
 * Source: parent_enrollment_screen.dart, therapist_enrollment_wizard_screen.dart.
 * Authority: backend/app/contracts.py StaffEnrollment and routers/users.py.
 * No password is accepted: production users receive a private, single-use invite.
 */
export type MemberRole = 'parent' | 'therapist' | 'lead_therapist' | 'dietician' | 'clinical_psychologist';
export type ClinicalRole = Exclude<MemberRole, 'parent'>;
export interface MemberBase { name: string; phone: string; email: string }
export interface AvailabilitySlot { day: number; from_time: string; to_time: string; mode: 'online' | 'offline' }
export interface StaffFields {
  qualification: string; yearsExperience: string; licenseNumber: string;
  certifications: string; conditions: string; methods: string; ageGroups: string;
  workplaceType: string; organizationName: string; duration: string;
  slots: AvailabilitySlot[];
}
export interface EnrollmentDraft extends MemberBase { role: MemberRole; staff?: StaffFields }
const VALID_ROLES: MemberRole[] = ['parent', 'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'];
const HHMM = /^(?:[01]\d|2[0-3]):[0-5]\d$/;

export function normalizeMemberPhone(input: string): string {
  let clean = input.trim().replace(/[\s()\-]/g, '');
  if (/^[6-9]\d{9}$/.test(clean)) clean = '+91' + clean;
  else if (/^91[6-9]\d{9}$/.test(clean)) clean = '+' + clean;
  if (!/^\+[1-9]\d{9,14}$/.test(clean)) throw new Error('Enter a full international number, e.g. +919876543210.');
  return clean;
}
export function emailOrOmitted(input: string): string | undefined {
  const normalized = input.trim().toLowerCase();
  if (!normalized) return undefined;
  if (normalized.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalized)) throw new Error('Enter a valid email address.');
  return normalized;
}
function stringList(value: string): string[] {
  const items = value.split(',').map(s => s.trim()).filter(Boolean);
  if (items.length > 100 || items.some(item => item.length > 1000)) throw new Error('Too many or excessively long list entries.');
  return [...new Set(items)];
}
function integer(value: string, label: string, low: number, high: number): number {
  if (!/^\d+$/.test(value.trim())) throw new Error(`${label} must be a whole number.`);
  const parsed = Number(value.trim());
  if (!Number.isSafeInteger(parsed) || parsed < low || parsed > high) throw new Error(`${label} must be between ${low} and ${high}.`);
  return parsed;
}
export function validateSlots(slots: AvailabilitySlot[]): AvailabilitySlot[] {
  if (!slots.length || slots.length > 50) throw new Error('Configure at least one valid availability slot (maximum 50).');
  const keys = new Set<string>();
  return slots.map(slot => {
    if (!Number.isInteger(slot.day) || slot.day < 0 || slot.day > 6 ||
      !HHMM.test(slot.from_time) || !HHMM.test(slot.to_time) || slot.from_time >= slot.to_time ||
      !['online', 'offline'].includes(slot.mode)) throw new Error('Every availability slot needs a valid day and start/end time.');
    const key = `${slot.day}:${slot.mode}:${slot.from_time}:${slot.to_time}`;
    if (keys.has(key)) throw new Error('Remove duplicate availability slots.');
    keys.add(key);
    return { day: slot.day, from_time: slot.from_time, to_time: slot.to_time, mode: slot.mode };
  });
}
export function buildMemberPayload(draft: EnrollmentDraft): Record<string, unknown> {
  const name = draft.name.trim();
  if (name.length < 2 || name.length > 100) throw new Error('Member name must be 2–100 characters.');
  if (!VALID_ROLES.includes(draft.role)) throw new Error('Unsupported membership role.');
  const base: Record<string, unknown> = { name, phone: normalizeMemberPhone(draft.phone) };
  const email = emailOrOmitted(draft.email);
  if (email) base.email = email;
  if (draft.role === 'parent') return base;
  if (!draft.staff) throw new Error('Clinical member qualifications and availability are required.');
  const staff = draft.staff;
  if (staff.qualification.trim().length > 255 || staff.licenseNumber.trim().length > 128 ||
    staff.workplaceType.trim().length > 32 || staff.organizationName.trim().length > 255) {
    throw new Error('One or more professional fields exceed backend limits.');
  }
  if (!staff.qualification.trim()) throw new Error('Enter the clinical qualification.');
  const slots = validateSlots(staff.slots);
  // Password and role must not be accidentally supplied on individual endpoints.
  return {
    ...base,
    ...(draft.role !== 'therapist' ? { role: draft.role } : {}),
    qualification: staff.qualification.trim(),
    years_experience: integer(staff.yearsExperience, 'Years of experience', 0, 80),
    ...(staff.licenseNumber.trim() ? { license_number: staff.licenseNumber.trim() } : {}),
    certifications: stringList(staff.certifications),
    conditions_handled: stringList(staff.conditions),
    therapy_methods: stringList(staff.methods),
    age_groups: stringList(staff.ageGroups),
    workplace_type: staff.workplaceType.trim() || 'clinic',
    ...(staff.organizationName.trim() ? { organization_name: staff.organizationName.trim() } : {}),
    session_duration: integer(staff.duration, 'Session duration', 15, 240),
    available_days: [...new Set(slots.map(s => s.day))],
    session_modes: [...new Set(slots.map(s => s.mode))],
    available_slots: slots,
  };
}
export function memberCreatePath(role: MemberRole): string {
  if (role === 'parent') return '/users/parents';
  if (role === 'therapist') return '/users/therapists';
  if (VALID_ROLES.includes(role)) return '/users/staff';
  throw new Error('Unknown member role.');
}
export function isUsableInvite(value: unknown): value is string {
  if (typeof value !== 'string' || value.length > 2500) return false;
  try { const u = new URL(value); return u.protocol === 'https:' && Boolean(u.host) && !u.username && !u.password; }
  catch { return false; }
}
