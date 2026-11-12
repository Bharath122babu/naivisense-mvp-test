import React, { useEffect, useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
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

async function fetchPage(offset: number): Promise<ReferencePage> {
  const res = await api.request<unknown>('GET', '/rag/jobs', { query: { limit: 25, offset } });
  return parseReferencePage(res.data, res.headers.get('x-next-offset'), offset);
}

export default function ReferenceJobs() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const [title, setTitle] = useState('');
  const [content, setContent] = useState('');
  const [audience, setAudience] = useState<ReferenceAudience>('clinical');
  const [busy, setBusy] = useState(false);
  const [paging, setPaging] = useState(false);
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
        <AppHeader title="Reference Indexing" onBack={goBack} />
        <Heading title="Access Restricted" />
        <Empty
          title="Centre Head Access Required"
          detail="Knowledge base indexing and reference materials are managed by facility administrators."
        />
      </Screen>
    );
  }

  async function enqueue() {
    if (busy) return;
    setError(null);
    let payload: ReturnType<typeof buildReferenceJob>;
    try {
      payload = buildReferenceJob(title, content, audience);
    } catch (e) {
      setError(asMessage(e));
      return;
    }
    setBusy(true);
    try {
      const reply = await api.post<unknown>('/rag/jobs', payload, { idempotent: false });
      parseReferenceJob(reply);
      setTitle('');
      setContent('');
      await initial.reload();
      Alert.alert(
        'Reference Job Queued',
        'Your reference material has been queued for semantic embedding. Check status in the table below.'
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function retry(job: ReferenceJob) {
    if (busy || job.status !== 'failed') return;
    setBusy(true);
    setError(null);
    try {
      parseReferenceJob(
        await api.post<unknown>(referenceRetryPath(job.id), undefined, { idempotent: false })
      );
      await initial.reload();
      Alert.alert('Job Retried', 'The failed indexing job was resubmitted for processing.');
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
    <Screen>
      <AppHeader
        title="Knowledge Base Jobs"
        subtitle="RAG Reference Indexing"
        onBack={goBack}
      />

      <Heading
        eyebrow="Clinical Intelligence"
        title="Knowledge Base Indexing"
        description="Submit validated clinical practice guidelines, milestone reference protocols, and facility standard operating procedures for semantic AI assistance."
      />

      <Panel style={localStyles.enqueueCard}>
        <SectionHeading>Index New Clinical Material</SectionHeading>
        <Input
          label="Document / Reference Title"
          value={title}
          onChange={setTitle}
          placeholder="e.g. Pediatric Sensory Processing Assessment Protocol v2"
        />

        <Text style={styles.fieldLabel}>Target Audience Scope</Text>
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

        <Input
          label="Clinical Reference Content"
          value={content}
          onChange={setContent}
          multiline
          placeholder="Paste guidelines, milestone indicators, intervention strategies..."
        />

        <InlineError message={error} />

        <Action
          label="Queue for Semantic Embedding"
          busy={busy}
          disabled={!title.trim() || !content.trim() || busy}
          onPress={() =>
            Alert.alert(
              'Queue Reference Material',
              'The backend will parse and embed this clinical material into the centre RAG index. Continue?',
              [
                { text: 'Cancel', style: 'cancel' },
                { text: 'Queue Job', onPress: () => void enqueue() },
              ]
            )
          }
        />
      </Panel>

      <SectionHeading count={jobs.length}>Recent Indexing Jobs</SectionHeading>

      <LoadState loading={initial.loading} error={initial.error} retry={() => void initial.reload()}>
        {jobs.length ? (
          <View style={{ gap: 8 }}>
            {jobs.map((job) => {
              const statusTone =
                job.status === 'done'
                  ? 'green'
                  : job.status === 'failed'
                  ? 'red'
                  : 'amber';
              return (
                <Panel key={job.id} style={localStyles.jobCard}>
                  <View style={localStyles.jobHeader}>
                    <View style={{ flex: 1 }}>
                      <Text style={localStyles.jobTitle}>{job.title}</Text>
                      <Text style={localStyles.jobMeta}>
                        Status: {job.status.toUpperCase()} · Attempts: {job.attempts} · ID: {job.id.slice(-6)}
                      </Text>
                    </View>
                    <Tag tone={statusTone}>{job.status.toUpperCase()}</Tag>
                  </View>

                  {job.status === 'failed' && (
                    <Action
                      label="Retry Indexing"
                      danger
                      compact
                      busy={busy}
                      onPress={() => void retry(job)}
                    />
                  )}
                </Panel>
              );
            })}

            {cursor !== null && (
              <Action
                label="Load Older Indexing Jobs"
                secondary
                busy={paging}
                onPress={() => void more()}
              />
            )}
          </View>
        ) : (
          <Empty
            title="No Knowledge Base Jobs"
            detail="No reference documents have been submitted for indexing at your centre."
          />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  enqueueCard: {
    padding: 16,
    gap: 10,
    marginBottom: 8,
  },
  chipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    marginVertical: 4,
  },
  chip: {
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
  chipSelected: {
    borderColor: color.primary,
    backgroundColor: color.primaryPale,
  },
  chipText: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '600',
    color: color.inkSecondary,
  },
  chipTextSelected: {
    color: color.primary,
    fontWeight: '700',
  },
  jobCard: {
    padding: 14,
    gap: 8,
  },
  jobHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: 8,
  },
  jobTitle: {
    fontFamily: typography.font,
    fontSize: 14,
    fontWeight: '700',
    color: color.ink,
  },
  jobMeta: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
    marginTop: 2,
  },
});
