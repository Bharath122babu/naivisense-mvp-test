import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import {
  Button,
  Card,
  EmptyState,
  ExpandableSection,
  Labeled,
  NoticeBanner,
  ProgressIndicator,
  SectionHeader,
  StatusBadge,
  Tag,
  UserIdentity,
} from '../Ui';
import { DashboardTwoColumn, TimelineItem } from '../dashboard';
import type {
  AlertItem,
  AssessmentRecord,
  Child,
  ChildSnapshot,
  ClinicalReview,
  Concern,
  GoalItem,
  Role,
  Session,
} from '../../data/domain';
import { childAge, prettyDate, recordId } from '../../data/domain';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { formatShortTimestamp } from '../dashboards/helpers';
import {
  formatDiagnosisList,
  formatTargetsList,
  formatWeeklySchedule,
  getRiskVisual,
  getSeverityVisual,
  partitionChildSessions,
  summarizeChildOverview,
  summarizeClinicalIntake,
  type ChildProfileCapabilities,
  type ChildTabId,
} from './helpers';

export interface ChildOverviewTabProps {
  child: Child;
  role?: Role | string;
  caps: ChildProfileCapabilities;
  snapshot?: ChildSnapshot | null;
  sessions?: Session[] | null;
  pendingAttendance?: Session[] | null;
  goals?: GoalItem[] | null;
  reviews?: ClinicalReview[] | null;
  concerns?: Concern[] | null;
  alerts?: AlertItem[] | null;
  assessments?: AssessmentRecord[] | null;
  onSelectTab: (tab: ChildTabId) => void;
  onOpenSession: (sessionId: string) => void;
  onOpenAssessment: (assessmentId: string) => void;
}

/**
 * Calm clinical overview tab synthesizing child identity, assigned care team,
 * upcoming appointments, care adherence snapshot, attention items, and role-safe baseline intake.
 */
