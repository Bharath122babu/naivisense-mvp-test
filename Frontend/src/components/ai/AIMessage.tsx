import React, { useState } from 'react';
import { Animated, StyleSheet, Text, View } from 'react-native';
import type { AiContextSource } from '../../data/domain';
import { prettyDate } from '../../data/domain';
import { useScreenEntrance } from '../../motion/hooks';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Button, Tag } from '../Ui';

export interface AIMessageProps {
  role: 'user' | 'assistant' | 'system';
  content: string;
  senderLabel?: string;
  createdAt?: string;
  model?: string;
  contextSources?: readonly AiContextSource[];
  notice?: string | null;
  onRetry?: () => void;
  busy?: boolean;
}

export function AIMessage({
  role,
  content,
  senderLabel,
  createdAt,
  model,
  contextSources = [],
  notice,
  onRetry,
  busy = false,
}: AIMessageProps) {
  const [copied, setCopied] = useState(false);
  const [copyUnsupported, setCopyUnsupported] = useState(false);
  const { animatedStyle } = useScreenEntrance(true);
  const isUser = role === 'user';

  const handleCopy = async () => {
    try {
      const clip = typeof navigator !== 'undefined' ? navigator.clipboard : undefined;
      if (clip && typeof clip.writeText === 'function') {
        await clip.writeText(content);
        setCopied(true);
        setTimeout(() => setCopied(false), 1800);
      } else {
        setCopyUnsupported(true);
        setTimeout(() => setCopyUnsupported(false), 2600);
      }
    } catch {
      setCopyUnsupported(true);
      setTimeout(() => setCopyUnsupported(false), 2600);
    }
  };

  return (
    <Animated.View
      style={[
        localStyles.bubble,
        isUser ? localStyles.userBubble : localStyles.assistantBubble,
        animatedStyle,
      ]}
    >
      <View style={localStyles.headerRow}>
        <Tag tone={isUser ? 'teal' : 'blue'} size="compact">
          {senderLabel ?? (isUser ? 'You' : 'Clinical AI')}
        </Tag>
        <View style={localStyles.metaRight}>
          {model && !isUser ? <Text style={localStyles.modelLabel}>{model}</Text> : null}
          {createdAt ? <Text style={localStyles.timestamp}>{prettyDate(createdAt)}</Text> : null}
        </View>
      </View>

      <Text selectable style={[localStyles.content, isUser && localStyles.userContent]}>
        {content}
      </Text>

      {!isUser && notice ? (
        <View style={localStyles.noticeBox}>
          <Text style={localStyles.noticeText}>{notice}</Text>
        </View>
      ) : null}

      {!isUser && contextSources.length > 0 ? (
        <View style={localStyles.sourcesWrap}>
          <Text style={localStyles.sourcesHeading}>Referenced Sources</Text>
          <View style={localStyles.sourcesChips}>
            {contextSources.slice(0, 6).map((src, idx) => (
              <View key={`${src.label}-${idx}`} style={localStyles.sourceChip}>
                <Text style={localStyles.sourceBadge}>[{src.label}]</Text>
                <Text numberOfLines={1} style={localStyles.sourceTitle}>
                  {src.title}
                </Text>
              </View>
            ))}
          </View>
        </View>
      ) : null}

      {!isUser ? (
        <View style={localStyles.footerActions}>
          <Button
            label={copied ? 'Copied' : copyUnsupported ? 'Select text to copy' : 'Copy'}
            variant="ghost"
            size="small"
            leadingIcon={copied ? 'check' : 'file-text'}
            fullWidth={false}
            onPress={() => void handleCopy()}
          />
          {onRetry ? (
            <Button
              label="Regenerate"
              variant="ghost"
              size="small"
              leadingIcon="refresh"
              fullWidth={false}
              disabled={busy}
              onPress={onRetry}
            />
          ) : null}
        </View>
      ) : null}
    </Animated.View>
  );
}

const localStyles = StyleSheet.create({
  bubble: {
    borderRadius: radius.card,
    borderWidth: borders.thin,
    padding: space.md,
    gap: space.sm,
  },
  userBubble: {
    backgroundColor: colors.primaryPale,
    borderColor: colors.primaryBorder,
    marginLeft: space.xl,
  },
  assistantBubble: {
    backgroundColor: colors.surface,
    borderColor: colors.border,
    marginRight: space.md,
  },
  headerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  metaRight: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  modelLabel: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textSubtle,
  },
  timestamp: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
  },
  content: {
    ...typographyStyles.body,
    color: colors.textPrimary,
    lineHeight: typography.lineHeight.body + 1,
  },
  userContent: {
    color: colors.primaryDeep,
  },
  noticeBox: {
    backgroundColor: colors.warningPale,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.warningBorder,
    padding: space.sm,
  },
  noticeText: {
    ...typographyStyles.caption,
    color: colors.warning,
  },
  sourcesWrap: {
    paddingTop: space.xs,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
    gap: space.xs,
  },
  sourcesHeading: {
    ...typographyStyles.label,
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
  },
  sourcesChips: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  sourceChip: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    paddingHorizontal: space.sm,
    paddingVertical: 3,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceMuted,
    borderWidth: borders.thin,
    borderColor: colors.border,
    maxWidth: 220,
  },
  sourceBadge: {
    ...typographyStyles.clinicalData,
    fontSize: typography.size.tiny,
    color: colors.accentDeep,
  },
  sourceTitle: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
    flexShrink: 1,
  },
  footerActions: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    flexWrap: 'wrap',
    gap: space.xs,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
    paddingTop: space.xs,
  },
});
