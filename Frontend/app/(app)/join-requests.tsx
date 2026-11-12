import React, { useState } from 'react';
import { Pressable, RefreshControl, Switch, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { workflows } from '../../src/api/workflowRuntime';
import { data } from '../../src/data/repositories';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  ConfirmationDialog,
  Empty,
  Heading,
  InlineError,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, colors, radius, typography } from '../../src/theme/tokens';
import { Icon } from '../../src/components/Icons';
import { useSafeBack } from '../../src/navigation/back';

type JoinRow = Record<string, unknown>;
type AssignedRole = 'parent' | 'therapist' | 'lead_therapist' | 'dietician' | 'clinical_psychologist';
const clinicalRoles: AssignedRole[] = [
  'therapist',
  'lead_therapist',
  'dietician',
  'clinical_psychologist',
];

function RequestCard({
  row,
  reload,
  onSuccess,
}: {
  row: JoinRow;
  reload: () => Promise<void>;
  onSuccess: (message: string) => void;
}) {
  const requested = String(row.requested_role ?? 'parent');
  const [role, setRole] = useState<AssignedRole>(requested === 'parent' ? 'parent' : 'therapist');
  const [verified, setVerified] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [issuedInvite, setIssuedInvite] = useState<string | null>(null);
  const [complete, setComplete] = useState(false);
  const [pendingDecision, setPendingDecision] = useState<'approve' | 'reject' | null>(null);

  async function decide(decision: 'approve' | 'reject') {
    setPendingDecision(null);
    setBusy(true);
    setError(null);
    try {
      const result = await workflows.decideMembership(
        recordId(row),
        decision,
        decision === 'approve' && verified,
        decision === 'approve' ? role : undefined
      );
      if (result.invite_url) {
        setIssuedInvite(result.invite_url);
      } else {
        setComplete(true);
        await reload();
      }
      onSuccess(
        decision === 'approve'
          ? 'Applicant approved. Share the private invitation link securely.'
          : 'The membership request was declined.'
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Panel style={localStyles.requestCard}>
      <View style={localStyles.requestHeader}>
        <View style={{ flex: 1 }}>
          <Text style={localStyles.applicantName}>{String(row.name ?? 'Applicant')}</Text>
          <Text style={localStyles.applicantMeta}>
            Requested Role: {requested.toUpperCase()} · Phone: {String(row.phone ?? '—')}
          </Text>
        </View>
        <Tag tone="amber">Pending Verification</Tag>
      </View>

      {row.email ? <Labeled label="Contact Email" value={String(row.email)} /> : null}

      {issuedInvite ? (
        <View style={localStyles.inviteBlock}>
          <NoticeBanner
            tone="teal"
            title="Membership Approved · Private Invitation"
            message="This is a sensitive one-time registration link. Deliver directly to the applicant via private message or telephone."
          />
          <Text selectable style={localStyles.inviteLinkText}>
            {issuedInvite}
          </Text>
          <Action
            label="Finished Handling Link"
            secondary
            onPress={() => {
              setIssuedInvite(null);
              setComplete(true);
              void reload();
            }}
          />
        </View>
      ) : !complete ? (
        <>
          <SectionHeading>Assign Authorized Role</SectionHeading>
          <View style={localStyles.roleChipGroup}>
            {(requested === 'parent' ? (['parent'] as AssignedRole[]) : clinicalRoles).map(
              (entry) => {
                const isSelected = role === entry;
                return (
                  <Pressable
                    key={entry}
                    accessibilityRole="radio"
                    accessibilityState={{ checked: isSelected }}
                    onPress={() => setRole(entry)}
                    style={[localStyles.roleChip, isSelected && localStyles.roleChipSelected]}
                  >
                    <Text
                      style={[
                        localStyles.roleChipText,
                        isSelected && localStyles.roleChipTextSelected,
                      ]}
                    >
                      {entry.replace(/_/g, ' ').toUpperCase()}
                    </Text>
                  </Pressable>
                );
              }
            )}
          </View>

          {/* Identity Verification Switch */}
          <View style={localStyles.verifySwitchRow}>
            <View style={{ flex: 1, paddingRight: 12 }}>
              <Text style={localStyles.verifyTitle}>I have verified this applicant’s identity</Text>
              <Text style={localStyles.verifySubtitle}>
                Confirm identity and relationship to child offline first. Never approve solely from an
                unverified phone number.
              </Text>
            </View>
            <Switch
              accessibilityLabel="Applicant identity verified"
              value={verified}
              onValueChange={setVerified}
              trackColor={{ false: color.divider, true: color.teal }}
              thumbColor={verified ? color.surface : color.slate300}
            />
          </View>

          <InlineError message={error} />

          <View style={localStyles.actionRow}>
            <View style={localStyles.actionCell}>
              <Action
                label="Approve & Issue Invite"
                busy={busy}
                disabled={!verified}
                onPress={() => setPendingDecision('approve')}
              />
            </View>
            <View style={localStyles.actionCell}>
              <Action
                label="Reject Request"
                danger
                busy={busy}
                onPress={() => setPendingDecision('reject')}
              />
            </View>
          </View>
        </>
      ) : null}

      <ConfirmationDialog
        visible={pendingDecision !== null}
        title={pendingDecision === 'approve' ? 'Confirm Approval' : 'Reject Request'}
        message={
          pendingDecision === 'approve'
            ? `Approve ${String(row.name ?? 'applicant')} with role ${role.replace(/_/g, ' ')}?`
            : 'Decline this membership request? The applicant will see a rejection status when checking their receipt.'
        }
        confirmLabel={pendingDecision === 'approve' ? 'Approve' : 'Reject'}
        destructive={pendingDecision === 'reject'}
        loading={busy}
        onCancel={() => setPendingDecision(null)}
        onConfirm={() => {
          if (pendingDecision) void decide(pendingDecision);
        }}
      />
    </Panel>
  );
}

export default function JoinRequests() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const [statusNotice, setStatusNotice] = useState<string | null>(null);
  const requests = useRemote<JoinRow[]>(() => data.centre.requests(), [state.user?._id]);

  if (state.user?.role !== 'center_head') {
    return (
      <Screen>
        <AppHeader title="Join Requests" onBack={goBack} />
        <Heading title="Access Restricted" />
        <Empty
          title="Centre Head Access Required"
          detail="Reviewing membership requests is restricted to facility administrators."
        />
      </Screen>
    );
  }

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={requests.loading}
          onRefresh={() => void requests.reload()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <AppHeader
        title="Join Requests"
        subtitle="Membership Intake Queue"
        onBack={goBack}
      />

      <Heading
        eyebrow="Intake Authorization"
        title="Pending Membership Applications"
        description="Prospective parents and clinicians who applied to join your centre. Independently verify identities before generating invitations."
      />

      {statusNotice ? (
        <NoticeBanner tone="teal" title="Decision Registered" message={statusNotice} />
      ) : null}

      <SectionHeading count={requests.data?.length}>Pending Verification</SectionHeading>

      <LoadState loading={requests.loading} error={requests.error} retry={() => void requests.reload()}>
        {requests.data?.length ? (
          <View style={{ gap: 8 }}>
            {requests.data.map((row) => (
              <RequestCard
                key={recordId(row)}
                row={row}
                reload={requests.reload}
                onSuccess={setStatusNotice}
              />
            ))}
          </View>
        ) : (
          <Empty
            title="No Pending Join Requests"
            detail="There are no prospective members awaiting centre review."
          />
        )}
      </LoadState>

      <Action label="Refresh Intake Queue" secondary onPress={() => void requests.reload()} />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  requestCard: {
    padding: 16,
    gap: 12,
  },
  requestHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: 8,
  },
  applicantName: {
    fontFamily: typography.font,
    fontSize: 16,
    fontWeight: '800',
    color: color.ink,
  },
  applicantMeta: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
    marginTop: 2,
  },
  roleChipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    marginVertical: 4,
  },
  roleChip: {
    borderWidth: 1,
    borderColor: color.divider,
    backgroundColor: color.surface,
    borderRadius: radius.md,
    paddingHorizontal: 12,
    paddingVertical: 8,
    minHeight: 40,
    justifyContent: 'center',
    alignItems: 'center',
  },
  roleChipSelected: {
    borderColor: color.primary,
    backgroundColor: color.primaryPale,
  },
  roleChipText: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '600',
    color: color.inkSecondary,
  },
  roleChipTextSelected: {
    color: color.primary,
    fontWeight: '700',
  },
  verifySwitchRow: {
    flexDirection: 'row',
    alignItems: 'center',
    paddingVertical: 10,
    borderTopWidth: 1,
    borderTopColor: color.divider,
  },
  verifyTitle: {
    fontFamily: typography.font,
    fontSize: 13,
    fontWeight: '700',
    color: color.ink,
  },
  verifySubtitle: {
    fontFamily: typography.font,
    fontSize: 11,
    color: color.inkMuted,
    marginTop: 2,
  },
  actionRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 10,
    marginTop: 4,
  },
  actionCell: {
    flexGrow: 1,
    minWidth: 136,
  },
  inviteBlock: {
    gap: 8,
    marginTop: 6,
  },
  inviteLinkText: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.primary,
    backgroundColor: color.slate50,
    padding: 10,
    borderRadius: radius.md,
    borderWidth: 1,
    borderColor: color.divider,
  },
});
