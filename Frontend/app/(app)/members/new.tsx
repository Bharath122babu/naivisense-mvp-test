import React, { useEffect, useState } from 'react';
import { Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import {
  buildMemberPayload,
  isUsableInvite,
  memberCreatePath,
  type AvailabilitySlot,
  type MemberRole,
  type StaffFields,
} from '../../../src/api/memberEnrollment';
import {
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  PageHeader,
  Screen,
  SectionHeader,
  Tag,
} from '../../../src/components/Ui';
import { useRemote } from '../../../src/hooks/useRemote';
import { borders, colors, radius, space, typography, typographyStyles } from '../../../src/theme/tokens';
import { TherapistDocumentManager } from '../../../src/components/TherapistDocumentManager';
import { useSafeBack } from '../../../src/navigation/back';

const roles: MemberRole[] = [
  'parent',
  'therapist',
  'lead_therapist',
  'dietician',
  'clinical_psychologist',
];

const DAY = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

const initialStaff: StaffFields = {
  qualification: '',
  yearsExperience: '0',
  licenseNumber: '',
  certifications: '',
  conditions: '',
  methods: '',
  ageGroups: '',
  workplaceType: 'clinic',
  organizationName: '',
  duration: '45',
  slots: [{ day: 1, from_time: '09:00', to_time: '17:00', mode: 'offline' }],
};

function selectText(list: unknown): string {
  return Array.isArray(list) ? list.map(String).join(', ') : '';
}

function staffFromServer(p: Record<string, unknown>): StaffFields {
  const raw = Array.isArray(p.booking_availability) ? p.booking_availability : p.available_slots;
  const slots = Array.isArray(raw)
    ? raw
        .filter((item) => item && typeof item === 'object')
        .map((item) => {
          const s = item as Record<string, unknown>;
          return {
            day: Number(s.day),
            from_time: String(s.from_time ?? '09:00'),
            to_time: String(s.to_time ?? '17:00'),
            mode: s.mode === 'online' ? 'online' : 'offline',
          } as AvailabilitySlot;
        })
    : [];
  return {
    qualification: String(p.qualification ?? ''),
    yearsExperience: String(p.years_experience ?? '0'),
    licenseNumber: String(p.license_number ?? ''),
    certifications: selectText(p.certifications),
    conditions: selectText(p.conditions_handled),
    methods: selectText(p.therapy_methods),
    ageGroups: selectText(p.age_groups),
    workplaceType: String(p.workplace_type ?? 'clinic'),
    organizationName: String(p.organization_name ?? ''),
    duration: String(p.session_duration ?? 45),
    slots: slots.length ? slots : initialStaff.slots,
  };
}

export default function MemberEnrollment() {
  const params = useLocalSearchParams<{ id?: string; role?: string }>();
  const editId = typeof params.id === 'string' ? params.id : '';
  const selectedRole: MemberRole = roles.includes(params.role as MemberRole)
    ? (params.role as MemberRole)
    : 'parent';
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const [role, setRole] = useState<MemberRole>(selectedRole);
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [email, setEmail] = useState('');
  const [staff, setStaff] = useState<StaffFields>(initialStaff);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [invitation, setInvitation] = useState<string | null>(null);
  const [complete, setComplete] = useState(false);
  const [createdId, setCreatedId] = useState<string | null>(null);
  const [confirmOpen, setConfirmOpen] = useState(false);

  const user = useRemote<Record<string, unknown> | null>(
    () => (editId ? api.get(`/users/${encodeURIComponent(editId)}`) : Promise.resolve(null)),
    [editId]
  );

  useEffect(() => {
    if (!editId || !user.data) return;
    const current = user.data;
    setName(String(current.name ?? ''));
    setPhone(String(current.phone ?? ''));
    setEmail(String(current.email ?? ''));
    if (roles.includes(current.role as MemberRole)) setRole(current.role as MemberRole);
    setStaff(
      staffFromServer(
        current.profile && typeof current.profile === 'object'
          ? (current.profile as Record<string, unknown>)
          : {}
      )
    );
  }, [editId, user.data]);

  const allowed = state.user?.role === 'center_head';
  const patchStaff = (key: keyof StaffFields, value: string) =>
    setStaff((s) => ({ ...s, [key]: value }));
  const patchSlot = (i: number, changes: Partial<AvailabilitySlot>) =>
    setStaff((s) => ({
      ...s,
      slots: s.slots.map((slot, n) => (n === i ? { ...slot, ...changes } : slot)),
    }));

  async function submit() {
    if (busy || complete) return;
    setConfirmOpen(false);
    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      const payload = buildMemberPayload({
        role,
        name,
        phone,
        email,
        staff: role === 'parent' ? undefined : staff,
      });
      if (editId) {
        delete (payload as Record<string, unknown>).role;
        await api.patch(`/users/${encodeURIComponent(editId)}`, payload);
        setNotice('The centre member record and schedule have been saved.');
        setComplete(true);
      } else {
        const response = await api.post<Record<string, unknown>>(memberCreatePath(role), payload);
        const link = response.invite_url;
        const newId = String(response._id || (response.user as Record<string, unknown> | undefined)?._id || '');
        if (newId) setCreatedId(newId);
        setInvitation(isUsableInvite(link) ? String(link) : null);
        setNotice('Member account enrolled. Share the private activation invitation securely.');
        setComplete(true);
        if (!isUsableInvite(link)) {
          setError(
            'Member created but no safe invitation URL was returned. Use Resend invitation from member management.'
          );
        }
      }
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const copyInvitation = async () => {
    if (!invitation) return;
    try {
      if (typeof navigator !== 'undefined' && navigator.clipboard?.writeText) {
        await navigator.clipboard.writeText(invitation);
        setNotice('One-time activation invitation copied to clipboard.');
        return;
      }
    } catch {
      // ignore clipboard errors
    }
    setNotice('Copy the private invitation link directly from the field above.');
  };

  if (!allowed) {
    return (
      <Screen>
        <PageHeader title="Enroll Members" onBack={goBack} />
        <EmptyState
          title="Centre Head Authorization Required"
          detail="Only the designated Centre Head may onboard or update member credentials."
          icon="shield"
        />
      </Screen>
    );
  }

  if (complete) {
    const targetUserId = editId || createdId;
    const isStaff = role !== 'parent';

    return (
      <Screen>
        <PageHeader
          eyebrow="Centre Administration"
          title={editId ? 'Member Updated' : 'Member Enrolled'}
          subtitle="Onboarding Summary"
          onBack={() => router.replace('/(app)/members')}
        />

        {notice ? <NoticeBanner tone="teal" title="Saved" message={notice} /> : null}

        <Card variant="clinical">
          <Tag tone="teal" size="compact">
            {editId ? 'Saved' : 'Enrolled Successfully'}
          </Tag>
          <Text style={localStyles.summaryBody}>
            {editId
              ? 'The member profile details and weekly booking schedule have been updated.'
              : 'The member record has been created. The recipient must activate their account using the private invitation before signing in.'}
          </Text>

          {invitation ? (
            <View style={localStyles.inviteSection}>
              <SectionHeader title="One-Time Activation Invitation" />
              <Text style={localStyles.slotNote}>
                Only disclose this link to the verified recipient through a secure private channel.
                Treat it as sensitive credentials.
              </Text>
              <View style={localStyles.inviteBox}>
                <Text selectable style={localStyles.inviteText}>
                  {invitation}
                </Text>
              </View>
              <Button
                label="Copy Invitation Link"
                variant="secondary"
                size="small"
                leadingIcon="check"
                onPress={() => void copyInvitation()}
              />
            </View>
          ) : null}

          {targetUserId && isStaff ? (
            <View style={localStyles.docsWrap}>
              <TherapistDocumentManager
                userId={targetUserId}
                userName={name}
                onUploaded={async () => {
                  setNotice('Clinician credential document uploaded and stored securely.');
                }}
              />
            </View>
          ) : null}

          <InlineError message={error} />

          <Button
            label="Return to Team Management"
            variant="primary"
            onPress={() => {
              setInvitation(null);
              router.replace('/(app)/members');
            }}
          />
        </Card>
      </Screen>
    );
  }

  const profileData = (user.data?.profile as Record<string, unknown>) || {};
  const isStaffRole = role !== 'parent';

  return (
    <Screen>
      <PageHeader
        eyebrow="Centre Administration"
        title={editId ? 'Edit Member' : 'Enroll New Member'}
        subtitle="Staff & Family Onboarding"
        onBack={goBack}
      />

      {editId ? (
        <LoadState loading={user.loading} error={user.error} retry={() => void user.reload()}>
          <Tag tone="amber" size="compact">
            Editing Existing Account
          </Tag>
        </LoadState>
      ) : null}

      {notice ? <NoticeBanner tone="teal" title="Updated" message={notice} /> : null}

      {!editId ? (
        <Card variant="standard">
          <SectionHeader title="Member Account Role" />
          <View style={localStyles.roleRow}>
            {roles.map((item) => (
              <Pressable
                accessibilityRole="radio"
                accessibilityState={{ checked: role === item }}
                key={item}
                onPress={() => setRole(item)}
                style={[localStyles.roleChip, role === item && localStyles.roleChipActive]}
              >
                <Text
                  style={[localStyles.roleChipText, role === item && localStyles.roleChipTextActive]}
                >
                  {item.replace(/_/g, ' ').toUpperCase()}
                </Text>
              </Pressable>
            ))}
          </View>
        </Card>
      ) : null}

      <Card variant="standard">
        <SectionHeader title="Contact Details" />
        <FormField
          label="Full Name"
          value={name}
          onChange={setName}
          placeholder="e.g. Dr. Priya Sharma"
          required
        />
        <FormField
          label="Phone (International or 10-Digit)"
          value={phone}
          onChange={setPhone}
          type="phone"
          helperText="E.g. +919876543210; 10-digit Indian numbers auto-prefix +91"
          required
        />
        <FormField
          label="Recovery Email (Optional)"
          value={email}
          onChange={setEmail}
          type="email"
          placeholder="priya@centre.org"
        />
      </Card>

      {isStaffRole ? (
        <Card variant="standard">
          <SectionHeader title="Professional Qualifications" />
          <FormField
            label="Highest Qualification"
            value={staff.qualification}
            onChange={(v) => patchStaff('qualification', v)}
            placeholder="e.g. Masters in Speech-Language Pathology (MASLP)"
          />
          <FormField
            label="Years of Clinical Experience"
            value={staff.yearsExperience}
            onChange={(v) => patchStaff('yearsExperience', v)}
            type="number"
            placeholder="5"
          />
          <FormField
            label="License / RCI Registration Number"
            value={staff.licenseNumber}
            onChange={(v) => patchStaff('licenseNumber', v)}
            placeholder="RCI-CR-2024-XXXX"
          />
          <FormField
            label="Certifications (Comma-separated)"
            value={staff.certifications}
            onChange={(v) => patchStaff('certifications', v)}
            placeholder="e.g. PROMPT Certified, Oral Placement Therapy"
          />
          <FormField
            label="Conditions Handled (Comma-separated)"
            value={staff.conditions}
            onChange={(v) => patchStaff('conditions', v)}
            placeholder="e.g. Autism, ADHD, Apraxia, Dyslexia"
          />
          <FormField
            label="Therapy Methods (Comma-separated)"
            value={staff.methods}
            onChange={(v) => patchStaff('methods', v)}
            placeholder="e.g. Play Therapy, PECS, Sensory Integration"
          />
          <FormField
            label="Target Age Groups (Comma-separated)"
            value={staff.ageGroups}
            onChange={(v) => patchStaff('ageGroups', v)}
            placeholder="e.g. 2-6 years, 7-12 years"
          />
          <FormField
            label="Workplace Practice Type"
            value={staff.workplaceType}
            onChange={(v) => patchStaff('workplaceType', v)}
            placeholder="clinic, hospital, home-care"
          />
          <FormField
            label="Affiliated Organization (Optional)"
            value={staff.organizationName}
            onChange={(v) => patchStaff('organizationName', v)}
            placeholder="Centre name or hospital"
          />
          <FormField
            label="Standard Session Duration (Minutes)"
            value={staff.duration}
            onChange={(v) => patchStaff('duration', v)}
            type="number"
            placeholder="45"
          />

          <SectionHeader
            title="Bookable Weekly Availability Slots"
            subtitle="Appointments can only be scheduled during these working slots."
          />

          {staff.slots.map((slot, i) => (
            <Card key={i} variant="information" padding="compact" style={localStyles.slotCard}>
              <Text style={localStyles.fieldLabel}>Operating Day</Text>
              <View style={localStyles.dayStrip}>
                {DAY.map((day, d) => {
                  const active = slot.day === d;
                  return (
                    <Pressable
                      key={day}
                      accessibilityRole="radio"
                      accessibilityState={{ checked: active }}
                      onPress={() => patchSlot(i, { day: d })}
                      style={[localStyles.dayPill, active && localStyles.dayPillActive]}
                    >
                      <Text style={[localStyles.dayPillText, active && localStyles.dayPillTextActive]}>
                        {day}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>

              <View style={localStyles.timeRow}>
                <View style={localStyles.timeCol}>
                  <FormField
                    label="From (HH:mm)"
                    value={slot.from_time}
                    onChange={(v) => patchSlot(i, { from_time: v })}
                    placeholder="09:00"
                  />
                </View>
                <View style={localStyles.timeCol}>
                  <FormField
                    label="To (HH:mm)"
                    value={slot.to_time}
                    onChange={(v) => patchSlot(i, { to_time: v })}
                    placeholder="17:00"
                  />
                </View>
              </View>

              <Text style={localStyles.fieldLabel}>Session Mode</Text>
              <View style={localStyles.modeRow}>
                {(['offline', 'online'] as const).map((m) => {
                  const active = slot.mode === m;
                  return (
                    <Pressable
                      key={m}
                      accessibilityRole="radio"
                      accessibilityState={{ checked: active }}
                      onPress={() => patchSlot(i, { mode: m })}
                      style={[localStyles.modeChip, active && localStyles.modeChipActive]}
                    >
                      <Text style={[localStyles.modeChipText, active && localStyles.modeChipTextActive]}>
                        {m === 'offline' ? 'In-Centre (Offline)' : 'Online (Meet)'}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>

              <Button
                label="Remove Slot"
                variant="destructive"
                size="small"
                fullWidth={false}
                disabled={staff.slots.length === 1}
                onPress={() =>
                  setStaff((s) => ({
                    ...s,
                    slots: s.slots.filter((_, j) => i !== j),
                  }))
                }
              />
            </Card>
          ))}

          <Button
            label="Add Another Working Slot"
            variant="secondary"
            size="small"
            leadingIcon="plus"
            disabled={staff.slots.length >= 50}
            onPress={() =>
              setStaff((s) => ({
                ...s,
                slots: [
                  ...s.slots,
                  { day: 1, from_time: '09:00', to_time: '17:00', mode: 'offline' },
                ],
              }))
            }
          />
        </Card>
      ) : null}

      {editId && isStaffRole ? (
        <TherapistDocumentManager
          userId={editId}
          userName={name}
          photoUrl={user.data?.photo_url as string}
          degreeUrl={profileData.degree_certificate_url as string}
          identityUrl={profileData.identity_proof_url as string}
          identityProofType={profileData.identity_proof_type as string}
          onUploaded={async () => {
            await user.reload();
          }}
        />
      ) : null}

      <InlineError message={error} />

      <Button
        label={editId ? 'Save Changes' : 'Enroll & Issue Invitation'}
        variant="primary"
        loading={busy}
        disabled={Boolean(editId) && (!user.data || user.loading || Boolean(user.error))}
        onPress={() => setConfirmOpen(true)}
      />

      <ConfirmationDialog
        visible={confirmOpen}
        title={editId ? 'Update Member?' : 'Enroll Member?'}
        message={
          editId
            ? 'Save changes to this member profile and weekly clinical availability?'
            : 'Issue a one-time private activation link? Verify recipient identity before disclosing.'
        }
        confirmLabel={editId ? 'Save Changes' : 'Enroll Member'}
        loading={busy}
        onConfirm={() => void submit()}
        onCancel={() => setConfirmOpen(false)}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  summaryBody: {
    ...typographyStyles.body,
    color: colors.textSecondary,
    marginTop: space.sm,
  },
  inviteSection: {
    marginTop: space.md,
    gap: space.xs,
  },
  docsWrap: {
    marginTop: space.md,
  },
  roleRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  roleChip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    borderRadius: radius.md,
    backgroundColor: colors.surfaceMuted,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  roleChipActive: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  roleChipText: {
    ...typographyStyles.caption,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    color: colors.textPrimary,
  },
  roleChipTextActive: {
    color: colors.primaryForeground,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  slotNote: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginBottom: space.xs,
  },
  slotCard: {
    gap: space.xs,
    marginBottom: space.sm,
  },
  fieldLabel: {
    ...typographyStyles.label,
    marginTop: space.xs,
  },
  dayStrip: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    gap: space.xxs,
    marginBottom: space.xs,
  },
  dayPill: {
    flex: 1,
    paddingVertical: space.xs,
    borderRadius: radius.sm,
    backgroundColor: colors.surface,
    alignItems: 'center',
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  dayPillActive: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  dayPillText: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textPrimary,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
  },
  dayPillTextActive: {
    color: colors.primaryForeground,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  timeRow: {
    flexDirection: 'row',
    gap: space.sm,
  },
  timeCol: {
    flex: 1,
  },
  modeRow: {
    flexDirection: 'row',
    gap: space.xs,
    marginBottom: space.xs,
  },
  modeChip: {
    flex: 1,
    paddingVertical: space.xs,
    borderRadius: radius.sm,
    backgroundColor: colors.surface,
    alignItems: 'center',
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  modeChipActive: {
    backgroundColor: colors.primaryPale,
    borderColor: colors.primaryBorder,
  },
  modeChipText: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
  },
  modeChipTextActive: {
    color: colors.primary,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  inviteBox: {
    backgroundColor: colors.surfaceMuted,
    padding: space.sm,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.border,
    marginVertical: space.xs,
  },
  inviteText: {
    ...typographyStyles.caption,
    fontFamily: Platform.OS === 'ios' ? 'Menlo' : 'monospace',
    color: colors.textPrimary,
  },
});
