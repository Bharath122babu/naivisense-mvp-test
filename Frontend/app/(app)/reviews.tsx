import React, { useState } from 'react';
import { Alert, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { workflows } from '../../src/api/workflowRuntime';
import { data } from '../../src/data/repositories';
import { prettyDate, recordId, sessionCentreDate } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { ResourceList } from '../../src/components/ResourceList';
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
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';
import { Icon } from '../../src/components/Icons';
import { useSafeBack } from '../../src/navigation/back';

type Item = Record<string, unknown>;
const field = (item: Item, key: string) => String(item[key] ?? '');

function FamilyReview({ item, reload }: { item: Item; reload: () => Promise<void> }) {
  const [reply, setReply] = useState(field(item, 'reply'));
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const id = recordId(item);
  const ratingNum = Number(field(item, 'rating')) || 0;

  async function send() {
    setBusy(true);
    setError(null);
    try {
      await workflows.replyFeedback(id, reply);
      await reload();
      Alert.alert('Response Saved', 'Your response is now published to the child’s family.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Panel style={localStyles.reviewCard}>
      <View style={localStyles.reviewHeader}>
        <Tag tone="blue">{field(item, 'child_name') || 'Family review'}</Tag>
        <View style={localStyles.starsRow}>
          {[1, 2, 3, 4, 5].map((s) => (
            <Icon
              key={s}
              name="star"
              size={14}
              color={s <= ratingNum ? color.warning : color.slate300}
            />
          ))}
          <Text style={localStyles.ratingText}>{ratingNum}/5</Text>
        </View>
      </View>

      <Text style={styles.body}>{field(item, 'comment') || 'No written feedback provided.'}</Text>

      <Input
        label="Clinician Professional Reply"
        value={reply}
        onChange={setReply}
        multiline
        placeholder="Acknowledge feedback, summarize follow-up actions..."
      />

      <InlineError message={error} />

      <Action
        label={item.reply ? 'Update Clinician Reply' : 'Send Reply to Family'}
        busy={busy}
        disabled={!reply.trim() || reply.length > 2000}
        onPress={() =>
          Alert.alert(
            'Confirm Clinician Response',
            'This message will be visible to guardians in their family portal.',
            [
              { text: 'Cancel', style: 'cancel' },
              { text: 'Publish Reply', onPress: () => void send() },
            ]
          )
        }
      />
    </Panel>
  );
}

function ChangeRequest({ item, reload }: { item: Item; reload: () => Promise<void> }) {
  const [resolution, setResolution] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const id = recordId(item);
  const pending = item.status === 'pending';
  const kind = field(item, 'kind');

  async function decide(status: 'accepted' | 'declined') {
    setBusy(true);
    setError(null);
    try {
      await workflows.decideChange(id, status, resolution);
      setResolution('');
      await reload();
      Alert.alert('Decision Registered', `The appointment change request was ${status}.`);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Panel style={localStyles.changeCard}>
      <View style={localStyles.changeHeader}>
        <Tag tone={pending ? 'amber' : 'green'}>
          {field(item, 'status') || 'Unknown'}
        </Tag>
        <Text style={localStyles.changeKind}>
          {kind === 'reschedule' ? 'Reschedule Request' : 'Cancellation Request'}
        </Text>
      </View>

      <Text style={styles.body}>{field(item, 'reason')}</Text>

      {item.requested_at ? (
        <Text style={styles.small}>
          Requested on: {prettyDate(field(item, 'requested_at'))}
        </Text>
      ) : null}

      {pending && (
        <View style={localStyles.decisionBlock}>
          <Input
            label="Required Family Explanation"
            value={resolution}
            onChange={setResolution}
            multiline
            placeholder="Explain reason for accepting or declining the change..."
          />
          <InlineError message={error} />

          <View style={localStyles.actionRow}>
            <View style={{ flex: 1 }}>
              <Action
                label="Accept Request"
                busy={busy}
                disabled={!resolution.trim()}
                onPress={() =>
                  Alert.alert(
                    'Accept Appointment Change',
                    'This decision modifies or cancels the scheduled appointment on the centre calendar. Continue?',
                    [
                      { text: 'Back', style: 'cancel' },
                      { text: 'Accept', onPress: () => void decide('accepted') },
                    ]
                  )
                }
              />
            </View>
            <View style={{ flex: 1 }}>
              <Action
                label="Decline"
                secondary
                busy={busy}
                disabled={!resolution.trim()}
                onPress={() =>
                  Alert.alert(
                    'Decline Change Request',
                    'The existing appointment will remain unchanged on the schedule.',
                    [
                      { text: 'Back', style: 'cancel' },
                      { text: 'Decline', onPress: () => void decide('declined') },
                    ]
                  )
                }
              />
            </View>
          </View>
        </View>
      )}
    </Panel>
  );
}

export default function Reviews() {
  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();
  const parent = state.user?.role === 'parent';

  const pending = useRemote(
    () => (parent ? data.sessions.pendingFeedback() : Promise.resolve([])),
    [state.user?._id]
  );
  const family = useRemote(
    () => (parent ? Promise.resolve([]) : data.sessions.feedbackList()),
    [state.user?._id]
  );
  const changes = useRemote(
    () => data.sessions.changes(),
    [state.user?._id]
  );

  return (
    <Screen>
      <AppHeader
        title="Session Reviews & Requests"
        subtitle={parent ? 'Care Experience & Feedback' : 'Clinical Supervision Queue'}
        onBack={goBack}
      />

      <Heading
        eyebrow="Supervision & Experience"
        title={parent ? 'Your Session Feedback' : 'Supervision & Feedback Queue'}
        description="Family feedback and appointment change requests are managed by authorized workflows. Decisions are permanently audited."
      />

      {parent ? (
        <>
          <SectionHeading count={pending.data?.length}>
            Sessions Awaiting Your Feedback
          </SectionHeading>
          <LoadState loading={pending.loading} error={pending.error} retry={() => void pending.reload()}>
            {pending.data?.length ? (
              pending.data.map((s) => (
                <Panel key={s._id} style={{ paddingVertical: 4 }}>
                  <RecordRow
                    title={s.therapy_type || s.session_type || 'Completed Therapy Session'}
                    description={sessionCentreDate(s)}
                    right="Leave Feedback"
                    onPress={() =>
                      router.push({ pathname: '/(app)/session/[id]', params: { id: s._id } })
                    }
                  />
                </Panel>
              ))
            ) : (
              <Empty
                title="No Feedback Due"
                detail="All your completed therapy sessions have been reviewed. Thank you!"
              />
            )}
          </LoadState>

          <SectionHeading count={(changes.data ?? []).length}>
            Appointment Change Status
          </SectionHeading>
          <LoadState loading={changes.loading} error={changes.error} retry={() => void changes.reload()}>
            {(changes.data ?? []).length ? (
              changes.data!.map((row) => (
                <Panel key={recordId(row)}>
                  <Tag tone={row.status === 'accepted' ? 'green' : row.status === 'declined' ? 'red' : 'amber'}>
                    {String(row.status ?? 'Pending')}
                  </Tag>
                  <Text style={[styles.body, { marginTop: 6 }]}>{String(row.reason ?? '')}</Text>
                </Panel>
              ))
            ) : (
              <Empty
                title="No Change Requests"
                detail="You have not requested any appointment changes or cancellations."
              />
            )}
          </LoadState>
        </>
      ) : (
        <>
          <SectionHeading count={(family.data ?? []).length}>
            Family Experience Feedback
          </SectionHeading>
          <LoadState loading={family.loading} error={family.error} retry={() => void family.reload()}>
            {(family.data ?? []).length ? (
              (family.data ?? []).map((item) => (
                <FamilyReview
                  key={recordId(item)}
                  item={item as unknown as Item}
                  reload={family.reload}
                />
              ))
            ) : (
              <Empty
                title="No Family Feedback"
                detail="There are no parent reviews pending your clinician response."
              />
            )}
          </LoadState>

          <SectionHeading count={(changes.data ?? []).length}>
            Appointment Change Requests
          </SectionHeading>
          <LoadState loading={changes.loading} error={changes.error} retry={() => void changes.reload()}>
            {(changes.data ?? []).length ? (
              (changes.data ?? []).map((item) => (
                <ChangeRequest key={recordId(item)} item={item} reload={changes.reload} />
              ))
            ) : (
              <Empty
                title="No Change Requests"
                detail="No families or clinicians have pending reschedule/cancellation requests."
              />
            )}
          </LoadState>

          <ResourceList
            title="Open Session Follow-ups"
            loader={data.sessions.followups}
            titleKeys={['resolution', 'status', 'owner_id']}
          />
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  reviewCard: {
    padding: 16,
    gap: 10,
    marginBottom: 8,
  },
  reviewHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  starsRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 3,
  },
  ratingText: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '700',
    color: color.ink,
    marginLeft: 4,
  },
  changeCard: {
    padding: 16,
    gap: 10,
    marginBottom: 8,
  },
  changeHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  changeKind: {
    fontFamily: typography.font,
    fontSize: 14,
    fontWeight: '700',
    color: color.ink,
  },
  decisionBlock: {
    marginTop: 6,
    gap: 8,
  },
  actionRow: {
    flexDirection: 'row',
    gap: 10,
  },
});