export function ChildOverviewTab({
  child,
  role,
  caps,
  snapshot,
  sessions,
  pendingAttendance,
  goals,
  reviews,
  concerns,
  alerts,
  assessments,
  onSelectTab,
  onOpenSession,
  onOpenAssessment,
}: ChildOverviewTabProps) {
  const age = childAge(child);
  const diagnoses = formatDiagnosisList(child.diagnosis);
  const targets = formatTargetsList(child.therapy_targets);
  const concernsList = Array.isArray(child.primary_concerns)
    ? child.primary_concerns.map(String).filter(Boolean)
    : [];
  const severity = getSeverityVisual(child.severity);

  const partitioned = partitionChildSessions(sessions);
  const upcomingSessions = partitioned.upcoming.slice(0, 3);
  const summary = summarizeChildOverview({
    sessions,
    goals,
    reviews,
    concerns,
    alerts,
    assessments,
    role,
  });
  const intakeSections = summarizeClinicalIntake(child, role);
  const pendingCheckinCount = pendingAttendance?.length ?? 0;

  const primaryColumn = (
    <View>
      <SectionHeader title="Child Identity & Clinical Focus" />
      <Card variant="standard" style={localStyles.cardSpacing}>
        <View style={localStyles.kvGrid}>
          <View style={localStyles.kvCell}>
            <Labeled
              label="Age & Date of Birth"
              value={`${age === null ? 'Not recorded' : `${age} years`} (${child.dob ? child.dob.slice(0, 10) : 'DOB unset'})`}
              icon="calendar"
            />
          </View>
          <View style={localStyles.kvCell}>
            <Labeled label="Support Tier" value={severity.label} icon="shield" />
          </View>
        </View>
        <Labeled
          label="Clinical Diagnosis"
          value={diagnoses.length ? diagnoses.join(', ') : 'Not recorded'}
          icon="activity"
        />
        <Labeled
          label="Primary Concerns"
          value={concernsList.length ? concernsList.join(', ') : 'No primary concerns listed'}
          icon="info"
        />
        <Labeled
          label="Therapy Focus Areas"
          value={targets.length ? targets.join(', ') : 'Not recorded'}
          icon="check-circle"
        />
        <Labeled label="Profile Last Updated" value={prettyDate(child.updated_at)} icon="clock" />
      </Card>

      <SectionHeader
        title="Assigned Clinical Team"
        count={child.therapists?.length ?? 0}
        actionLabel={caps.canEditChildIntake ? 'Manage' : undefined}
        onAction={caps.canEditChildIntake ? undefined : undefined}
      />
      {child.therapists && child.therapists.length > 0 ? (
        child.therapists.map((assignment, idx) => {
          const tid = recordId(assignment.therapist_id);
          const tName = assignment.therapist_name || 'Assigned Clinician';
          const therapyLabel = assignment.therapy_type.replace(/_/g, ' ');
          const slots = formatWeeklySchedule(assignment.schedule);
          const nextSlot = assignment.upcoming_sessions?.[0];

          return (
            <Card key={`${tid}-${idx}`} variant="standard" padding="compact" style={localStyles.teamCard}>
              <UserIdentity
                name={tName}
                role="therapist"
                supportingText={`${therapyLabel.charAt(0).toUpperCase()}${therapyLabel.slice(1)}`}
                size="md"
              />
              {slots.length > 0 ? (
                <View style={localStyles.slotList}>
                  {slots.map((slot, sIdx) => (
                    <View key={sIdx} style={localStyles.slotRow}>
                      <Tag tone={slot.modeLabel === 'Online' ? 'teal' : 'blue'} size="compact">
                        {slot.modeLabel}
                      </Tag>
                      <Text style={localStyles.slotText}>
                        {slot.daysLabel} · {slot.timeRange}
                      </Text>
                    </View>
                  ))}
                </View>
              ) : null}
              {nextSlot ? (
                <Text style={localStyles.nextSlotHint}>
                  Next booking: {formatShortTimestamp(nextSlot.scheduled_at)} ({nextSlot.mode || 'scheduled'})
                </Text>
              ) : null}
            </Card>
          );
        })
      ) : (
        <EmptyState
          title="No clinicians assigned"
          detail="Therapist assignments and recurring weekly routines will appear here."
          icon="users"
        />
      )}

      <SectionHeader
        title="Next Scheduled Sessions"
        count={summary.upcomingCount}
        actionLabel="All sessions"
        onAction={() => onSelectTab('sessions')}
      />
      {upcomingSessions.length > 0 ? (
        upcomingSessions.map((session) => (
          <TimelineItem
            key={recordId(session)}
            session={session}
            showDate
            onPress={() => onOpenSession(recordId(session))}
          />
        ))
      ) : (
        <EmptyState
          title="No upcoming appointments"
          detail="Scheduled therapy sessions appear here once booked by the centre."
          icon="calendar"
        />
      )}
    </View>
  );

  const secondaryColumn = (
    <View>
      {pendingCheckinCount > 0 && caps.canLogHomeTasks ? (
        <View style={localStyles.bannerWrap}>
          <NoticeBanner
            tone="warning"
            title="Session Attendance Check-In Open"
            message={`${pendingCheckinCount} scheduled ${pendingCheckinCount === 1 ? 'session is' : 'sessions are'} open for attendance confirmation today.`}
          />
          <Button
            label="Go to Today's Check-In"
            variant="primary"
            size="small"
            leadingIcon="check-circle"
            onPress={() => onSelectTab('today')}
          />
        </View>
      ) : null}

      <SectionHeader
        title="Live Care Snapshot"
        actionLabel="Progress tab"
        onAction={() => onSelectTab('progress')}
      />
      {snapshot ? (
        <Card variant="clinical" style={localStyles.cardSpacing}>
          <View style={localStyles.barsStack}>
            <ProgressIndicator
              label="Home Plan Adherence"
              value={snapshot.metrics.home_plan_pct}
              tone="teal"
            />
            <ProgressIndicator
              label="Diet Plan Adherence"
              value={snapshot.metrics.diet_plan_pct}
              tone="primary"
            />
            <ProgressIndicator
              label="Session Attendance"
              value={snapshot.metrics.attendance_pct}
              tone="success"
            />
          </View>
          <View style={localStyles.snapshotMetaRow}>
            <Text style={localStyles.snapshotMetaText}>
              Completed sessions: {snapshot.metrics.completed_sessions}
            </Text>
            <Text style={localStyles.snapshotMetaText}>
              Active goals: {summary.activeGoalsCount}
            </Text>
          </View>
        </Card>
      ) : (
        <Card variant="information" style={localStyles.cardSpacing}>
          <Text style={localStyles.mutedCopy}>
            Adherence metrics appear once home tasks, meals, or sessions are recorded.
          </Text>
        </Card>
      )}

      <SectionHeader
        title="Attention & Clinical Updates"
        actionLabel="Obs. & Alerts"
        onAction={() => onSelectTab('observations_alerts')}
      />
      <Card variant="standard" style={localStyles.cardSpacing}>
        <View style={localStyles.attentionRow}>
          <View style={localStyles.attentionPill}>
            <Text style={localStyles.attentionLabel}>Open Alerts</Text>
            <Tag tone={summary.openAlertsCount > 0 ? 'red' : 'green'} size="compact">
              {summary.openAlertsCount}
            </Tag>
          </View>
          <View style={localStyles.attentionPill}>
            <Text style={localStyles.attentionLabel}>Open Concerns</Text>
            <Tag tone={summary.openConcernsCount > 0 ? 'amber' : 'neutral'} size="compact">
              {summary.openConcernsCount}
            </Tag>
          </View>
        </View>

        {summary.latestReview ? (
          <View style={localStyles.previewBox}>
            <View style={localStyles.previewHeader}>
              <Text style={localStyles.previewEyebrow}>
                LATEST {summary.latestReview.review_type.toUpperCase()} OBSERVATION
              </Text>
              <StatusBadge
                status={summary.latestReview.status === 'published' ? 'approved' : 'draft'}
                size="compact"
              />
            </View>
            <Text style={localStyles.previewBody} numberOfLines={3}>
              {summary.latestReview.text_observations}
            </Text>
          </View>
        ) : null}

        {summary.latestAssessment ? (
          <View style={localStyles.previewBox}>
            <View style={localStyles.previewHeader}>
              <Text style={localStyles.previewEyebrow}>LATEST ASSESSMENT</Text>
              <Tag tone={getRiskVisual(summary.latestAssessment.risk_level).tone} size="compact">
                {getRiskVisual(summary.latestAssessment.risk_level).label}
              </Tag>
            </View>
            <Text style={localStyles.previewTitle}>
              {String(summary.latestAssessment.type || 'Clinical Assessment').replace(/_/g, ' ')}
              {typeof summary.latestAssessment.overall_score_pct === 'number'
                ? ` · ${Math.round(summary.latestAssessment.overall_score_pct)}%`
                : ''}
            </Text>
            <Button
              label="Open Assessment Breakdown"
              variant="ghost"
              size="small"
              fullWidth={false}
              onPress={() => onOpenAssessment(recordId(summary.latestAssessment!))}
            />
          </View>
        ) : null}
      </Card>

      {caps.canViewClinicalIntake && intakeSections.length > 0 ? (
        <>
          <SectionHeader title="Clinical Intake Baseline" count={intakeSections.length} />
          {intakeSections.map((section, idx) => (
            <ExpandableSection
              key={section.key}
              title={section.title}
              leadingIcon={section.icon}
              defaultExpanded={idx === 0}
              style={localStyles.teamCard}
            >
              {section.fields.map((f) => (
                <View key={`${section.key}-${f.label}`} style={localStyles.intakeRow}>
                  <Text style={localStyles.intakeLabel}>{f.label}</Text>
                  <Text style={localStyles.intakeVal}>{f.value}</Text>
                </View>
              ))}
            </ExpandableSection>
          ))}
        </>
      ) : null}
    </View>
  );

  return <DashboardTwoColumn primary={primaryColumn} secondary={secondaryColumn} />;
}

