import React, { useEffect, useState } from 'react';
import { Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { SessionNotesEditor } from '../../../src/components/SessionNotesEditor';
import { SessionActions } from '../../../src/components/SessionActions';
import { SessionEditPanel } from '../../../src/components/SessionEditPanel';
import { SessionFollowUpCard } from '../../../src/components/clinical/SessionFollowUpCard';
import { SessionCalendarStatusCard } from '../../../src/components/clinical/SessionCalendarStatusCard';
import {
  getClinicalWorkflowCapabilities,
  resolveFeedbackReplyText,
} from '../../../src/components/clinical/workflowSpecs';
import { formatSessionWallClock } from '../../../src/components/dashboards/helpers';
import { useAuth } from '../../../src/auth/AuthProvider';
import { ApiError, asMessage } from '../../../src/api/client';
import { data } from '../../../src/data/repositories';
import type { CalendarContext, Session, SessionFeedback } from '../../../src/data/domain';
import { personName, recordId } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import { locationService } from '../../../src/services/LocationService';
import {
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  FormField,
  InlineError,
  Labeled,
  LoadState,
  NoticeBanner,
  PageHeader,
  Screen,
  SectionHeader,
  StatusBadge,
  Tag,
} from '../../../src/components/Ui';
import { Icon } from '../../../src/components/Icons';
import { borders, colors, radius, space, typography, typographyStyles } from '../../../src/theme/tokens';
import { useSafeBack } from '../../../src/navigation/back';

const allowMissing = <T,>(fn: () => Promise<T>): Promise<T | null> =>
  fn().catch((e) => {
    if (e instanceof ApiError && e.status === 404) return null;
    throw e;
  });

export default function SessionDetail() {
  const { id: param } = useLocalSearchParams<{ id: string }>();
  const id = String(param || '');
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const role = state.user?.role ?? '';
  const caps = getClinicalWorkflowCapabilities(role);
  const isParent = role === 'parent';

  const session = useRemote<Session>(
    () =>
      allowMissing(() => data.sessions.calendarDetail(id)).then((detail) =>
        detail ? detail : data.sessions.one(id)
      ),
    [id]
  );
  const feedback = useRemote(
    () => allowMissing<SessionFeedback>(() => data.sessions.feedback(id)),
    [id]
  );
  const context = useRemote<CalendarContext>(() => data.sessions.calendarContext(), [id]);
  const publicNotes = useRemote<Record<string, unknown>>(
    () => (isParent ? data.sessions.notes(id) : Promise.resolve({} as Record<string, unknown>)),
    [id, isParent]
  );

  const [rating, setRating] = useState(5);
  const [comment, setComment] = useState('');
  const [confirmFeedback, setConfirmFeedback] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [feedbackSuccess, setFeedbackSuccess] = useState<string | null>(null);
  const [attendanceNotice, setAttendanceNotice] = useState<string | null>(null);

  useEffect(() => {
    setRating(5);
    setComment('');
    setError(null);
    setFeedbackSuccess(null);
    setAttendanceNotice(null);
  }, [id]);

  const canSubmitFeedback = caps.canSubmitSessionFeedback && session.data?.status === 'completed';
  const existing = feedback.data;

  useEffect(() => {
    if (existing) {
      setRating(existing.rating ?? 5);
      setComment(existing.comment ?? '');
    }
  }, [existing?._id, existing?.updated_at, existing?.rating, existing?.comment]);

  async function submitFeedback() {
    setConfirmFeedback(false);
    if (comment.length > 2000) {
      setError('Feedback must be at most 2,000 characters.');
      return;
    }
    setBusy(true);
    setError(null);
    setFeedbackSuccess(null);
    try {
      if (existing) {
        if (!existing.updated_at) {
          throw new Error('Cannot safely edit feedback without its server revision. Reload the screen.');
        }
        await data.sessions.updateFeedback(id, rating, comment.trim(), existing.updated_at);
      } else {
        await data.sessions.submitFeedback(id, rating, comment.trim());
      }
      await feedback.reload();
      setFeedbackSuccess(
        existing
          ? 'Your session feedback has been updated.'
          : 'Your feedback has been recorded for the clinical team.'
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function handleParentCheckin() {
    setBusy(true);
    setError(null);
    setAttendanceNotice(null);
    try {
      let coords: { lat: number; lng: number } | undefined;
      try {
        const pos = await locationService.getCurrentPosition();
        if (pos && typeof pos.latitude === 'number' && typeof pos.longitude === 'number') {
          coords = { lat: pos.latitude, lng: pos.longitude };
        }
      } catch {
        // Online sessions or browsers denying geolocation still submit cleanly when allowed
      }
      await data.attendance.parentCheckin(id, coords);
      await session.reload();
      setAttendanceNotice('Check-in recorded with the centre.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const isRefreshing = session.loading || feedback.loading || publicNotes.loading;
  const refreshAll = async () => {
    await Promise.allSettled([
      session.reload(),
      feedback.reload(),
      publicNotes.reload(),
      context.reload(),
    ]);
  };

  const therapyTitle = (
    session.data?.therapy_type ||
    session.data?.session_type ||
    session.data?.type ||
    'Therapy Session'
  ).replace(/_/g, ' ');

  const status = session.data?.status || 'scheduled';
  const childId = session.data ? recordId(session.data.child_id) : '';
  const childDisplayName =
    session.data?.child_name ||
    personName(session.data?.child_id) ||
    'Assigned Child';
  const therapistDisplayName =
    session.data?.therapist_name ||
    personName(session.data?.therapist_id) ||
    'Assigned Clinician';
  const wall = session.data ? formatSessionWallClock(session.data) : null;
  const therapistReplyText = resolveFeedbackReplyText(existing);

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={isRefreshing}
          onRefresh={() => void refreshAll()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        title={therapyTitle}
        subtitle={`${childDisplayName} · Session Record`}
        onBack={goBack}
        rightAction={
          childId ? (
            <Button
              label="Child Profile"
              variant="outline"
              size="small"
              leadingIcon="user"
              fullWidth={false}
              onPress={() =>
                router.push({ pathname: '/(app)/child/[id]', params: { id: childId } })
              }
            />
          ) : undefined
        }
      />

      <LoadState loading={session.loading} error={session.error} retry={() => void session.reload()}>
        {session.data ? (
          <>
            {/* Overview Summary Card */}
            <Card
              variant="clinical"
              leadingIcon="calendar"
              eyebrow={session.data.mode === 'online' ? 'Tele-Therapy Session' : 'In-Centre Appointment'}
              title={therapyTitle}
              subtitle={`${childDisplayName} · with ${therapistDisplayName}`}
              trailing={
                <StatusBadge
                  status={status}
                  label={status.replace(/_/g, ' ')}
                  size="compact"
                />
              }
            >
              {attendanceNotice ? (
                <View style={{ marginBottom: space.sm }}>
                  <NoticeBanner tone="teal" title="Attendance Confirmed" message={attendanceNotice} />
                </View>
              ) : null}

              <View style={localStyles.metaGrid}>
                <View style={localStyles.metaCol}>
                  <Labeled
                    label="Date & Time"
                    value={wall ? `${wall.dateLabel} at ${wall.timeLabel}` : 'Not scheduled'}
                    note={wall?.timezoneLabel}
                    icon="clock"
                  />
                </View>
                <View style={localStyles.metaCol}>
                  <Labeled
                    label="Duration"
                    value={session.data.duration_min ? `${session.data.duration_min} minutes` : '45 minutes'}
                    icon="activity"
                  />
                </View>
                <View style={localStyles.metaCol}>
                  <Labeled
                    label="Attendance"
                    value={
                      session.data.attendance
                        ? session.data.attendance.replace(/_/g, ' ')
                        : 'Pending check-in'
                    }
                    icon="check-circle"
                  />
                </View>
                {session.data.mode === 'offline' && session.data.offline_location ? (
                  <View style={localStyles.metaCol}>
                    <Labeled
                      label="Clinic Room / Location"
                      value={session.data.offline_location}
                      icon="centres"
                    />
                  </View>
                ) : null}
              </View>

              {session.data.outcome_reason ? (
                <View style={localStyles.outcomeBox}>
                  <Text style={localStyles.outcomeLabel}>Recorded Outcome Note</Text>
                  <Text style={localStyles.outcomeText}>{session.data.outcome_reason}</Text>
                </View>
              ) : null}

              {/* Parent Attendance Action */}
              {session.data.hasPendingAttendance && isParent ? (
                <View style={localStyles.checkinWrap}>
                  <NoticeBanner
                    tone="warning"
                    title="Attendance Check-in Open"
                    message={
                      session.data.mode === 'offline'
                        ? 'Location verification is used to confirm arrival at the centre.'
                        : 'Confirm your attendance for this online session.'
                    }
                  />
                  <Button
                    label="Confirm Session Attendance"
                    variant="primary"
                    leadingIcon="check-circle"
                    loading={busy}
                    onPress={() => void handleParentCheckin()}
                  />
                </View>
              ) : null}
            </Card>

            {/* Google Calendar Sync & Video Link Status */}
            <SessionCalendarStatusCard
              session={session.data}
              role={role}
              onUpdated={refreshAll}
            />

            {/* Observations & Published Notes */}
            <SessionObservationsOverview
              notes={
                (isParent
                  ? publicNotes.data
                  : ((session.data.notes ?? {}) as Record<string, unknown>)) ?? {}
              }
              isParent={isParent}
              loading={isParent && publicNotes.loading}
              error={isParent ? publicNotes.error : null}
              onRetry={() => void publicNotes.reload()}
              notesPublished={session.data.notes_published === true}
            />

            {/* Clinician & Parent Action Workflows */}
            <SessionEditPanel
              session={session.data}
              role={role}
              onSaved={refreshAll}
            />

            <SessionActions
              session={session.data}
              role={role}
              centerNowIso={context.data?.center_now}
              onSaved={refreshAll}
            />

            {caps.canManageFollowUp ? (
              <SessionFollowUpCard
                session={session.data}
                role={role}
                currentUserId={recordId(state.user)}
                centerTodayKey={context.data?.center_now?.slice(0, 10)}
                onSaved={refreshAll}
              />
            ) : null}

            {caps.canDocumentSessionNotes ? (
              <SessionNotesEditor
                sessionId={id}
                revision={session.data.updated_at}
                sessionStatus={session.data.status}
                publishedInitially={session.data.notes_published === true}
                onSaved={refreshAll}
              />
            ) : null}
          </>
        ) : null}
      </LoadState>

      {/* Family Feedback & Reply */}
      <View style={localStyles.feedbackSection}>
        <SectionHeader
          title="Family Experience & Feedback"
          subtitle="Separate from clinical progress metrics"
        />
        <LoadState loading={feedback.loading} error={feedback.error} retry={() => void feedback.reload()}>
          {feedbackSuccess ? (
            <View style={{ marginBottom: space.sm }}>
              <NoticeBanner tone="teal" title="Feedback Recorded" message={feedbackSuccess} />
            </View>
          ) : null}

          {existing ? (
            <Card variant="standard" style={{ marginBottom: space.md }}>
              <View style={localStyles.feedbackHeader}>
                <Tag tone="teal" size="compact">
                  Feedback Recorded
                </Tag>
                <Text style={localStyles.ratingNumber}>{existing.rating || 0} / 5</Text>
              </View>
              <View style={localStyles.starDisplayRow}>
                {Array.from({ length: 5 }).map((_, i) => (
                  <Icon
                    key={i}
                    name="star"
                    size={16}
                    color={i < (existing.rating || 0) ? colors.warning : colors.border}
                  />
                ))}
              </View>
              <Labeled label="Family Comment" value={existing.comment || 'Rating only (no written comment)'} />

              {therapistReplyText ? (
                <View style={localStyles.replyBox}>
                  <Text style={localStyles.replyLabel}>Care Team Reply</Text>
                  <Text style={localStyles.replyBody}>{therapistReplyText}</Text>
                </View>
              ) : null}
            </Card>
          ) : (
            <EmptyState
              title="No family feedback yet"
              detail={
                canSubmitFeedback
                  ? 'Share your experience below to help the care team continuously improve.'
                  : 'Family feedback is available after a session is marked completed.'
              }
              icon="reviews"
            />
          )}

          {canSubmitFeedback ? (
            <Card variant="information" title={existing ? 'Edit Your Session Feedback' : 'Share Session Feedback'}>
              <Text style={localStyles.instructionText}>
                How was your experience with this therapy session?
              </Text>
              <View style={localStyles.ratingRow}>
                {([1, 2, 3, 4, 5] as const).map((n) => {
                  const isSelected = n === rating;
                  return (
                    <Pressable
                      key={n}
                      onPress={() => setRating(n)}
                      accessibilityRole="button"
                      accessibilityState={{ selected: isSelected }}
                      accessibilityLabel={`${n} star rating`}
                      style={[localStyles.ratingChip, isSelected && localStyles.ratingChipActive]}
                    >
                      <Icon
                        name="star"
                        size={16}
                        color={isSelected ? colors.primary : colors.textSubtle}
                      />
                      <Text style={[localStyles.ratingChipText, isSelected && localStyles.ratingChipTextActive]}>
                        {n}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>

              <FormField
                label="Written Feedback (Optional)"
                placeholder="Share what worked well or anything the team should follow up on..."
                value={comment}
                onChange={setComment}
                type="multiline"
              />
              <InlineError message={error} />
              <Button
                label={existing ? 'Update Feedback' : 'Submit Session Feedback'}
                variant="primary"
                leadingIcon="check"
                loading={busy}
                onPress={() => setConfirmFeedback(true)}
              />
            </Card>
          ) : null}
        </LoadState>
      </View>

      <ConfirmationDialog
        visible={confirmFeedback}
        title={existing ? 'Update Session Feedback?' : 'Submit Session Feedback?'}
        message={`Share your ${rating}/5 rating and comments with your clinical team?`}
        confirmLabel={existing ? 'Save Changes' : 'Submit Feedback'}
        loading={busy}
        onCancel={() => setConfirmFeedback(false)}
        onConfirm={() => void submitFeedback()}
      />
    </Screen>
  );
}

function SessionObservationsOverview({
  notes,
  isParent,
  loading,
  error,
  onRetry,
  notesPublished,
}: {
  notes?: Record<string, unknown>;
  isParent: boolean;
  loading: boolean;
  error: string | null;
  onRetry: () => void;
  notesPublished: boolean;
}) {
  if (loading || error) {
    return (
      <View style={{ marginTop: space.md }}>
        <SectionHeader title={isParent ? 'Published Session Summary' : 'Session Clinical Overview'} />
        <LoadState loading={loading} error={error} retry={onRetry}>
          <View />
        </LoadState>
      </View>
    );
  }

  const safeNotes = notes ?? {};
  const mood = typeof safeNotes.mood === 'string' && safeNotes.mood.trim() ? safeNotes.mood : null;
  const activities = Array.isArray(safeNotes.activities)
    ? (safeNotes.activities as string[]).filter(Boolean)
    : [];
  const followUp = safeNotes.follow_up_required === true;

  const scores = [
    { label: 'Attention', val: typeof safeNotes.attention_score === 'number' ? safeNotes.attention_score : null },
    { label: 'Communication', val: typeof safeNotes.communication_score === 'number' ? safeNotes.communication_score : null },
    { label: 'Motor Skills', val: typeof safeNotes.motor_score === 'number' ? safeNotes.motor_score : null },
    { label: 'Behavior', val: typeof safeNotes.behavior_score === 'number' ? safeNotes.behavior_score : null },
  ];
  const hasScores = scores.some((s) => s.val !== null);

  const hasContent =
    Boolean(mood) ||
    hasScores ||
    activities.length > 0 ||
    Boolean(safeNotes.observations) ||
    Boolean(safeNotes.what_worked) ||
    Boolean(safeNotes.homework) ||
    (!isParent &&
      Boolean(
        safeNotes.tantrums_observed ||
          safeNotes.resolution_notes ||
          safeNotes.what_didnt_work ||
          safeNotes.progress_log ||
          safeNotes.notes
      ));

  if (!hasContent) {
    if (!isParent) return null;
    return (
      <View style={{ marginTop: space.md }}>
        <SectionHeader title="Published Session Summary" />
        <EmptyState
          title="No notes published yet"
          detail={
            notesPublished
              ? 'No written guidance was attached to this session.'
              : 'Your clinician has not published family notes for this session yet.'
          }
          icon="file-text"
        />
      </View>
    );
  }

  return (
    <Card
      variant="clinical"
      leadingIcon="activity"
      eyebrow={isParent ? 'Shared Care Summary' : 'Clinical Summary'}
      title={isParent ? 'Published Session Observations' : 'Recorded Session Summary'}
      trailing={
        <View style={obsStyles.tagCluster}>
          {mood ? (
            <Tag tone="teal" size="compact">
              Mood: {mood}
            </Tag>
          ) : null}
          {!isParent && followUp ? (
            <Tag tone="amber" size="compact">
              Follow-up Flagged
            </Tag>
          ) : null}
        </View>
      }
      style={{ marginTop: space.md }}
    >
      {hasScores ? (
        <View style={obsStyles.scoreRow}>
          {scores.map(
            (s) =>
              s.val !== null && (
                <View key={s.label} style={obsStyles.scoreTile}>
                  <Text style={obsStyles.scoreTileLabel}>{s.label}</Text>
                  <Text style={obsStyles.scoreTileVal}>{s.val}/10</Text>
                </View>
              )
          )}
        </View>
      ) : null}

      {activities.length > 0 ? (
        <View style={obsStyles.sectionGap}>
          <Text style={obsStyles.subLabel}>Activities Performed</Text>
          <View style={obsStyles.activityPillContainer}>
            {activities.map((act, i) => (
              <Tag key={`${act}-${i}`} tone="blue" size="compact">
                {act}
              </Tag>
            ))}
          </View>
        </View>
      ) : null}

      {typeof safeNotes.observations === 'string' && safeNotes.observations.trim() ? (
        <Labeled label="Observations" value={safeNotes.observations} icon="activity" />
      ) : null}
      {typeof safeNotes.what_worked === 'string' && safeNotes.what_worked.trim() ? (
        <Labeled label="What Worked (Strengths)" value={safeNotes.what_worked} icon="check" />
      ) : null}
      {typeof safeNotes.homework === 'string' && safeNotes.homework.trim() ? (
        <Labeled label="Home Practice & Parent Guidance" value={safeNotes.homework} icon="file-text" />
      ) : null}

      {!isParent && typeof safeNotes.tantrums_observed === 'string' && safeNotes.tantrums_observed.trim() ? (
        <Labeled label="Observed Tantrums & Dysregulation" value={safeNotes.tantrums_observed} icon="alert-circle" />
      ) : null}
      {!isParent && typeof safeNotes.resolution_notes === 'string' && safeNotes.resolution_notes.trim() ? (
        <Labeled label="Resolution & De-escalation" value={safeNotes.resolution_notes} icon="check-circle" />
      ) : null}
      {!isParent && typeof safeNotes.what_didnt_work === 'string' && safeNotes.what_didnt_work.trim() ? (
        <Labeled label="Challenges / What Did Not Work" value={safeNotes.what_didnt_work} icon="info" />
      ) : null}
      {!isParent && typeof safeNotes.progress_log === 'string' && safeNotes.progress_log.trim() ? (
        <Labeled label="Private Progress Log (Internal)" value={safeNotes.progress_log} icon="lock" />
      ) : null}
      {!isParent && typeof safeNotes.notes === 'string' && safeNotes.notes.trim() ? (
        <Labeled label="Confidential Clinical Notes" value={safeNotes.notes} icon="lock" />
      ) : null}
    </Card>
  );
}

const obsStyles = StyleSheet.create({
  tagCluster: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  scoreRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.md,
  },
  scoreTile: {
    flex: 1,
    minWidth: 96,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    paddingVertical: space.sm,
    paddingHorizontal: space.sm,
    alignItems: 'center',
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
  },
  scoreTileLabel: {
    ...typographyStyles.caption,
    marginBottom: 2,
  },
  scoreTileVal: {
    ...typographyStyles.sectionTitle,
    color: colors.primary,
  },
  sectionGap: {
    marginBottom: space.md,
  },
  subLabel: {
    ...typographyStyles.label,
    color: colors.textSecondary,
    marginBottom: space.xs,
  },
  activityPillContainer: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
});

const localStyles = StyleSheet.create({
  metaGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.md,
  },
  metaCol: {
    minWidth: 140,
    flex: 1,
  },
  outcomeBox: {
    marginTop: space.sm,
    padding: space.md,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    gap: 4,
  },
  outcomeLabel: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.primary,
  },
  outcomeText: {
    ...typographyStyles.body,
  },
  checkinWrap: {
    marginTop: space.md,
    gap: space.sm,
  },
  feedbackSection: {
    marginTop: space.xl,
  },
  feedbackHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xs,
  },
  ratingNumber: {
    ...typographyStyles.cardTitle,
    color: colors.primary,
  },
  starDisplayRow: {
    flexDirection: 'row',
    gap: 4,
    marginBottom: space.md,
  },
  replyBox: {
    marginTop: space.sm,
    padding: space.md,
    backgroundColor: colors.surfaceSoftTeal,
    borderRadius: radius.md,
    borderLeftWidth: 3,
    borderLeftColor: colors.accent,
    gap: 4,
  },
  replyLabel: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.accentDeep,
  },
  replyBody: {
    ...typographyStyles.body,
  },
  instructionText: {
    ...typographyStyles.bodySecondary,
    marginBottom: space.sm,
  },
  ratingRow: {
    flexDirection: 'row',
    gap: space.xs,
    marginBottom: space.md,
  },
  ratingChip: {
    flex: 1,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 4,
    paddingVertical: space.sm + 2,
    borderRadius: radius.md,
    backgroundColor: colors.surfaceSecondary,
    borderWidth: borders.thin,
    borderColor: colors.border,
    minHeight: 44,
  },
  ratingChipActive: {
    backgroundColor: colors.primaryPale,
    borderColor: colors.primary,
  },
  ratingChipText: {
    ...typographyStyles.bodySecondary,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  ratingChipTextActive: {
    color: colors.primary,
    fontWeight: typography.weight.semibold,
  },
});
