import React, { useState } from 'react';
import { Alert, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import { createDietRequestPayload, transitionDietRequest } from '../../../src/api/dietRequests';
import { data } from '../../../src/data/repositories';
import { recordId } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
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
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../../src/components/Ui';
import { color, radius, typography } from '../../../src/theme/tokens';
import { Icon } from '../../../src/components/Icons';
import { useSafeBack } from '../../../src/navigation/back';

interface DietRequestRow {
  _id: string;
  child_id: string;
  reason: string;
  status: string;
  notes?: string;
  assigned_dietician_id?: string | null;
}

export default function DietQueue() {
  const { childId } = useLocalSearchParams<{ childId?: string }>();
  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();
  const role = state.user?.role;
  const canCreate = role === 'therapist' || role === 'center_head';
  const canReview = role === 'dietician';
  const canView = canCreate || canReview || role === 'lead_therapist';

  const [reason, setReason] = useState('');
  const [notes, setNotes] = useState('');
  const [formChild] = useState(typeof childId === 'string' ? childId : '');
  const [busy, setBusy] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [created, setCreated] = useState(false);

  const requests = useRemote(
    () => (canView ? data.utility.dietRequests() : Promise.resolve([])),
    [state.user?._id, role]
  );

  if (!canView) {
    return (
      <Screen>
        <AppHeader title="Diet Requests" onBack={goBack} />
        <Heading
          title="Access Restricted"
          description="You do not have clinical permission to access the nutrition request queue."
        />
      </Screen>
    );
  }

  async function create() {
    if (busy || created) return;
    let payload: ReturnType<typeof createDietRequestPayload>;
    try {
      payload = createDietRequestPayload({ childId: formChild, reason, notes });
    } catch (e) {
      setError(asMessage(e));
      return;
    }
    setBusy('create');
    setError(null);
    try {
      await api.post('/diet-requests', payload);
      setCreated(true);
      setReason('');
      setNotes('');
      await requests.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy('');
    }
  }

  async function advance(item: DietRequestRow, next: 'accepted' | 'in_progress') {
    if (busy) return;
    let action: ReturnType<typeof transitionDietRequest>;
    try {
      action = transitionDietRequest(item._id, item.status, next);
    } catch (e) {
      setError(asMessage(e));
      return;
    }
    setBusy(item._id);
    setError(null);
    try {
      await api.patch(action.path, action.body);
      await requests.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy('');
    }
  }

  return (
    <Screen>
      <AppHeader
        title="Nutrition Requests"
        subtitle="Dietician Clinical Queue"
        onBack={goBack}
      />

      <Heading
        eyebrow="Clinical Nutrition Coordination"
        title="Diet Plan Request Queue"
        description="Centre requests for pediatric meal plans. Dieticians review clinical reasons and author tailored plans."
      />

      {canCreate && formChild ? (
        <Panel style={localStyles.createCard}>
          <SectionHeading>Request Nutritional Evaluation for Child</SectionHeading>
          <Input
            label="Clinical Reason & Symptoms"
            value={reason}
            onChange={setReason}
            multiline
            placeholder="e.g. Selective eating, sensory food refusal, gastrointestinal discomfort..."
          />
          <Input
            label="Additional Dietary Observations"
            value={notes}
            onChange={setNotes}
            multiline
            placeholder="Family mealtime routines, known texture preferences..."
          />

          {!created ? (
            <Action
              label="Submit Request to Dietician"
              busy={busy === 'create'}
              disabled={!reason.trim() || !!busy}
              onPress={() =>
                Alert.alert(
                  'Submit Nutrition Request?',
                  'This sends a formal referral to the centre dietician team.',
                  [
                    { text: 'Back', style: 'cancel' },
                    { text: 'Submit Request', onPress: () => void create() },
                  ]
                )
              }
            />
          ) : (
            <NoticeBanner
              tone="teal"
              title="Referral Registered"
              message="Diet plan referral submitted to the clinical team. It now appears in the active queue below."
            />
          )}
        </Panel>
      ) : null}

      <InlineError message={error} />

      <SectionHeading count={requests.data?.length}>Active Centre Requests</SectionHeading>

      <LoadState loading={requests.loading} error={requests.error} retry={() => void requests.reload()}>
        {requests.data?.length ? (
          requests.data.map((item) => {
            const row = item as unknown as DietRequestRow;
            const key = recordId(row);
            const status = String(row.status || 'unknown');
            const mayAdvance = canReview && ['requested', 'accepted'].includes(status);
            const next = status === 'requested' ? 'accepted' : 'in_progress';
            const statusTone =
              status === 'completed' ? 'green' : status === 'in_progress' ? 'blue' : 'amber';

            return (
              <Panel key={key || String(row.child_id)} style={localStyles.requestCard}>
                <View style={localStyles.requestHeader}>
                  <Text style={localStyles.requestTitle}>
                    {String(row.reason || 'Diet plan requested')}
                  </Text>
                  <Tag tone={statusTone}>
                    {status.replace(/_/g, ' ').toUpperCase()}
                  </Tag>
                </View>

                <Text style={localStyles.childRef}>Child ID: {row.child_id}</Text>

                {row.notes ? (
                  <Text style={styles.body}>{row.notes}</Text>
                ) : null}

                {mayAdvance && (
                  <Action
                    busy={busy === key}
                    disabled={!!busy}
                    label={status === 'requested' ? 'Accept Referral' : 'Start Nutrition Plan'}
                    secondary
                    onPress={() => void advance(row, next)}
                  />
                )}

                {canReview && status !== 'completed' && (
                  <Action
                    label="Author New Diet Plan for Child"
                    disabled={!/^[a-f\d]{24}$/.test(row.child_id)}
                    onPress={() =>
                      router.push({
                        pathname: '/(app)/diet/new',
                        params: { childId: row.child_id, requestId: key },
                      })
                    }
                  />
                )}
              </Panel>
            );
          })
        ) : (
          <Empty
            title="No Active Requests"
            detail="The centre nutrition queue has no pending referrals or evaluations."
          />
        )}
      </LoadState>

      <Action label="Refresh Referral Queue" secondary onPress={() => void requests.reload()} />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  createCard: {
    padding: 16,
    gap: 10,
    marginBottom: 8,
  },
  requestCard: {
    padding: 16,
    gap: 10,
    marginBottom: 8,
  },
  requestHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: 8,
  },
  requestTitle: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '700',
    color: color.ink,
    flex: 1,
  },
  childRef: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
  },
});
