import React, { useState } from 'react';
import {
  KeyboardAvoidingView,
  Platform,
  RefreshControl,
  StyleSheet,
  Text,
  TouchableOpacity,
  View,
} from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import type { AssistantConfig, ChatMessage, ChatThread, Child, RoleStarterQuestion } from '../../src/data/domain';
import { prettyDate, recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { asMessage } from '../../src/api/client';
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
  RecordRow,
  Screen,
  SectionHeader,
  StatusBadge,
  Tag,
} from '../../src/components/Ui';
import {
  AIContextSelector,
  AIGenerationStatus,
  AIMessage,
  getRoleAssistantDefaults,
  validateAiMessageInput,
  type AIGenerationStatusState,
} from '../../src/components/ai';
import { VoiceDictationButton } from '../../src/components/VoiceDictationButton';
import { Icon } from '../../src/components/Icons';
import { borders, colors, radius, space, typography, typographyStyles } from '../../src/theme/tokens';

export default function Chat() {
  const { state } = useAuth();
  const role = state.user?.role || 'parent';
  const userName = state.user?.name || (role === 'parent' ? 'Caregiver' : 'Clinician');
  const defaults = getRoleAssistantDefaults(role);

  const assistantConfig = useRemote<AssistantConfig>(() => data.chat.config(), [role]);
  const threads = useRemote(() => data.chat.threads(), []);
  const children = useRemote(() => data.children.list(), []);

  const [selected, setSelected] = useState<ChatThread | null>(null);
  const [childSearch, setChildSearch] = useState('');
  const [message, setMessage] = useState('');
  const [lastPrompt, setLastPrompt] = useState('');
  const [status, setStatus] = useState<AIGenerationStatusState>('idle');
  const [opening, setOpening] = useState(false);
  const [closing, setClosing] = useState(false);
  const [confirmClose, setConfirmClose] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState<string | null>(null);
  const [renamingThread, setRenamingThread] = useState<ChatThread | null>(null);
  const [newTitle, setNewTitle] = useState('');
  const [error, setError] = useState<string | null>(null);

  const config = assistantConfig.data;
  const assistantName = config?.identity.name || defaults.name;
  const assistantTitle = config?.identity.role_title || defaults.roleTitle;
  const assistantTagline = config?.identity.tagline || defaults.tagline;
  const assistantBadge = config?.identity.badge || defaults.badge;
  const starterQuestions: readonly RoleStarterQuestion[] =
    config?.starter_questions && config.starter_questions.length > 0
      ? config.starter_questions
      : defaults.starterQuestions;
  const safetyNotice = config?.safety_notice || defaults.safetyNotice;
  const isEmergencyRole = config?.emergency_support ?? defaults.emergencySupport;

  const history = useRemote<ChatMessage[]>(
    () => (selected ? data.chat.messages(recordId(selected)) : Promise.resolve([])),
    [selected?._id]
  );

  async function openForChild(child: Child | null, starterPrompt?: string) {
    if (opening) return;
    setError(null);
    setOpening(true);
    try {
      const childId = child ? recordId(child) : undefined;
      const childName = child?.name;
      const thread = await data.chat.open(childId, childName);
      setSelected(thread);
      setStatus('idle');
      setLastPrompt('');
      await threads.reload();
      if (starterPrompt) {
        setTimeout(() => void send(starterPrompt, thread), 100);
      }
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setOpening(false);
    }
  }

  async function startNewGeneralThread(starterPrompt?: string) {
    if (opening) return;
    setError(null);
    setOpening(true);
    try {
      const thread = await data.chat.open(undefined, undefined, `${assistantBadge} Consultation`, true);
      setSelected(thread);
      setStatus('idle');
      setLastPrompt('');
      await threads.reload();
      if (starterPrompt) {
        setTimeout(() => void send(starterPrompt, thread), 100);
      }
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setOpening(false);
    }
  }

  async function send(overridePrompt?: string, targetThread?: ChatThread) {
    const activeThread = targetThread || selected;
    if (!activeThread || status === 'generating' || activeThread.is_active === false) return;
    const raw = overridePrompt ?? message;
    const validation = validateAiMessageInput(raw);
    if (!validation.valid) {
      setError(validation.error || 'Enter a question.');
      return;
    }
    const text = raw.trim();
    setLastPrompt(text);
    setStatus('generating');
    setError(null);
    try {
      await data.chat.send(recordId(activeThread), text);
      if (!overridePrompt) setMessage('');
      await history.reload();
      setStatus('completed');
    } catch (e) {
      setStatus('failed');
      setError(asMessage(e));
    }
  }

  async function closeSelectedThread() {
    if (!selected || closing) return;
    setClosing(true);
    setError(null);
    try {
      const updated = await data.chat.close(recordId(selected));
      setSelected(updated);
      setConfirmClose(false);
      await threads.reload();
    } catch (e) {
      setError(asMessage(e));
      setConfirmClose(false);
    } finally {
      setClosing(false);
    }
  }

  async function renameSelectedThread() {
    if (!renamingThread || !newTitle.trim()) return;
    setError(null);
    try {
      const updated = await data.chat.rename(recordId(renamingThread), newTitle.trim());
      if (selected && recordId(selected) === recordId(renamingThread)) {
        setSelected(updated);
      }
      setRenamingThread(null);
      setNewTitle('');
      await threads.reload();
    } catch (e) {
      setError(asMessage(e));
    }
  }

  async function deleteConfirmedThread() {
    if (!confirmDelete) return;
    setError(null);
    try {
      await data.chat.delete(confirmDelete);
      if (selected && recordId(selected) === confirmDelete) {
        setSelected(null);
      }
      setConfirmDelete(null);
      await threads.reload();
    } catch (e) {
      setError(asMessage(e));
      setConfirmDelete(null);
    }
  }

  const isRefreshing = threads.loading || children.loading || history.loading;
  const refreshAll = async () => {
    if (selected) {
      await history.reload();
    } else {
      await Promise.allSettled([threads.reload(), children.reload(), assistantConfig.reload()]);
    }
  };

  const isThreadClosed = selected?.is_active === false;

  return (
    <KeyboardAvoidingView
      style={localStyles.keyboardRoot}
      behavior={Platform.OS === 'ios' ? 'padding' : undefined}
    >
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
        {selected ? (
          <PageHeader
            eyebrow={assistantBadge}
            title={selected.title || selected.child_name || `${assistantBadge} Chat`}
            subtitle={
              selected.child_name
                ? `Context: ${selected.child_name} · ${isThreadClosed ? 'Closed' : 'Active conversation'}`
                : `General Inquiries · ${isThreadClosed ? 'Closed' : 'Active'}`
            }
            onBack={() => {
              setSelected(null);
              setMessage('');
              setLastPrompt('');
              setStatus('idle');
              setError(null);
            }}
            rightAction={
              <View style={localStyles.headerActionsRow}>
                <Button
                  label="Rename"
                  variant="ghost"
                  size="small"
                  fullWidth={false}
                  onPress={() => {
                    setRenamingThread(selected);
                    setNewTitle(selected.title || '');
                  }}
                />
                {!isThreadClosed ? (
                  <Button
                    label="Close"
                    variant="outline"
                    size="small"
                    fullWidth={false}
                    onPress={() => setConfirmClose(true)}
                  />
                ) : (
                  <StatusBadge status="inactive" label="Closed" size="compact" />
                )}
              </View>
            }
          />
        ) : (
          <PageHeader
            eyebrow={`Role AI · ${assistantBadge}`}
            title={assistantName}
            subtitle={assistantTagline}
            rightAction={
              <Button
                label="New Conversation"
                variant="primary"
                size="small"
                leadingIcon="chat"
                fullWidth={false}
                onPress={() => void startNewGeneralThread()}
              />
            }
          />
        )}

        <NoticeBanner
          tone={isEmergencyRole ? 'warning' : 'teal'}
          title={isEmergencyRole ? 'Caregiver Guidance & Emergency Directive' : 'Clinical Decision Support Only'}
          message={safetyNotice}
        />

        {renamingThread ? (
          <Card variant="standard" style={localStyles.renameCard}>
            <Text style={localStyles.renameTitle}>Rename Conversation</Text>
            <FormField
              label="Conversation Title"
              value={newTitle}
              onChangeText={setNewTitle}
              placeholder="e.g. Speech goal review"
              maxLength={200}
            />
            <View style={localStyles.renameActions}>
              <Button
                label="Cancel"
                variant="outline"
                size="small"
                fullWidth={false}
                onPress={() => setRenamingThread(null)}
              />
              <Button
                label="Save Title"
                variant="primary"
                size="small"
                fullWidth={false}
                disabled={!newTitle.trim()}
                onPress={() => void renameSelectedThread()}
              />
            </View>
          </Card>
        ) : null}

        {selected ? (
          <View style={localStyles.threadBody}>
            <LoadState
              loading={history.loading}
              error={history.error}
              retry={() => void history.reload()}
            >
              {!history.data?.length ? (
                <View style={localStyles.welcomeContainer}>
                  <Card variant="standard" style={localStyles.welcomeCard}>
                    <View style={localStyles.welcomeHeader}>
                      <View style={localStyles.welcomeIconWrap}>
                        <Icon name="chat" size={24} color={colors.accentDeep} />
                      </View>
                      <View style={localStyles.welcomeMeta}>
                        <Text style={localStyles.welcomeGreeting}>Welcome, {userName}</Text>
                        <Text style={localStyles.welcomeSub}>
                          {selected.child_name
                            ? `Grounded clinical context active for ${selected.child_name}.`
                            : 'General role assistance and centre workflow support.'}
                        </Text>
                      </View>
                    </View>

                    <Text style={localStyles.welcomePromptIntro}>
                      Choose a starter prompt or type your question below:
                    </Text>

                    <View style={localStyles.starterPillsContainer}>
                      {starterQuestions.map((q) => (
                        <TouchableOpacity
                          key={q.id}
                          activeOpacity={0.7}
                          style={localStyles.starterPill}
                          onPress={() => {
                            setMessage(q.prompt);
                            void send(q.prompt);
                          }}
                        >
                          <Icon name="activity" size={13} color={colors.accent} />
                          <Text style={localStyles.starterPillText}>{q.label}</Text>
                        </TouchableOpacity>
                      ))}
                    </View>
                  </Card>
                </View>
              ) : (
                <View style={localStyles.messagesList}>
                  {history.data.map((item, index) => (
                    <AIMessage
                      key={recordId(item) || String(index)}
                      role={item.role}
                      senderLabel={item.role === 'user' ? 'You' : assistantName}
                      content={item.content}
                      createdAt={item.created_at}
                      model={item.model}
                      contextSources={item.context_sources}
                      notice={item.notice}
                      emergencyDetected={item.emergency_detected}
                      busy={status === 'generating'}
                      onRetry={
                        item.role === 'assistant' && !isThreadClosed && lastPrompt
                          ? () => void send(lastPrompt)
                          : undefined
                      }
                    />
                  ))}
                </View>
              )}
            </LoadState>

            <AIGenerationStatus
              status={status}
              taskLabel={assistantTitle}
              errorMessage={error}
              onRetry={lastPrompt && !isThreadClosed ? () => void send(lastPrompt) : undefined}
            />

            {!isThreadClosed ? (
              <Card variant="standard" style={localStyles.composerCard}>
                <View style={localStyles.composerTop}>
                  <Text style={localStyles.composerLabel}>Your Question</Text>
                  <VoiceDictationButton
                    currentText={message}
                    onUpdateText={setMessage}
                    onError={setError}
                    disabled={status === 'generating'}
                  />
                </View>
                <FormField
                  label=""
                  type="multiline"
                  placeholder={`Ask ${assistantName}...`}
                  value={message}
                  onChangeText={setMessage}
                  maxLength={10000}
                  hint={`${message.length}/10000 · Responses cite verified records where available.`}
                />
                <InlineError message={status !== 'failed' ? error : null} />
                <Button
                  label={status === 'generating' ? 'Generating Response…' : 'Send Message'}
                  variant="primary"
                  leadingIcon="chat"
                  loading={status === 'generating'}
                  disabled={!message.trim() || status === 'generating'}
                  onPress={() => void send()}
                />
              </Card>
            ) : (
              <NoticeBanner
                tone="info"
                title="Conversation Closed"
                message="This thread is closed for new replies. Return to conversation history to start a new chat."
              />
            )}
          </View>
        ) : (
          <View style={localStyles.directoryBody}>
            {/* Role Starter Questions Showcase */}
            <Card variant="standard" style={localStyles.starterShowcaseCard}>
              <View style={localStyles.showcaseTop}>
                <Tag tone="teal" size="compact">{assistantBadge}</Tag>
                <Text style={localStyles.showcaseTitle}>Suggested Inquiries</Text>
              </View>
              <Text style={localStyles.showcaseSub}>
                Select an inquiry to start a guided conversation:
              </Text>
              <View style={localStyles.starterPillsContainer}>
                {starterQuestions.map((q) => (
                  <TouchableOpacity
                    key={q.id}
                    activeOpacity={0.7}
                    style={localStyles.starterPill}
                    onPress={() => {
                      if (children.data?.length === 1) {
                        void openForChild(children.data[0]!, q.prompt);
                      } else {
                        void startNewGeneralThread(q.prompt);
                      }
                    }}
                  >
                    <Icon name="activity" size={13} color={colors.accent} />
                    <Text style={localStyles.starterPillText}>{q.prompt}</Text>
                  </TouchableOpacity>
                ))}
              </View>
            </Card>

            <SectionHeader title="Recent Conversations" count={threads.data?.length} />
            <LoadState
              loading={threads.loading}
              error={threads.error}
              retry={() => void threads.reload()}
            >
              {threads.data?.length ? (
                <View style={localStyles.threadList}>
                  {threads.data.map((thread) => (
                    <Card
                      key={recordId(thread)}
                      variant="interactive"
                      padding="compact"
                      onPress={() => setSelected(thread)}
                    >
                      <View style={localStyles.threadRow}>
                        <View style={localStyles.threadRowMain}>
                          <RecordRow
                            title={thread.title || thread.child_name || 'Care conversation'}
                            description={`${prettyDate(thread.created_at)} ${thread.child_name ? `· ${thread.child_name}` : '· General'}`}
                            icon="chat"
                            right={thread.is_active === false ? 'Closed' : 'Active'}
                          />
                        </View>
                        <TouchableOpacity
                          style={localStyles.deleteIconButton}
                          hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
                          onPress={() => setConfirmDelete(recordId(thread))}
                        >
                          <Icon name="x" size={16} color={colors.textSecondary} />
                        </TouchableOpacity>
                      </View>
                    </Card>
                  ))}
                </View>
              ) : (
                <EmptyState
                  title="No conversations yet"
                  detail="Start a new general conversation or choose a child below."
                  icon="chat"
                />
              )}
            </LoadState>

            <SectionHeader title="Start Conversation for Child" count={children.data?.length} />
            <LoadState
              loading={children.loading}
              error={children.error}
              retry={() => void children.reload()}
            >
              {children.data?.length ? (
                <AIContextSelector
                  childrenList={children.data}
                  selectedChildId=""
                  onSelectChild={(child) => void openForChild(child)}
                  searchQuery={childSearch}
                  onSearchChange={setChildSearch}
                />
              ) : (
                <EmptyState title="No accessible children in caseload" icon="users" />
              )}
            </LoadState>
            <InlineError message={error} />
          </View>
        )}

        {/* Close Confirmation */}
        <ConfirmationDialog
          visible={confirmClose}
          title="Close Conversation?"
          message="Closing stops further messages in this thread while preserving message history for review."
          confirmLabel="Close Chat"
          destructive
          loading={closing}
          onConfirm={() => void closeSelectedThread()}
          onCancel={() => setConfirmClose(false)}
        />

        {/* Delete Confirmation */}
        <ConfirmationDialog
          visible={Boolean(confirmDelete)}
          title="Delete Conversation?"
          message="This permanently removes this conversation thread and its message records from your account."
          confirmLabel="Delete Thread"
          destructive
          loading={false}
          onConfirm={() => void deleteConfirmedThread()}
          onCancel={() => setConfirmDelete(null)}
        />
      </Screen>
    </KeyboardAvoidingView>
  );
}

