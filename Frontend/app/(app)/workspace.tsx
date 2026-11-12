import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  KeyboardAvoidingView,
  Platform,
  Pressable,
  RefreshControl,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import type { AiDraftRecord, AiStatusInfo, ChatMessage, Child } from '../../src/data/domain';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Avatar,
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  PageHeader,
  RecordRow,
  Screen,
  SectionHeader,
  Tag,
} from '../../src/components/Ui';
import {
  AIContextSelector,
  AIGenerationStatus,
  AIMessage,
  CLINICAL_AI_NOTICE,
  ClinicalDraftCard,
  canAccessClinicalAiWorkspace,
  canGenerateAiDrafts,
  getAvailableAiCapabilities,
  validateAiMessageInput,
  type AIGenerationStatusState,
  type AiCapabilitySpec,
} from '../../src/components/ai';
import { VoiceDictationButton } from '../../src/components/VoiceDictationButton';
import { Icon } from '../../src/components/Icons';
import {
  borders,
  colors,
  layout,
  radius,
  space,
  typography,
  typographyStyles,
} from '../../src/theme/tokens';

type WorkspaceMode = 'consultation' | 'drafts';

export default function Workspace() {
  const { state } = useAuth();
  const router = useRouter();
  const params = useLocalSearchParams<{ childId?: string }>();
  const initialChildId =
    typeof params.childId === 'string' && /^[a-f\d]{24}$/i.test(params.childId)
      ? params.childId
      : '';

  const role = state.user?.role;
  const allowed = canAccessClinicalAiWorkspace(role);
  const supportsDrafts = canGenerateAiDrafts(role);
  const capabilities = useMemo(() => getAvailableAiCapabilities(role), [role]);

  const children = useRemote<Child[]>(
    () => (allowed ? data.children.list() : Promise.resolve([])),
    [state.user?._id, allowed]
  );
  const aiStatus = useRemote<AiStatusInfo>(
    () => (allowed ? data.chat.status() : Promise.resolve({})),
    [state.user?._id, allowed]
  );

  const [selected, setSelected] = useState<Child | null>(null);
  const [childSearch, setChildSearch] = useState('');
  const [mode, setMode] = useState<WorkspaceMode>('consultation');

  // Consultation Chat State
  const [message, setMessage] = useState('');
  const [lastPrompt, setLastPrompt] = useState('');
  const [turns, setTurns] = useState<ChatMessage[]>([]);
  const [chatStatus, setChatStatus] = useState<AIGenerationStatusState>('idle');
  const [chatError, setChatError] = useState<string | null>(null);

  // Structured Draft Generation & Review State
  const [selectedCapability, setSelectedCapability] = useState<AiCapabilitySpec['id']>(
    () => capabilities[0]?.id ?? 'therapy_plan'
  );
  const [draftStatus, setDraftStatus] = useState<AIGenerationStatusState>('idle');
  const [draftError, setDraftError] = useState<string | null>(null);
  const [confirmApproveDraft, setConfirmApproveDraft] = useState<AiDraftRecord | null>(null);
  const [approving, setApproving] = useState(false);
  const [approvalNotice, setApprovalNotice] = useState<string | null>(null);

  const generation = useRef(0);
  const selectedId = useRef('');

  const drafts = useRemote<AiDraftRecord[]>(
    () =>
      allowed && supportsDrafts && selected
        ? data.ai.drafts(recordId(selected))
        : Promise.resolve([]),
    [allowed, supportsDrafts, selected?._id]
  );

  useEffect(() => {
    if (capabilities.length > 0 && !capabilities.some((c) => c.id === selectedCapability)) {
      setSelectedCapability(capabilities[0]!.id);
    }
  }, [capabilities, selectedCapability]);

  function chooseChild(child: Child) {
    generation.current++;
    selectedId.current = recordId(child);
    setSelected(child);
    setTurns([]);
    setMessage('');
    setLastPrompt('');
    setChatStatus('idle');
    setChatError(null);
    setDraftStatus('idle');
    setDraftError(null);
    setApprovalNotice(null);
  }

  useEffect(() => {
    if (!initialChildId || !children.data) return;
    const match = children.data.find((item) => recordId(item) === initialChildId);
    if (match && selectedId.current !== recordId(match)) {
      chooseChild(match);
    }
  }, [initialChildId, children.data]);

  useEffect(
    () => () => {
      generation.current++;
      selectedId.current = '';
    },
    []
  );

  async function ask(overridePrompt?: string) {
    if (!allowed || chatStatus === 'generating' || !selected) return;
    const rawPrompt = overridePrompt ?? message;
    const validation = validateAiMessageInput(rawPrompt);
    if (!validation.valid) {
      setChatError(validation.error || 'Enter a clinical inquiry.');
      return;
    }
    const actorChild = recordId(selected);
    const prompt = rawPrompt.trim();
    const current = ++generation.current;
    setLastPrompt(prompt);
    setChatStatus('generating');
    setChatError(null);

    try {
      const reply = await data.chat.clinical(actorChild, prompt, turns);
      if (generation.current !== current || selectedId.current !== actorChild) return;

      const userTurn: ChatMessage = {
        _id: `user-${current}`,
        role: 'user',
        content: prompt,
        created_at: new Date().toISOString(),
      };
      setTurns((prev) => [...prev, userTurn, reply].slice(-14));
      if (!overridePrompt) setMessage('');
      setChatStatus('completed');
    } catch (e) {
      if (generation.current === current) {
        setChatStatus('failed');
        setChatError(asMessage(e));
      }
    }
  }

  function cancelActiveGeneration(kind: WorkspaceMode) {
    generation.current++;
    if (kind === 'consultation') {
      setChatStatus('cancelled');
    } else {
      setDraftStatus('cancelled');
    }
  }

  async function generateStructuredDraft() {
    if (!allowed || !supportsDrafts || !selected || draftStatus === 'generating') return;
    const actorChild = recordId(selected);
    const current = ++generation.current;
    setDraftStatus('generating');
    setDraftError(null);
    setApprovalNotice(null);

    try {
      switch (selectedCapability) {
        case 'therapy_plan':
          await data.ai.generateTherapyPlan(actorChild);
          break;
        case 'home_plan_summary':
          await data.ai.generateHomePlanSummary(actorChild);
          break;
        case 'diet_summary':
          await data.ai.generateDietSummary(actorChild);
          break;
        case 'reinforcement_activities':
          await data.ai.generateReinforcementActivities(actorChild);
          break;
        case 'insights':
          await data.ai.generateInsights(actorChild);
          break;
      }
      if (generation.current !== current || selectedId.current !== actorChild) return;
      setDraftStatus('completed');
      await drafts.reload();
    } catch (e) {
      if (generation.current === current) {
        setDraftStatus('failed');
        setDraftError(asMessage(e));
      }
    }
  }

  async function handleApproveDraft() {
    if (!confirmApproveDraft || approving) return;
    setApproving(true);
    setDraftError(null);
    setApprovalNotice(null);
    try {
      await data.ai.approveDraft(recordId(confirmApproveDraft));
      setConfirmApproveDraft(null);
      setApprovalNotice('Draft approved and logged with your clinical sign-off.');
      await drafts.reload();
    } catch (e) {
      setDraftError(asMessage(e));
      setConfirmApproveDraft(null);
    } finally {
      setApproving(false);
    }
  }

  if (!allowed) {
    return (
      <Screen>
        <PageHeader title="Clinical Workspace" eyebrow="Restricted Access" />
        <EmptyState
          title="Clinical Authorization Required"
          detail="This workspace is restricted to licensed centre therapists, psychologists, dieticians, and centre heads."
          icon="shield"
        />
      </Screen>
    );
  }

  const workspaceTitle =
    role === 'dietician'
      ? 'Dietician AI Workspace'
      : role === 'clinical_psychologist'
      ? 'Psychology AI Workspace'
      : 'Clinical AI Workspace';

  const statusData = aiStatus.data;
  const activeCap = capabilities.find((c) => c.id === selectedCapability);
  const pendingDraftCount = (drafts.data ?? []).filter((d) => d.status === 'pending').length;

  return (
    <KeyboardAvoidingView
      style={localStyles.keyboardRoot}
      behavior={Platform.OS === 'ios' ? 'padding' : undefined}
    >
      <Screen
        refreshControl={
          <RefreshControl
            refreshing={children.loading || aiStatus.loading || drafts.loading}
            onRefresh={() =>
              void Promise.allSettled([
                children.reload(),
                aiStatus.reload(),
                selected ? drafts.reload() : Promise.resolve(),
              ])
            }
            tintColor={colors.accent}
            colors={[colors.accent]}
          />
        }
      >
        <PageHeader
          eyebrow="Clinical Decision Support"
          title={workspaceTitle}
          subtitle="Record-grounded clinical consultations and structured clinician-reviewed drafts."
        />

        <NoticeBanner
          tone="teal"
          title={CLINICAL_AI_NOTICE.title}
          message={CLINICAL_AI_NOTICE.message}
        />

        {/* AI Service Health & Rate Limits */}
        <Card variant="standard" padding="compact" style={localStyles.engineCard}>
          <View style={localStyles.engineRow}>
            <View style={localStyles.engineLeft}>
              <Icon name="activity" size={18} color={colors.accent} />
              <View style={localStyles.engineTextCol}>
                <Text style={localStyles.engineTitle}>Clinical AI Engine</Text>
                <Text style={localStyles.engineMeta}>
                  {statusData?.provider
                    ? `${String(statusData.provider)}${statusData.model ? ` · ${String(statusData.model)}` : ''}`
                    : 'Configured via FastAPI backend'}
                </Text>
              </View>
            </View>
            <Tag tone={statusData?.configured === false ? 'amber' : 'teal'} size="compact">
              {statusData?.configured === false ? 'Check Setup' : 'Ready'}
            </Tag>
          </View>
          {statusData?.limits ? (
            <Text style={localStyles.limitsCaption}>
              Rate window: {statusData.limits.user_per_minute ?? '—'}/min per clinician ·{' '}
              {statusData.limits.centre_per_day ?? '—'}/day centre quota
            </Text>
          ) : null}
        </Card>

        {/* Patient Context Selector */}
        <SectionHeader title="Select Child Context" count={children.data?.length} />
        <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
          {children.data?.length ? (
            <AIContextSelector
              childrenList={children.data}
              selectedChildId={selected ? recordId(selected) : ''}
              onSelectChild={chooseChild}
              searchQuery={childSearch}
              onSearchChange={setChildSearch}
              compact={Boolean(selected)}
            />
          ) : (
            <EmptyState
              title="No authorized children found"
              detail="Children assigned to your care scope appear here."
              icon="users"
            />
          )}
        </LoadState>

        {/* Active Child AI Workspace */}
        {selected ? (
          <View style={localStyles.workspaceSection}>
            <Card variant="clinical" style={localStyles.selectedBanner}>
              <View style={localStyles.selectedHeaderRow}>
                <Avatar
                  name={selected.name}
                  imageUrl={selected.avatar_url_signed}
                  role="child"
                  size="md"
                />
                <View style={localStyles.selectedTitleCol}>
                  <Tag tone="teal" size="compact">
                    Active Patient Context
                  </Tag>
                  <Text style={localStyles.selectedName}>{selected.name}</Text>
                </View>
                <Button
                  label="Child Profile"
                  variant="secondary"
                  size="small"
                  leadingIcon="chevron-right"
                  fullWidth={false}
                  onPress={() =>
                    router.push({ pathname: '/(app)/child/[id]', params: { id: recordId(selected) } })
                  }
                />
              </View>
            </Card>

            {/* Workspace Mode Switcher */}
            {supportsDrafts ? (
              <View style={localStyles.modeSwitcher}>
                <Pressable
                  accessibilityRole="tab"
                  accessibilityState={{ selected: mode === 'consultation' }}
                  onPress={() => setMode('consultation')}
                  style={[localStyles.modeTab, mode === 'consultation' && localStyles.modeTabActive]}
                >
                  <Text
                    style={[
                      localStyles.modeTabText,
                      mode === 'consultation' && localStyles.modeTabTextActive,
                    ]}
                  >
                    Consultation Q&A
                  </Text>
                </Pressable>
                <Pressable
                  accessibilityRole="tab"
                  accessibilityState={{ selected: mode === 'drafts' }}
                  onPress={() => setMode('drafts')}
                  style={[localStyles.modeTab, mode === 'drafts' && localStyles.modeTabActive]}
                >
                  <Text
                    style={[
                      localStyles.modeTabText,
                      mode === 'drafts' && localStyles.modeTabTextActive,
                    ]}
                  >
                    Structured Drafts{pendingDraftCount > 0 ? ` (${pendingDraftCount})` : ''}
                  </Text>
                </Pressable>
              </View>
            ) : null}

            {mode === 'consultation' ? (
              <View style={localStyles.tabBody}>
                <NoticeBanner
                  tone="info"
                  title="Ephemeral Clinical Session"
                  message="Consultation turns help clinicians explore care records in real time and are not stored in the child medical record. Switch to Structured Drafts to save reviewable plans."
                />

                {turns.length > 0 ? (
                  <View style={localStyles.turnsList}>
                    {turns.map((turn, idx) => (
                      <AIMessage
                        key={recordId(turn) || String(idx)}
                        role={turn.role}
                        senderLabel={turn.role === 'user' ? 'Clinician Query' : 'Clinical AI'}
                        content={turn.content}
                        createdAt={turn.created_at}
                        model={turn.model}
                        contextSources={turn.context_sources}
                        notice={turn.notice}
                        busy={chatStatus === 'generating'}
                        onRetry={
                          turn.role === 'assistant' && lastPrompt
                            ? () => void ask(lastPrompt)
                            : undefined
                        }
                      />
                    ))}
                  </View>
                ) : (
                  <EmptyState
                    title="Ready for clinical inquiry"
                    detail="Ask about session progression, sensory adaptations, communication strategies, or dietary cautions for this child."
                    icon="workspace"
                  />
                )}

                <AIGenerationStatus
                  status={chatStatus}
                  taskLabel="clinical consultation"
                  errorMessage={chatError}
                  onCancel={() => cancelActiveGeneration('consultation')}
                  onRetry={lastPrompt ? () => void ask(lastPrompt) : undefined}
                />

                <Card variant="standard" style={localStyles.composerCard}>
                  <View style={localStyles.composerTop}>
                    <Text style={localStyles.composerLabel}>Clinical Inquiry</Text>
                    <VoiceDictationButton
                      currentText={message}
                      onUpdateText={setMessage}
                      onError={setChatError}
                      disabled={chatStatus === 'generating'}
                    />
                  </View>
                  <FormField
                    label=""
                    type="multiline"
                    placeholder="e.g. Summarize recent session adherence and suggest transitions for afternoon routines..."
                    value={message}
                    onChangeText={setMessage}
                    maxLength={10000}
                    hint={`${message.length}/10000 · Patient-specific queries stay isolated to ${selected.name}.`}
                  />
                  <InlineError message={chatStatus !== 'failed' ? chatError : null} />
                  <Button
                    label={
                      chatStatus === 'generating' ? 'Generating Response…' : 'Ask Clinical Assistant'
                    }
                    variant="primary"
                    leadingIcon="chat"
                    loading={chatStatus === 'generating'}
                    disabled={!message.trim() || chatStatus === 'generating'}
                    onPress={() => void ask()}
                  />
                </Card>
              </View>
            ) : (
              <View style={localStyles.tabBody}>
                {approvalNotice ? (
                  <NoticeBanner tone="teal" title="Review Recorded" message={approvalNotice} />
                ) : null}

                {/* Capability Generator */}
                <Card variant="standard" style={localStyles.generatorCard}>
                  <SectionHeader title="Generate Clinical Draft" />
                  <View style={localStyles.capGrid}>
                    {capabilities.map((cap) => {
                      const active = cap.id === selectedCapability;
                      return (
                        <Pressable
                          key={cap.id}
                          accessibilityRole="radio"
                          accessibilityState={{ checked: active }}
                          onPress={() => setSelectedCapability(cap.id)}
                          style={[localStyles.capChip, active && localStyles.capChipActive]}
                        >
                          <Text
                            style={[
                              localStyles.capChipText,
                              active && localStyles.capChipTextActive,
                            ]}
                          >
                            {cap.shortLabel}
                          </Text>
                        </Pressable>
                      );
                    })}
                  </View>

                  {activeCap ? (
                    <Text style={localStyles.capDesc}>{activeCap.description}</Text>
                  ) : null}

                  <AIGenerationStatus
                    status={draftStatus}
                    taskLabel={activeCap?.shortLabel || 'clinical draft'}
                    errorMessage={draftError}
                    onCancel={() => cancelActiveGeneration('drafts')}
                    onRetry={() => void generateStructuredDraft()}
                  />

                  <InlineError message={draftStatus !== 'failed' ? draftError : null} />

                  <Button
                    label={
                      draftStatus === 'generating'
                        ? 'Drafting Plan…'
                        : `Generate ${activeCap?.shortLabel || 'Draft'}`
                    }
                    variant="primary"
                    leadingIcon="workspace"
                    loading={draftStatus === 'generating'}
                    disabled={!activeCap || draftStatus === 'generating'}
                    onPress={() => void generateStructuredDraft()}
                  />
                </Card>

                {/* Persisted Drafts for this Child */}
                <SectionHeader title="Saved AI Drafts for Child" count={drafts.data?.length} />
                <LoadState
                  loading={drafts.loading}
                  error={drafts.error}
                  retry={() => void drafts.reload()}
                >
                  {drafts.data?.length ? (
                    <View style={localStyles.draftsList}>
                      {drafts.data.map((draft) => (
                        <ClinicalDraftCard
                          key={recordId(draft)}
                          draft={draft}
                          role={role}
                          childName={selected.name}
                          busy={approving}
                          onApproveDraft={(d) => setConfirmApproveDraft(d)}
                          onOpenPlanWorkflow={(childId, tab) =>
                            router.push({
                              pathname: '/(app)/child/[id]',
                              params: { id: childId, tab },
                            })
                          }
                        />
                      ))}
                    </View>
                  ) : (
                    <EmptyState
                      title="No saved AI drafts yet"
                      detail="Generated structured drafts appear here in pending status until reviewed and approved by a licensed clinician."
                      icon="file-text"
                    />
                  )}
                </LoadState>
              </View>
            )}
          </View>
        ) : null}

        {/* Related Shortcuts */}
        <SectionHeader title="Related Clinical Operations" />
        <Card variant="standard">
          <RecordRow
            title="Child Directory & Care Plans"
            description="View complete diagnostic profiles and active goals"
            icon="users"
            onPress={() => router.push('/(app)/children')}
          />
          {role === 'center_head' ? (
            <RecordRow
              title="Reference Knowledge Jobs"
              description="Queue and monitor clinical protocol embeddings"
              icon="activity"
              onPress={() => router.push('/(app)/reference-jobs')}
            />
          ) : null}
          {role !== 'dietician' && role !== 'clinical_psychologist' ? (
            <RecordRow
              title="Session Supervision Reviews"
              description="Supervise clinical notes and parent feedback"
              icon="reviews"
              onPress={() => router.push('/(app)/reviews')}
            />
          ) : null}
        </Card>

        <ConfirmationDialog
          visible={Boolean(confirmApproveDraft)}
          title="Approve Clinical AI Draft?"
          message="Confirm you have reviewed all generated points, safety considerations, and child context before recording clinician approval."
          confirmLabel="Approve Draft"
          loading={approving}
          onConfirm={() => void handleApproveDraft()}
          onCancel={() => setConfirmApproveDraft(null)}
        />
      </Screen>
    </KeyboardAvoidingView>
  );
}

