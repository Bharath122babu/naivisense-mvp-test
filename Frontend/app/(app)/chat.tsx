import React, { useState } from 'react';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { data } from '../../src/data/repositories';
import type { ChatMessage, ChatThread, Child } from '../../src/data/domain';
import { recordId, prettyDate } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { asMessage } from '../../src/api/client';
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
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { VoiceDictationButton } from '../../src/components/VoiceDictationButton';
import { color, round, space, typography } from '../../src/theme/tokens';

export default function Chat() {
  const router = useRouter();
  const threads = useRemote(() => data.chat.threads(), []);
  const children = useRemote(() => data.children.list(), []);
  const [selected, setSelected] = useState<ChatThread | null>(null);
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const history = useRemote<ChatMessage[]>(
    () => (selected ? data.chat.messages(selected._id) : Promise.resolve([])),
    [selected?._id]
  );

  async function open(child: Child) {
    setError(null);
    setBusy(true);
    try {
      const thread = await data.chat.open(child._id, child.name);
      setSelected(thread);
      await threads.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function send() {
    const text = message.trim();
    if (!selected || !text || text.length > 10000) return;
    setBusy(true);
    setError(null);
    try {
      await data.chat.send(selected._id, text);
      setMessage('');
      await history.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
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

  return (
    <Screen
      refreshControl={
        <RefreshControl refreshing={isRefreshing} onRefresh={() => void refreshAll()} tintColor={color.primary} />
      }
    >
      {selected ? (
        <AppHeader
          title={selected.title || selected.child_name || 'Care Conversation'}
          subtitle="Clinical AI Assistant"
          onBack={() => {
            setSelected(null);
            setMessage('');
            setError(null);
          }}
        />
      ) : (
        <Heading
          eyebrow="Clinical Intelligence"
          title="Care Assistant"
          description="Ask questions about your child's home routines, dietary suggestions, and developmental milestones."
        />
      )}

      {/* Clinical Disclaimer Banner */}
      <NoticeBanner
        tone="teal"
        title="Clinical AI Guidance"
        message="AI-assisted guidance is informational and supplementary. Always consult your centre's licensed specialists for formal medical decisions."
      />

      {selected ? (
        <>
          <LoadState loading={history.loading} error={history.error} retry={() => void history.reload()}>
            {!history.data?.length ? (
              <Empty
                title="No messages in this conversation yet"
                detail="Ask any question about your child's daily therapy activities, behavioral support, or nutrition."
                icon="chat"
              />
            ) : null}

            {history.data?.map((item, index) => {
              const isUser = item.role === 'user';
              return (
                <View
                  key={recordId(item) || String(index)}
                  style={[styles.messageBubble, isUser ? styles.userBubble : styles.assistantBubble]}
                >
                  <View style={styles.bubbleHeader}>
                    <Tag tone={isUser ? 'teal' : 'blue'} size="compact">
                      {isUser ? 'You' : 'Clinical AI'}
                    </Tag>
                    {item.created_at ? (
                      <Text style={styles.bubbleTimestamp}>{prettyDate(item.created_at)}</Text>
                    ) : null}
                  </View>
                  <Text style={[styles.bubbleText, isUser && styles.userBubbleText]}>
                    {item.content}
                  </Text>
                </View>
              );
            })}
          </LoadState>

          {/* Composer */}
          <Panel style={styles.composerPanel}>
            <View style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginBottom: 4 }}>
              <Text style={{ fontSize: typography.size.small, fontWeight: typography.weight.semibold, color: color.inkSecondary }}>
                Your Question
              </Text>
              <VoiceDictationButton
                currentText={message}
                onUpdateText={setMessage}
                disabled={busy}
              />
            </View>
            <Input
              label=""
              placeholder="Type or dictate your question for the clinical AI assistant..."
              value={message}
              onChange={setMessage}
              multiline
              hint="Questions are securely processed by your centre's configured clinical model."
            />
            <InlineError message={error} />
            <Action
              label="Send message"
              busy={busy}
              icon="chat"
              disabled={!message.trim() || message.length > 10000}
              onPress={() => void send()}
            />
          </Panel>
        </>
      ) : (
        <>
          <SectionHeading count={threads.data?.length}>Recent Conversations</SectionHeading>
          <LoadState loading={threads.loading} error={threads.error} retry={() => void threads.reload()}>
            {threads.data?.length ? (
              threads.data.map((thread) => (
                <Panel key={thread._id} style={{ paddingVertical: space.sm }}>
                  <RecordRow
                    title={thread.title || thread.child_name || 'Care conversation'}
                    description={prettyDate(thread.created_at)}
                    icon="chat"
                    onPress={() => setSelected(thread)}
                  />
                </Panel>
              ))
            ) : (
              <Empty
                title="No conversations yet"
                detail="Select a child below to begin a new clinical conversation."
                icon="chat"
              />
            )}
          </LoadState>

          <SectionHeading count={children.data?.length}>Start for a Child</SectionHeading>
          <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
            {children.data?.length ? (
              children.data.map((child) => (
                <Panel key={child._id} style={{ paddingVertical: space.sm }}>
                  <RecordRow
                    title={child.name}
                    description="Open a dedicated clinical assistant thread"
                    icon="users"
                    onPress={() => void open(child)}
                  />
                </Panel>
              ))
            ) : (
              <Empty title="No children available" icon="users" />
            )}
          </LoadState>
          <InlineError message={error} />
        </>
      )}
    </Screen>
  );
}

const styles = StyleSheet.create({
  messageBubble: {
    padding: space.md,
    borderRadius: round.lg,
    borderWidth: 1,
    marginBottom: space.md,
  },
  userBubble: {
    backgroundColor: color.primaryPale,
    borderColor: color.primaryBorder,
    marginLeft: space.lg,
  },
  assistantBubble: {
    backgroundColor: color.surface,
    borderColor: color.border,
    marginRight: space.lg,
  },
  bubbleHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xs,
  },
  bubbleTimestamp: {
    fontSize: typography.size.tiny,
    color: color.inkMuted,
  },
  bubbleText: {
    fontSize: typography.size.body,
    color: color.ink,
    lineHeight: 22,
    marginTop: space.xs,
  },
  userBubbleText: {
    color: color.primaryDeep,
  },
  composerPanel: {
    marginTop: space.sm,
  },
});
