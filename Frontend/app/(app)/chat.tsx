import React, { useState } from 'react';
import { KeyboardAvoidingView, Platform, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { data } from '../../src/data/repositories';
import type { ChatMessage, ChatThread, Child } from '../../src/data/domain';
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
} from '../../src/components/Ui';
import {
  AIContextSelector,
  AIGenerationStatus,
  AIMessage,
  CLINICAL_AI_NOTICE,
  validateAiMessageInput,
  type AIGenerationStatusState,
} from '../../src/components/ai';
import { VoiceDictationButton } from '../../src/components/VoiceDictationButton';
import { colors, space, typographyStyles } from '../../src/theme/tokens';

export default function Chat() {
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
  const [error, setError] = useState<string | null>(null);

  const history = useRemote<ChatMessage[]>(
    () => (selected ? data.chat.messages(recordId(selected)) : Promise.resolve([])),
    [selected?._id]
  );

  async function openForChild(child: Child) {
    if (opening) return;
    setError(null);
    setOpening(true);
    try {
      const thread = await data.chat.open(recordId(child), child.name);
      setSelected(thread);
      setStatus('idle');
      setLastPrompt('');
      await threads.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setOpening(false);
    }
  }

  async function send(overridePrompt?: string) {
    if (!selected || status === 'generating' || selected.is_active === false) return;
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
      await data.chat.send(recordId(selected), text);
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

  const isRefreshing = threads.loading || children.loading || history.loading;
  const refreshAll = async () => {
    if (selected) {
      await history.reload();
    } else {
      await Promise.allSettled([threads.reload(), children.reload()]);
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
            title={selected.title || selected.child_name || 'Care Conversation'}
            subtitle={isThreadClosed ? 'Closed Conversation' : 'Persistent Care Assistant'}
            onBack={() => {
              setSelected(null);
              setMessage('');
              setLastPrompt('');
              setStatus('idle');
              setError(null);
            }}
            rightAction={
              !isThreadClosed ? (
                <Button
                  label="Close Chat"
                  variant="outline"
                  size="small"
                  fullWidth={false}
                  onPress={() => setConfirmClose(true)}
                />
              ) : (
                <StatusBadge status="inactive" label="Closed" size="compact" />
              )
            }
          />
        ) : (
          <PageHeader
            eyebrow="Family & Care Intelligence"
            title="Care Assistant"
            subtitle="Ask grounded questions about daily routines, nutrition guidance, and published reviews."
          />
        )}

        <NoticeBanner
          tone="teal"
          title={CLINICAL_AI_NOTICE.title}
          message="Guidance explains your child's published plans and never exposes private clinician notes or substitutes formal care decisions."
        />

        {selected ? (
          <View style={localStyles.threadBody}>
            <LoadState
              loading={history.loading}
              error={history.error}
              retry={() => void history.reload()}
            >
              {!history.data?.length ? (
                <EmptyState
                  title="No messages in this conversation yet"
                  detail="Ask a question about daily therapy home plans, sensory routines, or nutrition schedules."
                  icon="chat"
                />
              ) : (
                <View style={localStyles.messagesList}>
                  {history.data.map((item, index) => (
                    <AIMessage
                      key={recordId(item) || String(index)}
                      role={item.role}
                      senderLabel={item.role === 'user' ? 'You' : 'NaiviSense AI'}
                      content={item.content}
                      createdAt={item.created_at}
                      model={item.model}
                      contextSources={item.context_sources}
                      notice={item.notice}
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
              taskLabel="care guidance"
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
                  placeholder="Type or dictate a question for the care assistant..."
                  value={message}
                  onChangeText={setMessage}
                  maxLength={10000}
                  hint={`${message.length}/10000 · Responses cite verified record labels where available.`}
                />
                <InlineError message={status !== 'failed' ? error : null} />
                <Button
                  label={status === 'generating' ? 'Sending Question…' : 'Send Message'}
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
                message="This thread has been closed. Return to the conversation directory to start a fresh thread if needed."
              />
            )}
          </View>
        ) : (
          <View style={localStyles.directoryBody}>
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
                      <RecordRow
                        title={thread.title || thread.child_name || 'Care conversation'}
                        description={prettyDate(thread.created_at)}
                        icon="chat"
                        right={thread.is_active === false ? 'Closed' : 'Active'}
                      />
                    </Card>
                  ))}
                </View>
              ) : (
                <EmptyState
                  title="No conversations yet"
                  detail="Choose a child below to open a care assistant thread."
                  icon="chat"
                />
              )}
            </LoadState>

            <SectionHeader title="Start Thread for Child" count={children.data?.length} />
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
                <EmptyState title="No children available" icon="users" />
              )}
            </LoadState>
            <InlineError message={error} />
          </View>
        )}

        <ConfirmationDialog
          visible={confirmClose}
          title="Close Care Conversation?"
          message="Closing stops further messages in this thread while keeping previous answers readable."
          confirmLabel="Close Chat"
          destructive
          loading={closing}
          onConfirm={() => void closeSelectedThread()}
          onCancel={() => setConfirmClose(false)}
        />
      </Screen>
    </KeyboardAvoidingView>
  );
}

const localStyles = StyleSheet.create({
  keyboardRoot: {
    flex: 1,
  },
  threadBody: {
    gap: space.md,
  },
  messagesList: {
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
  directoryBody: {
    gap: space.md,
  },
  threadList: {
    gap: space.sm,
  },
});
