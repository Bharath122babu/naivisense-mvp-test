import React, { useMemo, useState } from 'react';
import { Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { workflows } from '../../src/api/workflowRuntime';
import { data } from '../../src/data/repositories';
import {
  prettyDate,
  recordId,
  sessionCentreDate,
  type Session,
  type SessionFeedback,
} from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { SessionFollowUpCard } from '../../src/components/clinical/SessionFollowUpCard';
import {
  getClinicalWorkflowCapabilities,
  isFeedbackNeedsFollowUp,
  resolveFeedbackReplyText,
} from '../../src/components/clinical/workflowSpecs';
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
  ProgressIndicator,
  Screen,
  SectionHeader,
  StatusBadge,
  Tag,
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { borders, colors, radius, shadow, space, typography, typographyStyles } from '../../src/theme/tokens';
import { useSafeBack } from '../../src/navigation/back';

type Item = Record<string, unknown>;
const field = (item: Item, key: string) => String(item[key] ?? '');

function FamilyReviewCard({
  item,
  onReload,
  onOpenSession,
}: {
  item: SessionFeedback;
  onReload: () => Promise<void>;
  onOpenSession: (sid: string) => void;
}) {
  const existingReply = resolveFeedbackReplyText(item) ?? '';
  const [reply, setReply] = useState(existingReply);
  const [confirmOpen, setConfirmOpen] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const id = recordId(item);
  const sid = item.session_id ? String(item.session_id) : '';
  const ratingNum = Number(item.rating ?? 0);
  const flagged = isFeedbackNeedsFollowUp(item);

  async function send() {
    setConfirmOpen(false);
    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      await workflows.replyFeedback(id, reply);
      await onReload();
      setFeedback('Response published to the child’s family.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Card
      variant={flagged ? 'status' : 'standard'}
      style={localStyles.itemCard}
    >
      <View style={localStyles.cardTopRow}>
        <View style={localStyles.tagCluster}>
          <Tag tone="blue" size="compact">
            {item.child_name || 'Family Feedback'}
          </Tag>
          {flagged ? (
            <Tag tone="amber" size="compact" icon="alert-triangle">
              Needs Follow-up
            </Tag>
          ) : existingReply ? (
            <Tag tone="teal" size="compact" icon="check-circle">
              Replied
            </Tag>
          ) : null}
        </View>
        <View style={localStyles.starsRow}>
          {[1, 2, 3, 4, 5].map((s) => (
            <Icon
              key={s}
              name="star"
              size={14}
              color={s <= ratingNum ? colors.warning : colors.border}
            />
          ))}
          <Text style={localStyles.ratingText}>{ratingNum}/5</Text>
        </View>
      </View>

      {item.scheduled_at ? (
        <Text style={localStyles.metaLine}>Session date: {prettyDate(item.scheduled_at)}</Text>
      ) : null}

      <Text style={localStyles.bodyText}>
        {item.comment || 'Submitted star rating without written comments.'}
      </Text>

      {feedback ? <NoticeBanner tone="teal" title="Reply Published" message={feedback} /> : null}
      <InlineError message={error} />

      <FormField
        label="Clinician Reply to Family"
        value={reply}
        onChange={setReply}
        type="multiline"
        placeholder="Acknowledge family feedback, address questions, or share next steps..."
      />

      <View style={localStyles.cardActions}>
        {sid ? (
          <Button
            label="Open Session"
            variant="outline"
            size="small"
            leadingIcon="calendar"
            fullWidth={false}
            onPress={() => onOpenSession(sid)}
          />
        ) : null}
        <Button
          label={existingReply ? 'Update Reply' : 'Send Reply to Family'}
          variant="primary"
          size="small"
          leadingIcon="check"
          fullWidth={false}
          loading={busy}
          disabled={!reply.trim() || reply.length > 2000}
          onPress={() => setConfirmOpen(true)}
        />
      </View>

      <ConfirmationDialog
        visible={confirmOpen}
        title="Publish Clinician Reply?"
        message="This reply will be visible to guardians in the family portal for this session."
        confirmLabel="Publish Reply"
        loading={busy}
        onCancel={() => setConfirmOpen(false)}
        onConfirm={() => void send()}
      />
    </Card>
  );
}

function ChangeRequestCard({
  item,
  onReload,
  onOpenSession,
}: {
  item: Item;
  onReload: () => Promise<void>;
  onOpenSession: (sid: string) => void;
}) {
  const [resolution, setResolution] = useState('');
  const [pendingDecision, setPendingDecision] = useState<'accepted' | 'declined' | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);

  const id = recordId(item);
  const sid = item.session_id ? String(item.session_id) : '';
  const pending = item.status === 'pending';
  const kind = field(item, 'kind');
  const childName = field(item, 'child_name');

  async function decide(status: 'accepted' | 'declined') {
    setPendingDecision(null);
    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      await workflows.decideChange(id, status, resolution);
      setResolution('');
      await onReload();
      setFeedback(`Appointment change request was ${status}.`);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Card variant={pending ? 'information' : 'standard'} style={localStyles.itemCard}>
      <View style={localStyles.cardTopRow}>
        <View style={localStyles.tagCluster}>
          {childName ? <Tag tone="blue" size="compact">{childName}</Tag> : null}
          <Tag tone={kind === 'cancel' ? 'red' : 'teal'} size="compact">
            {kind === 'reschedule' ? 'Reschedule' : 'Cancellation'}
          </Tag>
        </View>
        <StatusBadge status={field(item, 'status') || 'pending'} size="compact" />
      </View>

      {item.scheduled_at ? (
        <Text style={localStyles.metaLine}>
          Current appointment: {prettyDate(field(item, 'scheduled_at'))}
        </Text>
      ) : null}
      {item.requested_at ? (
        <Text style={localStyles.metaLine}>
          Requested new slot: {prettyDate(field(item, 'requested_at'))}
        </Text>
      ) : null}

      <Text style={localStyles.bodyText}>{field(item, 'reason')}</Text>

      {item.resolution ? (
        <View style={localStyles.resolutionBox}>
          <Text style={localStyles.resolutionHeading}>Centre Decision Note</Text>
          <Text style={localStyles.resolutionBody}>{field(item, 'resolution')}</Text>
        </View>
      ) : null}

      {feedback ? <NoticeBanner tone="teal" title="Decision Recorded" message={feedback} /> : null}
      <InlineError message={error} />

      {pending ? (
        <View style={localStyles.decisionBlock}>
          <FormField
            label="Required Explanation for Family"
            value={resolution}
            onChange={setResolution}
            type="multiline"
            placeholder="Explain why the request is accepted or declined..."
            required
          />
          <View style={localStyles.cardActions}>
            {sid ? (
              <Button
                label="View Session"
                variant="outline"
                size="small"
                fullWidth={false}
                onPress={() => onOpenSession(sid)}
              />
            ) : null}
            <Button
              label="Decline"
              variant="secondary"
              size="small"
              loading={busy}
              disabled={!resolution.trim()}
              fullWidth={false}
              onPress={() => setPendingDecision('declined')}
            />
            <Button
              label="Accept Change"
              variant="primary"
              size="small"
              leadingIcon="check"
              loading={busy}
              disabled={!resolution.trim()}
              fullWidth={false}
              onPress={() => setPendingDecision('accepted')}
            />
          </View>
        </View>
      ) : sid ? (
        <View style={localStyles.cardActions}>
          <Button
            label="Open Session"
            variant="outline"
            size="small"
            fullWidth={false}
            onPress={() => onOpenSession(sid)}
          />
        </View>
      ) : null}

      <ConfirmationDialog
        visible={pendingDecision !== null}
        title={
          pendingDecision === 'accepted'
            ? 'Accept Appointment Change?'
            : 'Decline Appointment Change Request?'
        }
        message={
          pendingDecision === 'accepted'
            ? 'Accepting will immediately update or cancel the scheduled session on the centre calendar and notify the family.'
            : 'Declining keeps the existing scheduled session unchanged and sends your explanation to the family.'
        }
        confirmLabel={pendingDecision === 'accepted' ? 'Accept Request' : 'Decline Request'}
        loading={busy}
        onCancel={() => setPendingDecision(null)}
        onConfirm={() => {
          if (pendingDecision) void decide(pendingDecision);
        }}
      />
    </Card>
  );
}

export default function ReviewsScreen() {
  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();
  const role = state.user?.role ?? '';
  const caps = getClinicalWorkflowCapabilities(role);
  const parent = role === 'parent';
  const staffSupervisionAllowed = caps.canReplySessionFeedback;

  const [parentTab, setParentTab] = useState<'pending' | 'submitted' | 'changes'>('pending');
  const [staffTab, setStaffTab] = useState<'feedback' | 'changes' | 'followups'>('feedback');

  const pending = useRemote(
    () => (parent ? data.sessions.pendingFeedback() : Promise.resolve([])),
    [state.user?._id, parent]
  );
  const myFeedback = useRemote(
    () => (parent ? data.sessions.myFeedback() : Promise.resolve([])),
    [state.user?._id, parent]
  );
  const family = useRemote(
    () => (staffSupervisionAllowed ? data.sessions.feedbackList() : Promise.resolve([])),
    [state.user?._id, staffSupervisionAllowed]
  );
  const summary = useRemote(
    () => (staffSupervisionAllowed ? data.sessions.feedbackSummary(30) : Promise.resolve(null)),
    [state.user?._id, staffSupervisionAllowed]
  );
  const changes = useRemote(
    () =>
      parent || staffSupervisionAllowed ? data.sessions.changes() : Promise.resolve([]),
    [state.user?._id, parent, staffSupervisionAllowed]
  );
  const followups = useRemote<Session[]>(
    () =>
      staffSupervisionAllowed
        ? (data.sessions.followups() as unknown as Promise<Session[]>)
        : Promise.resolve([]),
    [state.user?._id, staffSupervisionAllowed]
  );
  const context = useRemote(() => data.sessions.calendarContext(), [state.user?._id]);

  const refreshAll = async () => {
    await Promise.allSettled([
      pending.reload(),
      myFeedback.reload(),
      family.reload(),
      summary.reload(),
      changes.reload(),
      followups.reload(),
    ]);
  };

  const pendingChangesCount = useMemo(
    () => (changes.data ?? []).filter((c) => c.status === 'pending').length,
    [changes.data]
  );
  const followUpAttentionFeedbackCount = useMemo(
    () => (family.data ?? []).filter((fb) => isFeedbackNeedsFollowUp(fb)).length,
    [family.data]
  );

  const openSession = (sid: string) =>
    router.push({ pathname: '/(app)/session/[id]', params: { id: sid } });

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={pending.loading || family.loading || changes.loading}
          onRefresh={() => void refreshAll()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        eyebrow={parent ? 'Family Experience' : 'Clinical Supervision'}
        title={parent ? 'Session Feedback & Requests' : 'Reviews, Requests & Follow-ups'}
        subtitle={
          parent
            ? 'Share session ratings and track appointment change requests'
            : 'Family experience feedback, schedule change approvals, and clinical follow-ups'
        }
        onBack={goBack}
      />

      {!parent && !staffSupervisionAllowed ? (
        <NoticeBanner
          tone="info"
          title="Supervision Queue Restricted"
          message="Session feedback, reschedule approvals, and session follow-ups are managed by Therapists, Lead Therapists, and Centre Heads."
        />
      ) : parent ? (
        <>
          <View style={localStyles.tabBar}>
            {(
              [
                { id: 'pending', label: `Due (${pending.data?.length ?? 0})` },
                { id: 'submitted', label: `Submitted (${myFeedback.data?.length ?? 0})` },
                { id: 'changes', label: `Requests (${changes.data?.length ?? 0})` },
              ] as const
            ).map((t) => {
              const active = parentTab === t.id;
              return (
                <Pressable
                  key={t.id}
                  accessibilityRole="tab"
                  accessibilityState={{ selected: active }}
                  onPress={() => setParentTab(t.id)}
                  style={[localStyles.tabBtn, active && localStyles.tabBtnActive]}
                >
                  <Text style={[localStyles.tabText, active && localStyles.tabTextActive]}>
                    {t.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {parentTab === 'pending' ? (
            <LoadState loading={pending.loading} error={pending.error} retry={() => void pending.reload()}>
              <SectionHeader
                title="Completed Sessions Awaiting Feedback"
                count={pending.data?.length ?? 0}
              />
              {pending.data?.length ? (
                pending.data.map((s) => (
                  <Card
                    key={s._id}
                    variant="interactive"
                    leadingIcon="reviews"
                    eyebrow={sessionCentreDate(s)}
                    title={(s.therapy_type || s.session_type || s.type || 'Therapy Session').replace(/_/g, ' ')}
                    subtitle={s.child_name ? `Child: ${s.child_name}` : undefined}
                    trailing={<Tag tone="teal" size="compact">Leave Feedback</Tag>}
                    onPress={() => openSession(s._id)}
                    style={{ marginBottom: space.sm }}
                  />
                ))
              ) : (
                <EmptyState
                  title="No feedback due"
                  detail="All your completed therapy sessions have been reviewed."
                  icon="check-circle"
                />
              )}
            </LoadState>
          ) : parentTab === 'submitted' ? (
            <LoadState
              loading={myFeedback.loading}
              error={myFeedback.error}
              retry={() => void myFeedback.reload()}
            >
              <SectionHeader
                title="Your Submitted Feedback"
                count={myFeedback.data?.length ?? 0}
              />
              {myFeedback.data?.length ? (
                myFeedback.data.map((fb) => {
                  const replyText = resolveFeedbackReplyText(fb);
                  return (
                    <Card
                      key={recordId(fb)}
                      variant="standard"
                      style={localStyles.itemCard}
                    >
                      <View style={localStyles.cardTopRow}>
                        <Tag tone="teal" size="compact">
                          {fb.child_name || 'Session Review'}
                        </Tag>
                        <Text style={localStyles.ratingText}>{fb.rating ?? 0}/5 Stars</Text>
                      </View>
                      {fb.scheduled_at ? (
                        <Text style={localStyles.metaLine}>
                          Session: {prettyDate(fb.scheduled_at)}
                        </Text>
                      ) : null}
                      <Text style={localStyles.bodyText}>
                        {fb.comment || 'No written comment.'}
                      </Text>
                      {replyText ? (
                        <View style={localStyles.resolutionBox}>
                          <Text style={localStyles.resolutionHeading}>Clinician Response</Text>
                          <Text style={localStyles.resolutionBody}>{replyText}</Text>
                        </View>
                      ) : null}
                      {fb.session_id ? (
                        <View style={localStyles.cardActions}>
                          <Button
                            label="Open Session"
                            variant="outline"
                            size="small"
                            fullWidth={false}
                            onPress={() => openSession(String(fb.session_id))}
                          />
                        </View>
                      ) : null}
                    </Card>
                  );
                })
              ) : (
                <EmptyState
                  title="No submitted reviews yet"
                  detail="Feedback shared after completed sessions will appear here along with therapist replies."
                  icon="reviews"
                />
              )}
            </LoadState>
          ) : (
            <LoadState loading={changes.loading} error={changes.error} retry={() => void changes.reload()}>
              <SectionHeader
                title="Appointment Change Requests"
                count={changes.data?.length ?? 0}
              />
              {(changes.data ?? []).length ? (
                changes.data!.map((row) => (
                  <Card key={recordId(row)} variant="standard" style={localStyles.itemCard}>
                    <View style={localStyles.cardTopRow}>
                      <Tag tone={row.kind === 'cancel' ? 'red' : 'blue'} size="compact">
                        {row.kind === 'reschedule' ? 'Reschedule' : 'Cancellation'}
                      </Tag>
                      <StatusBadge status={String(row.status ?? 'pending')} size="compact" />
                    </View>
                    {row.requested_at ? (
                      <Text style={localStyles.metaLine}>
                        Requested time: {prettyDate(String(row.requested_at))}
                      </Text>
                    ) : null}
                    <Text style={localStyles.bodyText}>{String(row.reason ?? '')}</Text>
                    {row.resolution ? (
                      <View style={localStyles.resolutionBox}>
                        <Text style={localStyles.resolutionHeading}>Centre Response</Text>
                        <Text style={localStyles.resolutionBody}>{String(row.resolution)}</Text>
                      </View>
                    ) : null}
                    {row.session_id ? (
                      <View style={localStyles.cardActions}>
                        <Button
                          label="Open Session"
                          variant="outline"
                          size="small"
                          fullWidth={false}
                          onPress={() => openSession(String(row.session_id))}
                        />
                      </View>
                    ) : null}
                  </Card>
                ))
              ) : (
                <EmptyState
                  title="No change requests"
                  detail="Reschedule or cancellation requests submitted from a scheduled session appear here."
                  icon="calendar"
                />
              )}
            </LoadState>
          )}
        </>
      ) : (
        <>
          {/* 30-day Family Experience Summary Card */}
          {summary.data ? (
            <Card
              variant="clinical"
              leadingIcon="star"
              eyebrow="Last 30 Days Experience"
              title={
                summary.data.average_rating !== null
                  ? `${summary.data.average_rating} / 5 Average Rating`
                  : 'No Ratings Recorded (Last 30 Days)'
              }
              subtitle={summary.data.measure}
              trailing={
                <Tag tone="teal" size="compact">
                  {summary.data.count} review{summary.data.count === 1 ? '' : 's'}
                </Tag>
              }
              style={{ marginBottom: space.md }}
            >
              {summary.data.count > 0 ? (
                <ProgressIndicator
                  value={summary.data.average_rating ?? 0}
                  max={5}
                  label="Care Satisfaction Index"
                  valueText={`${summary.data.average_rating ?? 0} / 5`}
                  tone={(summary.data.average_rating ?? 5) >= 4 ? 'teal' : 'warning'}
                />
              ) : null}
            </Card>
          ) : null}

          <View style={localStyles.tabBar}>
            {(
              [
                {
                  id: 'feedback',
                  label: `Feedback (${family.data?.length ?? 0})`,
                },
                {
                  id: 'changes',
                  label: `Requests (${pendingChangesCount})`,
                },
                {
                  id: 'followups',
                  label: `Follow-ups (${followups.data?.length ?? 0})`,
                },
              ] as const
            ).map((t) => {
              const active = staffTab === t.id;
              return (
                <Pressable
                  key={t.id}
                  accessibilityRole="tab"
                  accessibilityState={{ selected: active }}
                  onPress={() => setStaffTab(t.id)}
                  style={[localStyles.tabBtn, active && localStyles.tabBtnActive]}
                >
                  <Text style={[localStyles.tabText, active && localStyles.tabTextActive]}>
                    {t.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {staffTab === 'feedback' ? (
            <LoadState loading={family.loading} error={family.error} retry={() => void family.reload()}>
              <SectionHeader
                title="Family Experience Feedback"
                subtitle={
                  followUpAttentionFeedbackCount > 0
                    ? `${followUpAttentionFeedbackCount} low-rating review(s) awaiting reply`
                    : undefined
                }
                count={family.data?.length ?? 0}
              />
              {(family.data ?? []).length ? (
                family.data!.map((item) => (
                  <FamilyReviewCard
                    key={recordId(item)}
                    item={item}
                    onReload={async () => {
                      await Promise.allSettled([family.reload(), summary.reload()]);
                    }}
                    onOpenSession={openSession}
                  />
                ))
              ) : (
                <EmptyState
                  title="No family feedback yet"
                  detail="Completed session ratings and caregiver comments will appear here."
                  icon="reviews"
                />
              )}
            </LoadState>
          ) : staffTab === 'changes' ? (
            <LoadState loading={changes.loading} error={changes.error} retry={() => void changes.reload()}>
              <SectionHeader
                title="Appointment Change Requests"
                count={changes.data?.length ?? 0}
              />
              {(changes.data ?? []).length ? (
                changes.data!.map((item) => (
                  <ChangeRequestCard
                    key={recordId(item)}
                    item={item}
                    onReload={async () => {
                      await changes.reload();
                    }}
                    onOpenSession={openSession}
                  />
                ))
              ) : (
                <EmptyState
                  title="No change requests"
                  detail="Family reschedule or cancellation requests appear here for centre review."
                  icon="calendar"
                />
              )}
            </LoadState>
          ) : (
            <LoadState
              loading={followups.loading}
              error={followups.error}
              retry={() => void followups.reload()}
            >
              <SectionHeader
                title="Open Session Follow-ups"
                count={followups.data?.length ?? 0}
              />
              {(followups.data ?? []).length ? (
                followups.data!.map((s) => (
                  <View key={s._id} style={{ marginBottom: space.md }}>
                    <Card
                      variant="interactive"
                      eyebrow={sessionCentreDate(s)}
                      title={`${s.child_name || 'Assigned Child'} · ${(s.type || s.therapy_type || 'Session').replace(/_/g, ' ')}`}
                      subtitle="Tap card to inspect full clinical session record"
                      onPress={() => openSession(s._id)}
                    />
                    <SessionFollowUpCard
                      session={s}
                      role={role}
                      currentUserId={recordId(state.user)}
                      centerTodayKey={context.data?.center_now?.slice(0, 10)}
                      onSaved={async () => {
                        await followups.reload();
                      }}
                    />
                  </View>
                ))
              ) : (
                <EmptyState
                  title="No open session follow-ups"
                  detail="Follow-up tasks assigned from session notes or supervision appear here until resolved."
                  icon="check-circle"
                />
              )}
            </LoadState>
          )}
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  tabBar: {
    flexDirection: 'row',
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: 3,
    marginBottom: space.md,
  },
  tabBtn: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'center',
    paddingVertical: space.sm,
    paddingHorizontal: space.xs,
    borderRadius: radius.sm,
    minHeight: 40,
  },
  tabBtnActive: {
    backgroundColor: colors.surface,
    ...shadow.sm,
  },
  tabText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
    textAlign: 'center',
  },
  tabTextActive: {
    color: colors.primary,
    fontWeight: typography.weight.semibold,
  },
  itemCard: {
    marginBottom: space.md,
    gap: space.sm,
  },
  cardTopRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  tagCluster: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  starsRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 3,
  },
  ratingText: {
    ...typographyStyles.label,
    marginLeft: 4,
    color: colors.primary,
  },
  metaLine: {
    ...typographyStyles.caption,
  },
  bodyText: {
    ...typographyStyles.body,
  },
  decisionBlock: {
    marginTop: space.xs,
  },
  cardActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
  },
  resolutionBox: {
    backgroundColor: colors.surfaceSoftTeal,
    borderRadius: radius.md,
    borderLeftWidth: 3,
    borderLeftColor: colors.accent,
    padding: space.md,
    gap: 4,
  },
  resolutionHeading: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.accentDeep,
  },
  resolutionBody: {
    ...typographyStyles.body,
  },
});
