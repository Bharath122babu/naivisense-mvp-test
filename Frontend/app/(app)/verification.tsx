import React, { useState } from 'react';
import { Pressable, Text, View, Image, RefreshControl, StyleSheet } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { workflows } from '../../src/api/workflowRuntime';
import { data } from '../../src/data/repositories';
import { api } from '../../src/api/session';
import { backendMediaUri } from '../../src/lib/media';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  ConfirmationDialog,
  Empty,
  InlineError,
  Input,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  Screen,
  SearchField,
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { color, colors, round, space, typography } from '../../src/theme/tokens';
import { useSafeBack } from '../../src/navigation/back';

type Review = Record<string, unknown>;

function VerificationRow({
  row,
  onReviewed,
  onSuccess,
}: {
  row: Review;
  onReviewed: () => Promise<void>;
  onSuccess: (message: string) => void;
}) {
  const detail =
    row.submission && typeof row.submission === 'object' && !Array.isArray(row.submission)
      ? (row.submission as Review)
      : {};
  const [remarks, setRemarks] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [confirmDecision, setConfirmDecision] = useState<'approved' | 'rejected' | null>(null);
  const [evidenceAcknowledged, setEvidenceAcknowledged] = useState(false);
  const [evidenceOpen, setEvidenceOpen] = useState(false);
  const [evidenceLoaded, setEvidenceLoaded] = useState(false);
  const logId = String(row.log_id ?? '');
  const title = String(detail.title ?? 'Submitted care record');
  const hasEvidence = typeof detail.evidence_url === 'string' && detail.evidence_url.length > 0;
  const evidenceUri = hasEvidence ? backendMediaUri(api.baseUrl, detail.evidence_url) : null;
  const hasDetail = Object.keys(detail).length > 0;

  async function decide(status: 'approved' | 'rejected') {
    setConfirmDecision(null);
    setBusy(true);
    setError(null);
    try {
      await workflows.reviewVerification(logId, status, remarks);
      await onReviewed();
      onSuccess(`Verification decision (${status}) recorded for ${title}.`);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Panel>
      <View style={vStyles.cardHeaderRow}>
        <Tag tone="amber" size="compact">
          {String(row.log_type ?? 'Care submission')} · Pending
        </Tag>
      </View>
      <Text style={[styles.sectionTitle, { marginVertical: 8 }]}>{title}</Text>
      <Labeled label="Child" value={String(row.child_name ?? String(row.child_id ?? 'Unknown'))} icon="users" />
      {detail.occurrence_date ? (
        <Labeled label="Occurrence" value={String(detail.occurrence_date)} icon="calendar" />
      ) : null}
      {detail.status ? <Labeled label="Reported status" value={String(detail.status)} /> : null}
      {detail.notes ? <Labeled label="Caregiver note" value={String(detail.notes)} /> : null}
      {Array.isArray(detail.instructions)
        ? detail.instructions.map((ins, i) => (
            <Text key={i} style={styles.body}>
              • {String(ins)}
            </Text>
          ))
        : null}
      {!hasDetail ? (
        <Text style={styles.body}>No supporting submission was returned. Refresh before reviewing.</Text>
      ) : null}

      {hasEvidence ? (
        <>
          {!evidenceUri ? (
            <Text style={styles.body}>
              Evidence URL could not be validated. Approval is blocked. Refresh for a fresh link.
            </Text>
          ) : (
            <View style={{ marginVertical: space.sm }}>
              <Action
                label={evidenceOpen ? 'Hide evidence photo' : 'Open submitted evidence photo'}
                icon="video"
                secondary
                compact
                onPress={() => {
                  setEvidenceOpen((value) => !value);
                  setEvidenceLoaded(false);
                  setEvidenceAcknowledged(false);
                }}
              />
              {evidenceOpen ? (
                <Image
                  source={{ uri: evidenceUri }}
                  accessibilityLabel="Submitted care evidence for clinical verification"
                  onLoad={() => setEvidenceLoaded(true)}
                  onError={() => {
                    setEvidenceLoaded(false);
                    setError('Could not load evidence. Refresh the queue for a fresh access link.');
                  }}
                  resizeMode="contain"
                  style={vStyles.evidenceImage}
                />
              ) : null}
              {evidenceLoaded ? (
                <Pressable
                  accessibilityRole="checkbox"
                  accessibilityState={{ checked: evidenceAcknowledged }}
                  onPress={() => setEvidenceAcknowledged((value) => !value)}
                  style={vStyles.ackCheckboxRow}
                >
                  <Icon
                    name={evidenceAcknowledged ? 'check-circle' : 'clock'}
                    size={20}
                    color={evidenceAcknowledged ? color.teal : color.inkMuted}
                  />
                  <Text style={vStyles.ackText}>I have reviewed the displayed clinical evidence</Text>
                </Pressable>
              ) : null}
            </View>
          )}
        </>
      ) : null}

      <Input label="Review remarks" placeholder="Add clinical justification..." value={remarks} onChange={setRemarks} multiline />
      <InlineError message={error} />
      <View style={vStyles.buttonRow}>
        <View style={vStyles.buttonCell}>
          <Action
            secondary
            danger
            compact
            label="Reject submission"
            busy={busy}
            disabled={!hasDetail || !logId || remarks.trim().length === 0}
            onPress={() => setConfirmDecision('rejected')}
          />
        </View>
        <View style={vStyles.buttonCell}>
          <Action
            compact
            label="Approve submission"
            icon="check"
            busy={busy}
            disabled={
              !hasDetail ||
              !logId ||
              (hasEvidence && (!evidenceUri || !evidenceLoaded || !evidenceAcknowledged))
            }
            onPress={() => setConfirmDecision('approved')}
          />
        </View>
      </View>

      <ConfirmationDialog
        visible={confirmDecision !== null}
        title={confirmDecision === 'rejected' ? 'Reject Submission?' : 'Approve Submission?'}
        message={
          confirmDecision === 'rejected'
            ? `Review: ${title}. Rejection will be recorded with your clinical remarks.`
            : `Confirm you have verified the record for ${title}.`
        }
        confirmLabel={confirmDecision === 'rejected' ? 'Reject' : 'Approve'}
        destructive={confirmDecision === 'rejected'}
        loading={busy}
        onCancel={() => setConfirmDecision(null)}
        onConfirm={() => {
          if (confirmDecision) void decide(confirmDecision);
        }}
      />
    </Panel>
  );
}

export default function Verification() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const permitted = ['center_head', 'therapist', 'lead_therapist'].includes(state.user?.role ?? '');
  const pending = useRemote(
    () => (permitted ? data.utility.verification() : Promise.resolve([])),
    [state.user?._id, permitted]
  );
  const [query, setQuery] = useState('');
  const [kind, setKind] = useState('all');
  const [decisionBanner, setDecisionBanner] = useState<string | null>(null);

  const filtered = (pending.data ?? []).filter(
    (item) =>
      (kind === 'all' || String(item.log_type) === kind) &&
      `${String(item.child_name ?? '')} ${String((item.submission as Review | undefined)?.title ?? '')} ${String(
        item.log_type ?? ''
      )}`
        .toLowerCase()
        .includes(query.trim().toLowerCase())
  );

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={pending.loading}
          onRefresh={() => void pending.reload()}
          tintColor={color.teal}
          colors={[color.teal]}
        />
      }
    >
      <AppHeader
        title="Clinical Verification"
        subtitle="Supervisory Sign-Off Queue"
        onBack={goBack}
      />

      {!permitted ? (
        <Empty
          title="Clinical Authorization Required"
          detail="Your account role does not have supervisory verification permissions."
          icon="shield"
        />
      ) : (
        <>
          <SearchField
            value={query}
            onChange={setQuery}
            placeholder="Search by child name or submission title…"
          />

          {/* Filter Pills */}
          <View style={vStyles.filterStrip}>
            {(['all', 'home', 'diet', 'attendance'] as const).map((value) => {
              const active = kind === value;
              return (
                <Pressable
                  key={value}
                  onPress={() => setKind(value)}
                  accessibilityRole="button"
                  style={[vStyles.filterPill, active && vStyles.filterPillActive]}
                >
                  <Text style={[vStyles.filterPillText, active && vStyles.filterPillTextActive]}>
                    {value === 'all' ? 'All Records' : value.toUpperCase()}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {decisionBanner ? (
            <View style={{ marginBottom: space.sm }}>
              <NoticeBanner tone="teal" title="Decision Saved" message={decisionBanner} />
            </View>
          ) : null}

          <SectionHeading count={filtered.length}>Awaiting Verification</SectionHeading>
          <LoadState loading={pending.loading} error={pending.error} retry={() => void pending.reload()}>
            {filtered.length ? (
              filtered.map((row, i) => (
                <VerificationRow
                  key={recordId(row) || String(i)}
                  row={row}
                  onReviewed={pending.reload}
                  onSuccess={setDecisionBanner}
                />
              ))
            ) : (
              <Empty
                title={query || kind !== 'all' ? 'No matching submissions found' : 'All submissions verified'}
                detail={
                  query || kind !== 'all'
                    ? 'Try adjusting your search query or category filter.'
                    : 'No pending therapy logs currently require supervisor sign-off.'
                }
                icon="check-circle"
              />
            )}
          </LoadState>
        </>
      )}
    </Screen>
  );
}

const vStyles = StyleSheet.create({
  cardHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xs,
  },
  evidenceImage: {
    width: '100%',
    height: 240,
    borderRadius: round.md,
    marginVertical: space.sm,
    backgroundColor: color.bgSubtle,
  },
  ackCheckboxRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: space.sm,
  },
  ackText: {
    fontSize: typography.size.body,
    color: color.ink,
    fontWeight: typography.weight.medium,
    flex: 1,
  },
  buttonRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.xs,
  },
  buttonCell: {
    flexGrow: 1,
    minWidth: 136,
  },
  filterStrip: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.md,
  },
  filterPill: {
    paddingHorizontal: 12,
    paddingVertical: 6,
    borderRadius: round.full,
    backgroundColor: color.bgSubtle,
    borderWidth: 1,
    borderColor: color.divider,
  },
  filterPillActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primary,
  },
  filterPillText: {
    color: color.inkSecondary,
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
  },
  filterPillTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
});