const localStyles = StyleSheet.create({
  keyboardRoot: {
    flex: 1,
  },
  engineCard: {
    gap: space.xs,
  },
  engineRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  engineLeft: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    flex: 1,
    minWidth: 0,
  },
  engineTextCol: {
    flex: 1,
    minWidth: 0,
  },
  engineTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  engineMeta: {
    ...typographyStyles.caption,
  },
  limitsCaption: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textSubtle,
  },
  workspaceSection: {
    gap: space.md,
  },
  selectedBanner: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accentBorder,
  },
  selectedHeaderRow: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  selectedTitleCol: {
    flex: 1,
    minWidth: 140,
    gap: space.xs,
    alignItems: 'flex-start',
  },
  selectedName: {
    ...typographyStyles.sectionTitle,
    color: colors.primaryDeep,
  },
  modeSwitcher: {
    flexDirection: 'row',
    gap: space.xs,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.button,
    padding: 3,
  },
  modeTab: {
    flex: 1,
    minHeight: layout.minTouchTarget - 6,
    borderRadius: radius.sm,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: space.sm,
  },
  modeTabActive: {
    backgroundColor: colors.surface,
  },
  modeTabText: {
    ...typographyStyles.caption,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  modeTabTextActive: {
    color: colors.primary,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  tabBody: {
    gap: space.md,
  },
  turnsList: {
    gap: space.md,
  },
  composerCard: {
    gap: space.sm,
  },
  composerTop: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
  },
  composerLabel: {
    ...typographyStyles.label,
    color: colors.textSecondary,
  },
  generatorCard: {
    gap: space.md,
  },
  capGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  capChip: {
    minHeight: layout.minTouchTarget - 6,
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surfaceMuted,
    alignItems: 'center',
    justifyContent: 'center',
  },
  capChipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  capChipText: {
    ...typographyStyles.caption,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  capChipTextActive: {
    color: colors.accentDeep,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  capDesc: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
  },
  draftsList: {
    gap: space.md,
  },
});
