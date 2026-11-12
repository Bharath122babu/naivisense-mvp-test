import React, { useEffect, useMemo, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { ApiError, asMessage } from '../../api/client';
import { data } from '../../data/repositories';
import { prettyDate, roleTitle, type FollowUpOption, type Session } from '../../data/domain';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import {
  Button,
  Card,
  ConfirmationDialog,
  DateField,
  FormField,
  InlineError,
  NoticeBanner,
  SelectField,
  StatusBadge,
} from '../Ui';
import {
  getClinicalWorkflowCapabilities,
  isValidIsoDateKey,
  shiftDateKey,
} from './workflowSpecs';

export interface SessionFollowUpCardProps {
  session: Session;
  role: string;
  currentUserId?: string;
  centerTodayKey?: string;
  onSaved: () => Promise<void> | void;
}

export function SessionFollowUpCard({
  session,
  role,
  currentUserId,
  centerTodayKey,
  onSaved,
}: SessionFollowUpCardProps) {
  const caps = getClinicalWorkflowCapabilities(role);
  const [options, setOptions] = useState<FollowUpOption[]>([]);
  const [optionsError, setOptionsError] = useState<string | null>(null);
  const [editing, setEditing] = useState(false);

  const defaultDue = useMemo(() => {
    if (session.follow_up_due && /^\d{4}-\d{2}-\d{2}/.test(session.follow_up_due)) {
      return session.follow_up_due.slice(0, 10);
    }
    const base =
      centerTodayKey && isValidIsoDateKey(centerTodayKey)
        ? centerTodayKey
        : new Date().toISOString().slice(0, 10);
    return shiftDateKey(base, 1);
  }, [session.follow_up_due, centerTodayKey]);

  const [ownerId, setOwnerId] = useState<string>(session.follow_up_owner || currentUserId || '');
  const [dueDate, setDueDate] = useState<string>(defaultDue);
  const [resolutionText, setResolutionText] = useState<string>(session.follow_up_resolution || '');
  const [confirmMode, setConfirmMode] = useState<'assign' | 'resolve' | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);

  useEffect(() => {
    setOwnerId(session.follow_up_owner || currentUserId || '');
    setDueDate(defaultDue);
    setResolutionText(session.follow_up_resolution || '');
    setError(null);
  }, [session._id, session.updated_at, session.follow_up_owner, session.follow_up_resolution, defaultDue, currentUserId]);

  useEffect(() => {
    let active = true;
    if (!caps.canManageFollowUp) return;
    setOptionsError(null);
    data.sessions
      .followUpOptions(session._id)
      .then((rows) => {
        if (!active) return;
        setOptions(rows);
        if (!ownerId && rows.length > 0) {
          setOwnerId(rows[0]!._id);
        }
      })
      .catch((err) => {
        if (!active) return;
        if (err instanceof ApiError && err.status === 403) {
          setOptions([]);
          return;
        }
        setOptionsError(asMessage(err));
      });
    return () => {
      active = false;
    };
  }, [session._id, session.updated_at, caps.canManageFollowUp]);

  if (!caps.canManageFollowUp) {
    return null;
  }

  const followStatus = session.follow_up_status || 'none';
  const isOpen = followStatus === 'open';
  const isResolved = followStatus === 'resolved';
  const canResolveAsOwner = Boolean(currentUserId && session.follow_up_owner === currentUserId);
  const canEditFollowUp = options.length > 0 || canResolveAsOwner;

  const ownerName =
    options.find((o) => o._id === (session.follow_up_owner || ''))?.name ||
    (session.follow_up_owner === currentUserId ? 'You' : session.follow_up_owner ? 'Assigned clinician' : 'Unassigned');

  const submitFollowUp = async (mode: 'assign' | 'resolve') => {
    setConfirmMode(null);
    if (!session.updated_at) {
      setError('Server revision missing. Refresh this session before updating follow-up.');
      return;
    }
    const targetOwner = ownerId || session.follow_up_owner || currentUserId || '';
    if (!targetOwner) {
      setError('Select a clinician to own this follow-up.');
      return;
    }
    if (!isValidIsoDateKey(dueDate.trim())) {
      setError('Enter a valid due date in YYYY-MM-DD format.');
      return;
    }
    if (mode === 'resolve' && !resolutionText.trim()) {
      setError('Explain how the clinical follow-up was resolved.');
      return;
    }

    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      await data.sessions.updateFollowUp(session._id, {
        owner_id: targetOwner,
        due_at: `${dueDate.trim()}T12:00:00Z`,
        status: mode === 'resolve' ? 'resolved' : 'open',
        ...(resolutionText.trim() ? { resolution: resolutionText.trim() } : {}),
        expected_edit_version: session.updated_at,
      });
      setEditing(false);
      await onSaved();
      setFeedback(
        mode === 'resolve'
          ? 'Follow-up marked resolved and recorded on this session.'
          : 'Clinical follow-up assigned and due date updated.'
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Card
      variant="clinical"
      leadingIcon="clock"
      eyebrow="Clinical Continuity"
      title="Session Follow-up"
      trailing={
        followStatus !== 'none' ? (
          <StatusBadge
            status={isResolved ? 'completed' : 'pending'}
            label={isResolved ? 'Resolved' : 'Open'}
            size="compact"
          />
        ) : undefined
      }
      style={localStyles.card}
    >
      {feedback ? <NoticeBanner tone="teal" title="Follow-up Saved" message={feedback} /> : null}
      <InlineError message={error ?? optionsError} />

      {followStatus === 'none' && !editing ? (
        <View style={localStyles.emptyRow}>
          <Text style={localStyles.helperBody}>
            No supervisory or post-session follow-up is currently open for this appointment.
          </Text>
          {canEditFollowUp ? (
            <Button
              label="Assign Follow-up Task"
              variant="secondary"
              size="small"
              leadingIcon="plus"
              fullWidth={false}
              onPress={() => setEditing(true)}
            />
          ) : null}
        </View>
      ) : null}

      {followStatus !== 'none' ? (
        <View style={localStyles.summaryBox}>
          <View style={localStyles.metaLine}>
            <Text style={localStyles.metaLabel}>Assigned Owner</Text>
            <Text style={localStyles.metaValue}>{ownerName}</Text>
          </View>
          {session.follow_up_due ? (
            <View style={localStyles.metaLine}>
              <Text style={localStyles.metaLabel}>Due Date</Text>
              <Text style={localStyles.metaValue}>{prettyDate(session.follow_up_due)}</Text>
            </View>
          ) : null}
          {session.follow_up_resolution ? (
            <View style={localStyles.resolutionBox}>
              <Text style={localStyles.resolutionHeading}>Follow-up Notes / Resolution</Text>
              <Text style={localStyles.resolutionBody}>{session.follow_up_resolution}</Text>
            </View>
          ) : null}

          {!editing && canEditFollowUp ? (
            <View style={localStyles.actionBar}>
              {isOpen ? (
                <Button
                  label="Update / Resolve Follow-up"
                  variant="primary"
                  size="small"
                  leadingIcon="check-circle"
                  fullWidth={false}
                  onPress={() => setEditing(true)}
                />
              ) : (
                <Button
                  label="Reopen or Reassign"
                  variant="outline"
                  size="small"
                  leadingIcon="edit"
                  fullWidth={false}
                  onPress={() => setEditing(true)}
                />
              )}
            </View>
          ) : null}
        </View>
      ) : null}

      {editing && canEditFollowUp ? (
        <View style={localStyles.editorBox}>
          {options.length > 0 ? (
            <SelectField
              label="Follow-up Owner"
              value={ownerId}
              options={options.map((opt) => ({
                value: opt._id,
                label: opt.name,
                description: roleTitle(opt.role),
              }))}
              onSelect={(val) => setOwnerId(val)}
              required
              leadingIcon="users"
            />
          ) : null}

          <DateField
            label="Follow-up Due Date"
            value={dueDate}
            onChange={setDueDate}
            required
          />

          <FormField
            label={isOpen ? 'Resolution / Clinical Action Taken' : 'Follow-up Instructions or Resolution'}
            value={resolutionText}
            onChange={setResolutionText}
            type="multiline"
            placeholder="Describe parent outreach, clinical review, or action plan..."
            helperText="Required when marking this follow-up resolved."
          />

          <View style={localStyles.editorActions}>
            <Button
              label="Cancel"
              variant="outline"
              size="small"
              fullWidth={false}
              disabled={busy}
              onPress={() => {
                setEditing(false);
                setError(null);
              }}
            />
            {options.length > 0 ? (
              <Button
                label="Assign / Keep Open"
                variant="secondary"
                size="small"
                fullWidth={false}
                loading={busy}
                onPress={() => setConfirmMode('assign')}
              />
            ) : null}
            <Button
              label="Mark Resolved"
              variant="primary"
              size="small"
              leadingIcon="check"
              fullWidth={false}
              loading={busy}
              onPress={() => {
                if (!resolutionText.trim()) {
                  setError('Explain how the clinical follow-up was resolved.');
                  return;
                }
                setConfirmMode('resolve');
              }}
            />
          </View>
        </View>
      ) : null}

      <ConfirmationDialog
        visible={confirmMode !== null}
        title={confirmMode === 'resolve' ? 'Resolve Session Follow-up?' : 'Assign Session Follow-up?'}
        message={
          confirmMode === 'resolve'
            ? 'Confirm this follow-up action is complete and record the resolution on the session.'
            : `Assign this follow-up task for ${dueDate} and notify the assigned clinician?`
        }
        confirmLabel={confirmMode === 'resolve' ? 'Mark Resolved' : 'Save Follow-up'}
        loading={busy}
        onCancel={() => setConfirmMode(null)}
        onConfirm={() => {
          if (confirmMode) void submitFollowUp(confirmMode);
        }}
      />
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginTop: space.md,
  },
  emptyRow: {
    gap: space.sm,
  },
  helperBody: {
    ...typographyStyles.bodySecondary,
  },
  summaryBox: {
    gap: space.sm,
  },
  metaLine: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingVertical: space.xs,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
    gap: space.md,
  },
  metaLabel: {
    ...typographyStyles.caption,
  },
  metaValue: {
    ...typographyStyles.label,
    flexShrink: 1,
    textAlign: 'right',
  },
  resolutionBox: {
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: space.md,
    gap: 4,
  },
  resolutionHeading: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.primary,
  },
  resolutionBody: {
    ...typographyStyles.body,
  },
  actionBar: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.xs,
  },
  editorBox: {
    marginTop: space.md,
    paddingTop: space.md,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.border,
  },
  editorActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.xs,
  },
});
