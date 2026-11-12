import React, { useEffect, useState } from 'react';
import { Alert, Platform, Pressable, StyleSheet, Text, View } from 'react-native';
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
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  Input,
  LoadState,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../../src/components/Ui';
import { useRemote } from '../../../src/hooks/useRemote';
import { color, round, space, typography } from '../../../src/theme/tokens';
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
  const [invitation, setInvitation] = useState<string | null>(null);
  const [complete, setComplete] = useState(false);
  const [createdId, setCreatedId] = useState<string | null>(null);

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
    setBusy(true);
    setError(null);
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
        setComplete(true);
        Alert.alert('Member Updated', 'The centre member record has been saved.');
      } else {
        const response = await api.post<Record<string, unknown>>(memberCreatePath(role), payload);
        const link = response.invite_url;
        const newId = String(response._id || (response.user as any)?._id || '');
        if (newId) setCreatedId(newId);
        setInvitation(isUsableInvite(link) ? String(link) : null);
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

  function confirm() {
    Alert.alert(
      editId ? 'Update Member?' : 'Enroll Member?',
      editId
        ? 'Review changes to this member profile before submitting.'
        : 'A one-time private invitation link will be issued. Verify recipient identity before sharing.',
      [
        { text: 'Cancel', style: 'cancel' },
        { text: editId ? 'Save' : 'Enroll', onPress: () => void submit() },
      ]
    );
  }

  const copyInvitation = () => {
    if (!invitation) return;
    if (typeof navigator !== 'undefined' && navigator.clipboard) {
      navigator.clipboard.writeText(invitation);
      Alert.alert('Copied', 'Invitation link copied to clipboard.');
    } else {
      Alert.alert('Invitation Link', invitation);
    }
  };

  if (!allowed) {
    return (
      <Screen>
        <Heading title="Enroll Members" />
        <Empty title="Centre Head authorization required" />
      </Screen>
    );
  }

  if (complete) {
    const targetUserId = editId || createdId;
    const isStaff = role !== 'parent';

    return (
      <Screen>
        <AppHeader
          title={editId ? 'Member Updated' : 'Member Enrolled'}
          subtitle="Centre Administration"
          onBack={() => router.replace('/(app)/members')}
        />
        <Panel>
          <Tag tone="teal">{editId ? 'Saved' : 'Enrolled Successfully'}</Tag>
          <Text style={[styles.body, { marginTop: 8 }]}>
            {editId
              ? 'The member’s profile details and weekly booking schedule have been updated.'
              : 'The member record has been created. The member must activate their account using the private invitation before signing in.'}
          </Text>

          {!!invitation && (
            <>
              <SectionHeading>One-Time Activation Invitation</SectionHeading>
              <Text style={styles.body}>
                Only disclose this link to the verified recipient through a secure private channel.
                Treat it as credentials.
              </Text>
              <View style={localStyles.inviteBox}>
                <Text selectable style={localStyles.inviteText}>
                  {invitation}
                </Text>
              </View>
              <Action label="Copy Invitation Link" icon="edit" onPress={copyInvitation} />
            </>
          )}

          {/* Document Upload for newly enrolled staff */}
          {targetUserId && isStaff && (
            <View style={{ marginTop: space.md }}>
              <TherapistDocumentManager
                userId={targetUserId}
                userName={name}
                onUploaded={async () => {
                  Alert.alert('Document Recorded', 'The credential document has been uploaded.');
                }}
              />
            </View>
          )}

          <InlineError message={error} />
          <Action
            label="Return to Team Management"
            onPress={() => {
              setInvitation(null);
              router.replace('/(app)/members');
            }}
            style={{ marginTop: space.md }}
          />
        </Panel>
      </Screen>
    );
  }

  const profileData = (user.data?.profile as Record<string, unknown>) || {};
  const isStaffRole = role !== 'parent';

  return (
    <Screen>
      <AppHeader
        title={editId ? 'Edit Member' : 'Enroll New Member'}
        subtitle="Staff & Family Onboarding"
        onBack={goBack}
      />

      <Heading
        title={editId ? 'Edit Profile' : 'Member Registration'}
        eyebrow="Centre Administration"
        description="Configure contact credentials, professional qualifications, and bookable weekly schedules in parity with clinical operations."
      />

      {editId ? (
        <LoadState loading={user.loading} error={user.error} retry={() => void user.reload()}>
          <Tag tone="amber">Editing Existing Account</Tag>
        </LoadState>
      ) : null}

      {!editId && (
        <>
          <SectionHeading>Member Account Role</SectionHeading>
          <View style={localStyles.roleRow}>
            {roles.map((item) => (
              <Pressable
                accessibilityRole="radio"
                accessibilityState={{ checked: role === item }}
                key={item}
                onPress={() => setRole(item)}
                style={[
                  localStyles.roleChip,
                  role === item && localStyles.roleChipActive,
                ]}
              >
                <Text
                  style={[
                    localStyles.roleChipText,
                    role === item && localStyles.roleChipTextActive,
                  ]}
                >
                  {item.replace(/_/g, ' ').toUpperCase()}
                </Text>
              </Pressable>
            ))}
          </View>
        </>
      )}

      {/* Contact Details */}
      <Panel>
        <SectionHeading>Contact Details</SectionHeading>
        <Input label="Full Name *" value={name} onChange={setName} placeholder="e.g. Dr. Priya Sharma" />
        <Input
          label="Phone (International or 10-Digit) *"
          value={phone}
          onChange={setPhone}
          keyboardType="phone-pad"
          hint="E.g. +919876543210; standard 10-digit Indian numbers auto-prefix +91"
        />
        <Input
          label="Recovery Email (Optional)"
          value={email}
          onChange={setEmail}
          keyboardType="email-address"
          autoCapitalize="none"
          placeholder="priya@centre.org"
        />
      </Panel>

      {/* Professional Details for Clinicians */}
      {isStaffRole && (
        <Panel style={{ marginTop: space.sm }}>
          <SectionHeading>Professional Qualifications</SectionHeading>
          <Input
            label="Highest Qualification"
            value={staff.qualification}
            onChange={(v) => patchStaff('qualification', v)}
            placeholder="e.g. Masters in Speech-Language Pathology (MASLP)"
          />
          <Input
            label="Years of Clinical Experience"
            value={staff.yearsExperience}
            onChange={(v) => patchStaff('yearsExperience', v)}
            keyboardType="numeric"
            placeholder="5"
          />
          <Input
            label="License / RCI Registration Number"
            value={staff.licenseNumber}
            onChange={(v) => patchStaff('licenseNumber', v)}
            placeholder="RCI-CR-2024-XXXX"
          />
          <Input
            label="Certifications (Comma-separated)"
            value={staff.certifications}
            onChange={(v) => patchStaff('certifications', v)}
            placeholder="e.g. PROMPT Certified, Oral Placement Therapy"
          />
          <Input
            label="Conditions Handled (Comma-separated)"
            value={staff.conditions}
            onChange={(v) => patchStaff('conditions', v)}
            placeholder="e.g. Autism, ADHD, Apraxia, Dyslexia"
          />
          <Input
            label="Therapy Methods (Comma-separated)"
            value={staff.methods}
            onChange={(v) => patchStaff('methods', v)}
            placeholder="e.g. Play Therapy, PECS, Sensory Integration"
          />
          <Input
            label="Target Age Groups (Comma-separated)"
            value={staff.ageGroups}
            onChange={(v) => patchStaff('ageGroups', v)}
            placeholder="e.g. 2-6 years, 7-12 years"
          />
          <Input
            label="Workplace Practice Type"
            value={staff.workplaceType}
            onChange={(v) => patchStaff('workplaceType', v)}
            placeholder="clinic, hospital, home-care"
          />
          <Input
            label="Affiliated Organization (Optional)"
            value={staff.organizationName}
            onChange={(v) => patchStaff('organizationName', v)}
            placeholder="Centre name or hospital"
          />
          <Input
            label="Standard Session Duration (Minutes)"
            value={staff.duration}
            onChange={(v) => patchStaff('duration', v)}
            keyboardType="numeric"
            placeholder="45"
          />

          {/* Availability Slot Editor */}
          <SectionHeading>Bookable Weekly Availability Slots</SectionHeading>
          <Text style={localStyles.slotNote}>
            Appointments can only be scheduled during these verified working slots.
          </Text>

          {staff.slots.map((slot, i) => (
            <Panel key={i} style={localStyles.slotCard}>
              <Text style={styles.fieldLabel}>Operating Day</Text>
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
                <View style={{ flex: 1 }}>
                  <Input
                    label="From (HH:mm)"
                    value={slot.from_time}
                    onChange={(v) => patchSlot(i, { from_time: v })}
                    placeholder="09:00"
                  />
                </View>
                <View style={{ flex: 1 }}>
                  <Input
                    label="To (HH:mm)"
                    value={slot.to_time}
                    onChange={(v) => patchSlot(i, { to_time: v })}
                    placeholder="17:00"
                  />
                </View>
              </View>

              <Text style={styles.fieldLabel}>Session Mode</Text>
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

              <Action
                label="Remove This Slot"
                danger
                compact
                disabled={staff.slots.length === 1}
                onPress={() =>
                  setStaff((s) => ({
                    ...s,
                    slots: s.slots.filter((_, j) => i !== j),
                  }))
                }
              />
            </Panel>
          ))}

          <Action
            label="Add Another Working Slot"
            secondary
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
        </Panel>
      )}

      {/* If editing an existing therapist, show credential document manager */}
      {editId && isStaffRole && (
        <TherapistDocumentManager
          userId={editId}
          userName={name}
          photoUrl={user.data?.photo_url as string}
          degreeUrl={profileData.degree_certificate_url as string}
          identityUrl={profileData.identity_proof_url as string}
          identityProofType={profileData.identity_proof_type as string}
          onProofTypeChange={(newType) => {
            patchStaff('licenseNumber', staff.licenseNumber);
          }}
          onUploaded={async () => {
            await user.reload();
          }}
        />
      )}

      <InlineError message={error} />

      <Action
        label={editId ? 'Save Changes' : 'Enroll and Issue Invitation'}
        busy={busy}
        disabled={!!editId && (!user.data || user.loading || !!user.error)}
        onPress={confirm}
        style={{ marginVertical: space.md }}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  roleRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  roleChip: {
    paddingHorizontal: 12,
    paddingVertical: 8,
    borderRadius: round.md,
    backgroundColor: color.bgSubtle,
    borderWidth: 1,
    borderColor: color.divider,
  },
  roleChipActive: {
    backgroundColor: color.primary,
    borderColor: color.primary,
  },
  roleChipText: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
    color: color.ink,
  },
  roleChipTextActive: {
    color: '#FFFFFF',
    fontWeight: typography.weight.bold,
  },
  slotNote: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
    marginBottom: space.xs,
  },
  slotCard: {
    backgroundColor: color.bgSubtle,
    padding: space.sm,
    gap: space.xs,
    marginBottom: space.xs,
  },
  dayStrip: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    gap: 4,
    marginBottom: space.xs,
  },
  dayPill: {
    flex: 1,
    paddingVertical: 6,
    borderRadius: round.sm,
    backgroundColor: color.surface,
    alignItems: 'center',
    borderWidth: 1,
    borderColor: color.divider,
  },
  dayPillActive: {
    backgroundColor: color.primary,
    borderColor: color.primary,
  },
  dayPillText: {
    fontSize: 11,
    color: color.ink,
    fontWeight: typography.weight.medium,
  },
  dayPillTextActive: {
    color: '#FFFFFF',
    fontWeight: typography.weight.bold,
  },
  timeRow: {
    flexDirection: 'row',
    gap: space.sm,
  },
  modeRow: {
    flexDirection: 'row',
    gap: space.xs,
    marginBottom: space.xs,
  },
  modeChip: {
    flex: 1,
    paddingVertical: 8,
    borderRadius: round.sm,
    backgroundColor: color.surface,
    alignItems: 'center',
    borderWidth: 1,
    borderColor: color.divider,
  },
  modeChipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primaryBorder,
  },
  modeChipText: {
    fontSize: typography.size.small,
    color: color.ink,
  },
  modeChipTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
  inviteBox: {
    backgroundColor: color.bgSubtle,
    padding: space.sm,
    borderRadius: round.md,
    borderWidth: 1,
    borderColor: color.divider,
    marginVertical: space.sm,
  },
  inviteText: {
    fontSize: typography.size.small,
    fontFamily: Platform.OS === 'ios' ? 'Menlo' : 'monospace',
    color: color.ink,
    lineHeight: 18,
  },
});