const localStyles = StyleSheet.create({
  keyboardRoot: {
    flex: 1,
  },
  headerActionsRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  threadBody: {
    gap: space.md,
  },
  messagesList: {
    gap: space.md,
  },
  renameCard: {
    gap: space.sm,
    backgroundColor: colors.surface,
    borderColor: colors.accentBorder,
    borderWidth: borders.thin,
    marginVertical: space.sm,
  },
  renameTitle: {
    ...typographyStyles.cardTitle,
    color: colors.primary,
  },
  renameActions: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.xs,
  },
  welcomeContainer: {
    paddingVertical: space.sm,
  },
  welcomeCard: {
    gap: space.md,
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accentBorder,
    borderWidth: borders.thin,
  },
  welcomeHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
  },
  welcomeIconWrap: {
    width: 44,
    height: 44,
    borderRadius: radius.badge,
    backgroundColor: colors.surface,
    alignItems: 'center',
    justifyContent: 'center',
    borderWidth: borders.thin,
    borderColor: colors.accentBorder,
  },
  welcomeMeta: {
    flex: 1,
    gap: 2,
  },
  welcomeGreeting: {
    ...typographyStyles.cardTitle,
    color: colors.primary,
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
  },
  welcomeSub: {
    ...typographyStyles.body,
    color: colors.textSecondary,
    fontSize: typography.size.small,
  },
  welcomePromptIntro: {
    ...typographyStyles.label,
    color: colors.textSecondary,
    fontSize: typography.size.tiny,
  },
  starterPillsContainer: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  starterPill: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.surface,
    borderColor: colors.accentBorder,
    borderWidth: borders.thin,
    borderRadius: radius.badge,
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    gap: space.xs,
    maxWidth: '100%',
  },
  starterPillText: {
    ...typographyStyles.body,
    color: colors.primary,
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
  },
  starterShowcaseCard: {
    gap: space.sm,
    padding: space.md,
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accentBorder,
    borderWidth: borders.thin,
  },
  showcaseTop: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  showcaseTitle: {
    ...typographyStyles.cardTitle,
    color: colors.primary,
    fontSize: typography.size.sub,
    fontWeight: typography.weight.semibold,
  },
  showcaseSub: {
    ...typographyStyles.body,
    color: colors.textSecondary,
    fontSize: typography.size.small,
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
  directoryBody: {
    gap: space.md,
  },
  threadList: {
    gap: space.sm,
  },
  threadRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
  },
  threadRowMain: {
    flex: 1,
  },
  deleteIconButton: {
    padding: space.sm,
  },
});
