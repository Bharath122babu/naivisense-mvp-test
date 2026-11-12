import React, { useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { api } from '../../../src/api/session';
import { useAuth } from '../../../src/auth/AuthProvider';
import { asMessage } from '../../../src/api/client';
import { isUsableInvite, type MemberRole } from '../../../src/api/memberEnrollment';
import { recordId } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../../src/components/Ui';
import { color, radius, typography } from '../../../src/theme/tokens';
import { Icon } from '../../../src/components/Icons';
import { useSafeBack } from '../../../src/navigation/back';

const ROLES: MemberRole[] = [
  'parent',
  'therapist',
  'lead_therapist',
  'dietician',
  'clinical_psychologist',
];

type Row = Record<string, unknown>;

function MemberRow({
  row,
  role,
  refresh,
}: {
  row: Row;
  role: MemberRole;
  refresh: () => Promise<void>;
}) {
  const router = useRouter();
  const id = recordId(row);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [privateInvite, setPrivateInvite] = useState<string | null>(null);

  async function remove() {
    if (!id || busy) return;
    setBusy(true);
    setError(null);
    try {
      await api.delete(`/users/${encodeURIComponent(id)}`);
      await refresh();
      Alert.alert('Member Deactivated', 'The member’s access has been safely revoked.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function resend() {
    if (!id || busy) return;
    setBusy(true);
    setError(null);
    try {
      const result = await api.post<{ invite_url?: unknown }>(
        `/users/${encodeURIComponent(id)}/resend-invite`,
        undefined,
        { idempotent: false }
      );
      if (!isUsableInvite(result.invite_url)) {
        throw new Error(
          'The server did not return a safe HTTPS invitation URL. Do not retry without reviewing the account.'
        );
      }
      setPrivateInvite(result.invite_url);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Panel style={localStyles.memberCard}>
      <View style={localStyles.memberHeader}>
        <View style={localStyles.avatarCircle}>
          <Text style={localStyles.avatarInitial}>
            {String(row.name ?? 'M').charAt(0).toUpperCase()}
          </Text>
        </View>
        <View style={{ flex: 1 }}>
          <Text style={localStyles.memberName}>{String(row.name ?? 'Unnamed member')}</Text>
          <Text style={localStyles.memberMeta}>
            {role.replace(/_/g, ' ').toUpperCase()} · {String(row.phone ?? 'No phone')}
          </Text>
        </View>
      </View>

      <View style={localStyles.memberActions}>
        <Action
          secondary
          compact
          label="Edit Details"
          disabled={!id}
          onPress={() => router.push({ pathname: '/(app)/members/new', params: { id, role } })}
        />
        <Action
          secondary
          compact
          label="Resend Invitation"
          disabled={!id || busy}
          busy={busy}
          onPress={() =>
            Alert.alert(
              'Reset & Resend Invitation?',
              'This revokes existing active sessions and generates a fresh one-time invitation link. Confirm member identity before proceeding.',
              [
                { text: 'Cancel', style: 'cancel' },
                { text: 'Issue New Link', style: 'destructive', onPress: () => void resend() },
              ]
            )
          }
        />
        <Action
          danger
          compact
          label="Deactivate"
          disabled={!id || busy}
          onPress={() =>
            Alert.alert(
              'Deactivate Member?',
              `Revoke access for ${String(row.name ?? 'this member')}? Linked clinical sessions and care appointments may be affected.`,
              [
                { text: 'Cancel', style: 'cancel' },
                { text: 'Deactivate Member', style: 'destructive', onPress: () => void remove() },
              ]
            )
          }
        />
      </View>

      {!!privateInvite && (
        <NoticeBanner
          tone="warning"
          title="One-Time Security Token"
          message="Deliver this activation link directly via phone or encrypted message. Never disclose in public channels."
        />
      )}

      {!!privateInvite && (
        <View style={localStyles.inviteBox}>
          <Text selectable style={localStyles.inviteText}>
            {privateInvite}
          </Text>
          <Action
            secondary
            compact
            label="Dismiss Invitation Link"
            onPress={() => setPrivateInvite(null)}
          />
        </View>
      )}

      <InlineError message={error} />
    </Panel>
  );
}

export default function Members() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const [role, setRole] = useState<MemberRole>('parent');
  const [showDeleted, setShowDeleted] = useState(false);

  const source = useRemote<Row[]>(
    () => api.get<Row[]>(showDeleted ? '/users/deleted' : '/users/staff', { role }),
    [role, showDeleted]
  );

  const [actionBusy, setActionBusy] = useState('');
  const [actionError, setActionError] = useState<string | null>(null);

  async function restore(row: Row) {
    const id = recordId(row);
    if (!id) return;
    setActionBusy(id);
    setActionError(null);
    try {
      await api.post(`/users/${encodeURIComponent(id)}/restore`, undefined, { idempotent: false });
      await source.reload();
      Alert.alert('Account Restored', 'The member account has been restored to active status.');
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setActionBusy('');
    }
  }

  if (state.user?.role !== 'center_head') {
    return (
      <Screen>
        <AppHeader title="Member Directory" onBack={goBack} />
        <Heading title="Access Restricted" />
        <Empty
          title="Centre Head Access Required"
          detail="Only authorized centre administrators may manage member enrolments and access."
        />
      </Screen>
    );
  }

  return (
    <Screen>
      <AppHeader
        title="Centre Membership"
        subtitle="Staff & Family Directory"
        onBack={goBack}
      />

      <Heading
        eyebrow="Access & Identity Management"
        title="Member Management"
        description="Centre-scoped parent and clinical accounts. Soft-deletions and restorations are permanently audited on the server."
      />

      <Action
        label={`Enrol New ${role.replace(/_/g, ' ')}`}
        onPress={() => router.push({ pathname: '/(app)/members/new', params: { role } })}
      />

      {/* Role Filter Chips */}
      <SectionHeading>Filter by Discipline</SectionHeading>
      <View style={localStyles.chipGroup}>
        {ROLES.map((item) => {
          const isSelected = role === item;
          return (
            <Pressable
              key={item}
              accessibilityRole="radio"
              accessibilityState={{ checked: isSelected }}
              onPress={() => {
                setRole(item);
                setActionError(null);
              }}
              style={[localStyles.chip, isSelected && localStyles.chipSelected]}
            >
              <Text style={[localStyles.chipText, isSelected && localStyles.chipTextSelected]}>
                {item.replace(/_/g, ' ').toUpperCase()}
              </Text>
            </Pressable>
          );
        })}
      </View>

      {/* Active vs Deleted Toggle */}
      <View style={localStyles.toggleRow}>
        <Action
          compact
          secondary={showDeleted}
          label="Active Accounts"
          onPress={() => setShowDeleted(false)}
        />
        <Action
          compact
          secondary={!showDeleted}
          label="Deactivated Archive"
          onPress={() => setShowDeleted(true)}
        />
      </View>

      <InlineError message={actionError} />

      <SectionHeading count={source.data?.length}>
        {showDeleted ? 'Deactivated Accounts' : `Active ${role.replace(/_/g, ' ')}s`}
      </SectionHeading>

      <LoadState loading={source.loading} error={source.error} retry={() => void source.reload()}>
        {source.data?.length ? (
          source.data.map((row) =>
            showDeleted ? (
              <Panel key={recordId(row)} style={localStyles.memberCard}>
                <RecordRow
                  title={String(row.name ?? 'Deactivated member')}
                  description={`Soft-deleted · ${String(row.phone ?? '')}`}
                  right="Restore"
                  onPress={() =>
                    Alert.alert(
                      'Restore Account?',
                      `Restore ${String(row.name ?? 'this member')} to active status?`,
                      [
                        { text: 'Cancel', style: 'cancel' },
                        { text: 'Restore Account', onPress: () => void restore(row) },
                      ]
                    )
                  }
                />
              </Panel>
            ) : (
              <MemberRow key={recordId(row)} row={row} role={role} refresh={source.reload} />
            )
          )
        ) : (
          <Empty
            title={`No ${role.replace(/_/g, ' ')} Records`}
            detail={
              showDeleted
                ? 'There are no deactivated accounts in this discipline.'
                : 'No members enrolled under this role yet.'
            }
          />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  chipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    marginVertical: 6,
  },
  chip: {
    borderWidth: 1,
    borderColor: color.divider,
    backgroundColor: color.surface,
    borderRadius: radius.md,
    paddingHorizontal: 12,
    paddingVertical: 10,
    minHeight: 44,
    justifyContent: 'center',
    alignItems: 'center',
  },
  chipSelected: {
    borderColor: color.primary,
    backgroundColor: color.primaryPale,
  },
  chipText: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '600',
    color: color.inkSecondary,
    letterSpacing: 0.3,
  },
  chipTextSelected: {
    color: color.primary,
    fontWeight: '700',
  },
  toggleRow: {
    flexDirection: 'row',
    gap: 10,
    marginVertical: 10,
  },
  memberCard: {
    padding: 16,
    gap: 12,
    marginBottom: 8,
  },
  memberHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
  },
  avatarCircle: {
    width: 44,
    height: 44,
    borderRadius: radius.full,
    backgroundColor: color.primaryPale,
    justifyContent: 'center',
    alignItems: 'center',
  },
  avatarInitial: {
    fontFamily: typography.font,
    fontSize: 18,
    fontWeight: '800',
    color: color.primary,
  },
  memberName: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '700',
    color: color.ink,
  },
  memberMeta: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
    marginTop: 2,
  },
  memberActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
  },
  inviteBox: {
    padding: 12,
    borderRadius: radius.md,
    backgroundColor: color.slate50,
    borderWidth: 1,
    borderColor: color.divider,
    gap: 8,
  },
  inviteText: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.primary,
  },
});