const localStyles = StyleSheet.create({
  cardSpacing: {
    marginBottom: space.md,
  },
  teamCard: {
    marginBottom: space.sm,
  },
  kvGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.md,
  },
  kvCell: {
    flex: 1,
    minWidth: 150,
  },
  slotList: {
    gap: space.xs,
    marginTop: space.xs,
  },
  slotRow: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  slotText: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
  },
  nextSlotHint: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    marginTop: space.xs,
  },
  bannerWrap: {
    marginBottom: space.md,
    gap: space.xs,
  },
  barsStack: {
    gap: space.md,
  },
  snapshotMetaRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  snapshotMetaText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  mutedCopy: {
    ...typographyStyles.bodySecondary,
  },
  attentionRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    gap: space.md,
    paddingBottom: space.sm,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  attentionPill: {
    flex: 1,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.border,
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
  },
  attentionLabel: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    fontWeight: typography.weight.medium,
  },
  previewBox: {
    marginTop: space.md,
    padding: space.sm,
    borderRadius: radius.sm,
    backgroundColor: colors.surfaceMuted,
    borderWidth: borders.thin,
    borderColor: colors.border,
    gap: space.xs,
  },
  previewHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.xs,
  },
  previewEyebrow: {
    ...typographyStyles.label,
    fontSize: 10,
    color: colors.primary,
  },
  previewTitle: {
    ...typographyStyles.cardTitle,
    textTransform: 'capitalize',
  },
  previewBody: {
    ...typographyStyles.bodySecondary,
  },
  intakeRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.md,
    paddingVertical: 5,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  intakeLabel: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    flex: 1,
  },
  intakeVal: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    fontWeight: typography.weight.medium,
    flex: 1,
    textAlign: 'right',
    textTransform: 'capitalize',
  },
});
