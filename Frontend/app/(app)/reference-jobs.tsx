import React, { useEffect, useState } from 'react';
import { Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import {
  buildReferenceJob,
  parseReferenceJob,
  parseReferencePage,
  referenceRetryPath,
  type ReferenceAudience,
  type ReferenceJob,
  type ReferencePage,
} from '../../src/api/referenceJobs';
import { useRemote } from '../../src/hooks/useRemote';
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
  Screen,
  SectionHeader,
  StatusBadge,
} from '../../src/components/Ui';
import {
  borders,
  colors,
  layout,
  radius,
  space,
  typography,
  typographyStyles,
} from '../../src/theme/tokens';
import { useSafeBack } from '../../src/navigation/back';

async function fetchPage(offset: number): Promise<ReferencePage> {
  const res = await api.request<unknown>('GET', '/rag/jobs', { query: { limit: 25, offset } });
  return parseReferencePage(res.data, res.headers.get('x-next-offset'), offset);
}

export default function ReferenceJobs() {
  const goBack = useSafeBack();
  const { state } = useAuth();
  const [title, setTitle] = useState('');
  const [content, setContent] = useState('');
  const [audience, setAudience] = useState<ReferenceAudience>('clinical');
  const [busy, setBusy] = useState(false);
  const [paging, setPaging] = useState(false);
  const [confirmQueue, setConfirmQueue] = useState(false);
  const [feedback, setFeedback] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [jobs, setJobs] = useState<ReferenceJob[]>([]);
  const [cursor, setCursor] = useState<number | null>(null);

  const initial = useRemote(
    () =>
      state.user?.role === 'center_head'
        ? fetchPage(0)
        : Promise.resolve({ jobs: [], nextOffset: null }),
    [state.user?._id, state.user?.role]
  );

  useEffect(() => {
    setJobs(initial.data?.jobs ?? []);
    setCursor(initial.data?.nextOffset ?? null);
  }, [initial.data]);

  if (state.user?.role !== 'center_head') {
    return (
      <Screen>
        <PageHeader title="Reference Indexing" onBack={goBack} />
        <EmptyState
          title="Centre Head Access Required"
          detail="Knowledge base indexing and reference materials are managed by facility administrators."
          icon="shield"
        />
      </Screen>
    );
  }

  function requestEnqueue() {
    setError(null);
    setFeedback(null);
    try {
      buildReferenceJob(title, content, audience);
      setConfirmQueue(true);
    } catch (e) {
      setError(asMessage(e));
    }
  }

  async function enqueue() {
    if (busy) return;
    setError(null);
    let payload: ReturnType<typeof buildReferenceJob>;
    try {
      payload = buildReferenceJob(title, content, audience);
    } catch (e) {
      setError(asMessage(e));
      setConfirmQueue(false);
      return;
    }
    setBusy(true);
    try {
      const reply = await api.post<unknown>('/rag/jobs', payload, { idempotent: false });
      parseReferenceJob(reply);
      setTitle('');
      setContent('');
      setConfirmQueue(false);
      await initial.reload();
      setFeedback('Reference material queued for semantic embedding.');
    } catch (e) {
      setError(asMessage(e));
      setConfirmQueue(false);
    } finally {
      setBusy(false);
    }
  }

  async function retry(job: ReferenceJob) {
    if (busy || job.status !== 'failed') return;
    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      parseReferenceJob(
        await api.post<unknown>(referenceRetryPath(job.id), undefined, { idempotent: false })
      );
      await initial.reload();
      setFeedback(`Job "${job.title}" resubmitted for processing.`);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function more() {
    if (cursor === null || paging || busy) return;
    setPaging(true);
    setError(null);
    try {
      const next = await fetchPage(cursor);
      setJobs((prev) => {
        const ids = new Set(prev.map((j) => j.id));
        return [...prev, ...next.jobs.filter((j) => !ids.has(j.id))];
      });
      setCursor(next.nextOffset);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setPaging(false);
    }
  }

  const audiences: { id: ReferenceAudience; label: string }[] = [
    { id: 'clinical', label: 'Clinical Staff Guidance' },
    { id: 'parent', label: 'Parent & Caregiver Guidance' },
  ];

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={initial.loading}
          onRefresh={() => void initial.reload()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        eyebrow="Clinical Intelligence"
        title="Knowledge Base Indexing"
        subtitle="Queue practice protocols and centre guidance for grounded AI retrieval."
        onBack={goBack}
      />

      {feedback ? <NoticeBanner tone="teal" title="Indexing Updated" message={feedback} /> : null}

      <Card variant="standard" style={localStyles.enqueueCard}>
        <SectionHeader title="Index New Clinical Material" />
        <FormField
          label="Document / Reference Title"
          value={title}
          onChangeText={setTitle}
          placeholder="e.g. Pediatric Sensory Processing Protocol v2"
        />

        <Text style={localStyles.fieldLabel}>Target Audience Scope</Text>
        <View style={localStyles.chipGroup}>
          {audiences.map((a) => {
            const isSelected = audience === a.id;
            return (
              <Pressable
                key={a.id}
                accessibilityRole="radio"
                accessibilityState={{ checked: isSelected }}
                onPress={() => setAudience(a.id)}
                style={[localStyles.chip, isSelected && localStyles.chipSelected]}
              >
                <Text style={[localStyles.chipText, isSelected && localStyles.chipTextSelected]}>
                  {a.label}
                </Text>
              </Pressable>
            );
          })}
        </View>

        <FormField
          label="Clinical Reference Content"
          type="multiline"
          value={content}
          onChangeText={setContent}
          placeholder="Paste clinical guidelines, milestone indicators, or safe home strategies..."
        />

        <InlineError message={error} />

        <Button
          label="Queue for Semantic Embedding"
          variant="primary"
          leadingIcon="activity"
          loading={busy}
          disabled={!title.trim() || !content.trim() || busy}
          onPress={requestEnqueue}
        />
      </Card>

      <SectionHeader title="Recent Indexing Jobs" count={jobs.length} />

      <LoadState loading={initial.loading} error={initial.error} retry={() => void initial.reload()}>
        {jobs.length ? (
          <View style={localStyles.jobsList}>
            {jobs.map((job) => (
              <Card key={job.id} variant="standard" style={localStyles.jobCard}>
                <View style={localStyles.jobHeader}>
                  <View style={localStyles.jobTitleCol}>
                    <Text style={localStyles.jobTitle}>{job.title}</Text>
                    <Text style={localStyles.jobMeta}>
                      Attempts: {job.attempts} · ID: {job.id.slice(-6)}
                    </Text>
                  </View>
                  <StatusBadge
                    status={job.status}
                    label={job.status.toUpperCase()}
                    size="compact"
                  />
                </View>

                {job.status === 'failed' ? (
                  <Button
                    label="Retry Indexing"
                    variant="destructive"
                    size="small"
                    leadingIcon="refresh"
                    fullWidth={false}
                    loading={busy}
                    onPress={() => void retry(job)}
                  />
                ) : null}
              </Card>
            ))}

            {cursor !== null ? (
              <Button
                label="Load Older Indexing Jobs"
                variant="secondary"
                loading={paging}
                onPress={() => void more()}
              />
            ) : null}
          </View>
        ) : (
          <EmptyState
            title="No Knowledge Base Jobs"
            detail="No reference documents have been submitted for indexing at your centre."
            icon="file-text"
          />
        )}
      </LoadState>

      <ConfirmationDialog
        visible={confirmQueue}
        title="Queue Reference Material?"
        message="The backend will validate and embed this material into your centre's private RAG index."
        confirmLabel="Queue Job"
        loading={busy}
        onConfirm={() => void enqueue()}
        onCancel={() => setConfirmQueue(false)}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  enqueueCard: {
    gap: space.md,
  },
  fieldLabel: {
    ...typographyStyles.label,
    color: colors.textSecondary,
  },
  chipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  chip: {
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    paddingHorizontal: space.md,
    paddingVertical: space.sm,
    minHeight: layout.minTouchTarget,
    justifyContent: 'center',
    alignItems: 'center',
  },
  chipSelected: {
    borderColor: colors.accent,
    backgroundColor: colors.surfaceSoftTeal,
  },
  chipText: {
    ...typographyStyles.caption,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  chipTextSelected: {
    color: colors.accentDeep,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  jobsList: {
    gap: space.sm,
  },
  jobCard: {
    gap: space.sm,
  },
  jobHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  jobTitleCol: {
    flex: 1,
    minWidth: 0,
  },
  jobTitle: {
    ...typographyStyles.cardTitle,
  },
  jobMeta: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
});
