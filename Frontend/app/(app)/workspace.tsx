import React, { useEffect, useRef, useState } from 'react';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import type { ChatMessage, Child } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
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
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { color, round, space, typography } from '../../src/theme/tokens';

type Turn = Pick<ChatMessage, 'role' | 'content'>;

export default function Workspace() {
  const { state } = useAuth();
  const router = useRouter();
  const params = useLocalSearchParams<{ childId?: string }>();
  const initialChildId =
    typeof params.childId === 'string' && /^[a-f\d]{24}$/i.test(params.childId) ? params.childId : '';
  const role = state.user?.role;
  const allowed = ['center_head', 'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'].includes(
    role ?? ''
  );

  const children = useRemote(
    () => (allowed ? data.children.list() : Promise.resolve([])),
    [state.user?._id, allowed]
  );
  const aiStatus = useRemote(
    () => (allowed ? data.chat.status() : Promise.resolve({} as Record<string, unknown>)),
    [state.user?._id, allowed]
  );

  const [selected, setSelected] = useState<Child | null>(null);
  const [message, setMessage] = useState('');
  const [turns, setTurns] = useState<Turn[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const generation = useRef(0);
  const selectedId = useRef('');

  function chooseChild(child: Child) {
    generation.current++;
    selectedId.current = child._id;
    setSelected(child);
    setTurns([]);
    setMessage('');
    setError(null);
    setBusy(false);
  }

  useEffect(() => {
    if (!initialChildId || !children.data) return;
    const child = children.data.find((item) => item._id === initialChildId);
    if (child && selectedId.current !== child._id) chooseChild(child);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [initialChildId, children.data]);

  useEffect(
    () => () => {
      generation.current++;
      selectedId.current = '';
    },
    []
  );

  async function ask() {
    if (!allowed || busy || !selected || !message.trim() || message.length > 10000) return;
    const actorChild = selected._id;
    const prompt = message.trim();
    const current = ++generation.current;
    setBusy(true);
    setError(null);
    try {
      const reply = await data.chat.clinical(actorChild, prompt, turns as ChatMessage[]);
      if (generation.current !== current || selectedId.current !== actorChild) return;
      setTurns((prev) =>
        [...prev, { role: 'user' as const, content: prompt }, { role: 'assistant' as const, content: reply.content }].slice(
          -12
        )
      );
      setMessage('');
    } catch (e) {
      if (generation.current === current) setError(asMessage(e));
    } finally {
      if (generation.current === current) setBusy(false);
    }
  }

  if (!allowed) {
    return (
      <Screen>
        <Heading title="Clinical Workspace" eyebrow="Restricted Access" />
        <Empty
          title="Clinical Authorization Required"
          detail="This workspace is restricted to licensed centre therapists, psychologists, and specialists."
          icon="shield"
        />
      </Screen>
    );
  }

  const workspaceTitle =
    role === 'dietician'
      ? 'Dietician Workspace'
      : role === 'clinical_psychologist'
      ? 'Psychology Workspace'
      : 'Clinical AI Workspace';

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={children.loading || aiStatus.loading}
          onRefresh={() => void Promise.allSettled([children.reload(), aiStatus.reload()])}
          tintColor={color.primary}
        />
      }
    >
      <Heading
        eyebrow="Specialist Tools"
        title={workspaceTitle}
        description="Evidence-backed drafts, developmental prompts, and reference queries."
      />

      {/* Mandatory Clinical Disclaimer */}
      <NoticeBanner
        tone="teal"
        title="Professional Decision Support"
        message="AI suggestions are preliminary drafts generated for clinical review. All evaluations, diagnoses, and therapy modifications require direct professional oversight."
      />

      {/* AI Service Status Panel */}
      <Panel style={styles.servicePanel}>
        <View style={styles.serviceHeader}>
          <Icon name="activity" size={18} color={color.teal} />
          <Text style={styles.serviceTitle}>Clinical AI Engine</Text>
          <Tag tone="teal" size="compact">
            Active
          </Tag>
        </View>
        <Text style={styles.serviceDetail}>
          Provider: {String(aiStatus.data?.provider || 'Configured via FastAPI backend')}
        </Text>
      </Panel>

      {/* Choose Child Section */}
      <SectionHeading count={children.data?.length}>Select Patient Context</SectionHeading>
      <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
        {children.data?.length ? (
          <View style={styles.childGrid}>
            {children.data.map((child) => {
              const isSelected = selected?._id === child._id;
              return (
                <Panel
                  key={child._id}
                  style={[styles.childPickCard, isSelected && styles.childPickCardSelected]}
                  onPress={() => chooseChild(child)}
                >
                  <RecordRow
                    title={child.name}
                    description={child.severity ? `${child.severity} support` : 'Active care record'}
                    right={isSelected ? 'Selected' : undefined}
                    icon="users"
                  />
                </Panel>
              );
            })}
          </View>
        ) : (
          <Empty title="No authorized children found" icon="users" />
        )}
      </LoadState>

      {/* Selected Child Clinical Conversation */}
      {selected ? (
        <>
          <Panel style={styles.selectedChildBanner}>
            <View style={styles.selectedChildTop}>
              <View style={styles.childAvatar}>
                <Text style={styles.avatarText}>
                  {(selected.name || 'C').slice(0, 2).toUpperCase()}
                </Text>
              </View>
              <View style={{ flex: 1 }}>
                <Tag tone="teal" size="compact">
                  Active Patient Context
                </Tag>
                <Text style={styles.selectedName}>{selected.name}</Text>
              </View>
            </View>
            <Action
              label="View full patient record"
              secondary
              compact
              icon="chevron-right"
              onPress={() =>
                router.push({ pathname: '/(app)/child/[id]', params: { id: selected._id } })
              }
            />
          </Panel>

          <SectionHeading>Clinical Consultation Turns</SectionHeading>
          {turns.length ? (
            turns.map((turn, index) => {
              const isClinician = turn.role === 'user';
              return (
                <View
                  key={index}
                  style={[
                    styles.turnBubble,
                    isClinician ? styles.clinicianBubble : styles.aiBubble,
                  ]}
                >
                  <View style={styles.turnHeader}>
                    <Tag tone={isClinician ? 'blue' : 'teal'} size="compact">
                      {isClinician ? 'Clinician Query' : 'Clinical Draft'}
                    </Tag>
                  </View>
                  <Text style={styles.turnText}>{turn.content}</Text>
                </View>
              );
            })
          ) : (
            <Empty
              title="No queries submitted for this child"
              detail="Enter a clinical inquiry below to generate diagnostic prompts, sensory considerations, or home activity plans."
              icon="workspace"
            />
          )}

          {/* Prompt Composer */}
          <Panel style={{ marginTop: space.md }}>
            <Input
              label="Clinical Inquiry"
              placeholder="e.g. Suggest vestibular exercises for sensory regulation during circle time..."
              value={message}
              onChange={setMessage}
              multiline
            />
            <InlineError message={error} />
            <Action
              label="Generate clinical draft"
              busy={busy}
              icon="check"
              disabled={!message.trim() || message.length > 10000}
              onPress={() => void ask()}
            />
          </Panel>
        </>
      ) : null}

      {/* Related Shortcuts */}
      <SectionHeading>Related Clinical Operations</SectionHeading>
      <Panel>
        <RecordRow
          title="Child Directory & Care Plans"
          description="View complete diagnostic profiles and goals"
          icon="users"
          onPress={() => router.push('/(app)/children')}
        />
        {role === 'center_head' ? (
          <RecordRow
            title="Reference Knowledge Jobs"
            description="Manage indexed vector embeddings and documents"
            icon="activity"
            onPress={() => router.push('/(app)/reference-jobs')}
          />
        ) : null}
        {role !== 'dietician' && role !== 'clinical_psychologist' ? (
          <RecordRow
            title="Session Supervision Reviews"
            description="Supervise notes and parent feedback"
            icon="reviews"
            onPress={() => router.push('/(app)/reviews')}
          />
        ) : null}
      </Panel>
    </Screen>
  );
}

