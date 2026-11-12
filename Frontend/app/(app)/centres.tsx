import React, { useState } from 'react';
import { Alert, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { workflows } from '../../src/api/workflowRuntime';
import type { CentreStatusAction } from '../../src/api/workflows';
import { data } from '../../src/data/repositories';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  Input,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';
import { Icon } from '../../src/components/Icons';
import { useSafeBack } from '../../src/navigation/back';

type Row = Record<string, unknown>;

function CentreCard({ row, reload }: { row: Row; reload: () => Promise<void> }) {
  const [reason, setReason] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const status = String(row.status ?? '');
  const actions: CentreStatusAction[] =
    status === 'pending'
      ? ['approve', 'reject']
      : status === 'active'
      ? ['suspend']
      : status === 'suspended'
      ? ['reactivate']
      : [];

  async function transition(action: CentreStatusAction) {
    setBusy(true);
    setError(null);
    try {
      await workflows.transitionCentre(recordId(row), action, reason);
      setReason('');
      await reload();
      Alert.alert('Status Updated', `Centre ${action} request completed successfully.`);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const tone = status === 'active' ? 'green' : status === 'suspended' ? 'red' : 'amber';

  return (
    <Panel style={localStyles.centreCard}>
      <View style={localStyles.cardHeader}>
        <View style={{ flex: 1 }}>
          <Text style={localStyles.centreTitle}>{String(row.center_name ?? 'Clinical Centre')}</Text>
          <Text style={localStyles.centreSubtitle}>
            Head: {String(row.head_name ?? 'Unassigned')} · {String(row.city ?? 'Location not specified')}
          </Text>
        </View>
        <Tag tone={tone}>{status.toUpperCase() || 'UNKNOWN'}</Tag>
      </View>

      <View style={localStyles.detailsGrid}>
        <Labeled label="Registration No." value={String(row.registration_number ?? '—')} />
        <Labeled label="Administrative Contact" value={String(row.email ?? '—')} />
        {row.status_reason ? (
          <Labeled label="Status Modification Reason" value={String(row.status_reason)} />
        ) : null}
      </View>

      {actions.some((a) => a === 'reject' || a === 'suspend') && (
        <Input
          label="Mandatory Reason for Rejection / Suspension (5–1,000 characters)"
          value={reason}
          onChange={setReason}
          multiline
          placeholder="State clinical, regulatory or security justification..."
        />
      )}

      <InlineError message={error} />

      <View style={localStyles.actionRow}>
        {actions.map((action) => (
          <View key={action} style={{ flex: 1 }}>
            <Action
              label={`${action.charAt(0).toUpperCase() + action.slice(1)} Centre`}
              danger={action === 'reject' || action === 'suspend'}
              busy={busy}
              disabled={(action === 'reject' || action === 'suspend') && reason.trim().length < 5}
              onPress={() =>
                Alert.alert(
                  `Confirm ${action.toUpperCase()}`,
                  action === 'suspend'
                    ? 'Suspending this centre immediately revokes all active clinician and guardian sessions for this centre. Continue?'
                    : `Apply action "${action}" to ${String(row.center_name ?? 'this centre')}?`,
                  [
                    { text: 'Cancel', style: 'cancel' },
                    {
                      text: 'Confirm Action',
                      style: action === 'suspend' || action === 'reject' ? 'destructive' : 'default',
                      onPress: () => void transition(action),
                    },
                  ]
                )
              }
            />
          </View>
        ))}
      </View>
    </Panel>
  );
}

export default function Centres() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const list = useRemote(
    () => (state.user?.role === 'platform_admin' ? data.centre.approvals() : Promise.resolve([])),
    [state.user?._id]
  );

  return (
    <Screen>
      <AppHeader
        title="Platform Centres"
        subtitle="Administrator Facility Registry"
        onBack={goBack}
      />

      <Heading
        eyebrow="Platform Administration"
        title="Centre Authorizations & Approvals"
        description="Global facility registry. Approvals and suspensions are executed with cryptographic token revocation across affected accounts."
      />

      {state.user?.role !== 'platform_admin' ? (
        <Empty
          title="Access Prohibited"
          detail="Platform administrator credentials are required to inspect or manage facility authorizations."
        />
      ) : (
        <>
          <SectionHeading count={list.data?.length}>Registered Healthcare Facilities</SectionHeading>
          <LoadState loading={list.loading} error={list.error} retry={() => void list.reload()}>
            {(list.data ?? []).length ? (
              (list.data ?? []).map((row) => (
                <CentreCard key={recordId(row)} row={row} reload={list.reload} />
              ))
            ) : (
              <Empty
                title="No Centre Records"
                detail="There are no pending or registered centres awaiting review."
              />
            )}
          </LoadState>
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  centreCard: {
    padding: 16,
    gap: 12,
    marginBottom: 8,
  },
  cardHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: 8,
  },
  centreTitle: {
    fontFamily: typography.font,
    fontSize: 16,
    fontWeight: '800',
    color: color.ink,
  },
  centreSubtitle: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
    marginTop: 2,
  },
  detailsGrid: {
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
    gap: 6,
  },
  actionRow: {
    flexDirection: 'row',
    gap: 8,
    marginTop: 4,
  },
});