const styles = StyleSheet.create({
  servicePanel: {
    backgroundColor: color.bgSubtle,
    borderColor: color.divider,
    padding: space.md,
    marginBottom: space.md,
  },
  serviceHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    marginBottom: 4,
  },
  serviceTitle: {
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
    flex: 1,
  },
  serviceDetail: {
    fontSize: typography.size.small,
    color: color.inkMuted,
  },
  childGrid: {
    gap: space.xs,
  },
  childPickCard: {
    paddingVertical: space.xs,
    paddingHorizontal: space.sm,
    marginBottom: space.xs,
  },
  childPickCardSelected: {
    borderColor: color.primary,
    backgroundColor: color.primaryPale,
  },
  selectedChildBanner: {
    backgroundColor: color.tealPale,
    borderColor: color.tealBorder,
    marginTop: space.md,
  },
  selectedChildTop: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    marginBottom: space.md,
  },
  childAvatar: {
    width: 44,
    height: 44,
    borderRadius: round.full,
    backgroundColor: color.surface,
    borderWidth: 1.5,
    borderColor: color.teal,
    justifyContent: 'center',
    alignItems: 'center',
  },
  avatarText: {
    color: color.teal,
    fontWeight: typography.weight.bold,
    fontSize: typography.size.small,
  },
  selectedName: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
    marginTop: 2,
  },
  turnBubble: {
    padding: space.md,
    borderRadius: round.lg,
    borderWidth: 1,
    marginBottom: space.md,
  },
  clinicianBubble: {
    backgroundColor: color.primaryPale,
    borderColor: color.primaryBorder,
    marginLeft: space.lg,
  },
  aiBubble: {
    backgroundColor: color.surface,
    borderColor: color.border,
    marginRight: space.lg,
  },
  turnHeader: {
    marginBottom: space.xs,
  },
  turnText: {
    fontSize: typography.size.body,
    color: color.ink,
    lineHeight: 22,
  },
});
