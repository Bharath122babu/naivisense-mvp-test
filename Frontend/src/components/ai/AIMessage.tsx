import React, { useState } from 'react';
import { Animated, StyleSheet, Text, View } from 'react-native';
import type { AiContextSource } from '../../data/domain';
import { prettyDate } from '../../data/domain';
import { useScreenEntrance } from '../../motion/hooks';
import { borders, colors, fontFamily, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Button, Tag } from '../Ui';
import { Icon } from '../Icons';
import { AIMarkdown } from './AIMarkdown';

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
  emergencyDetected?: boolean;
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
  emergencyDetected = false,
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
        emergencyDetected && localStyles.emergencyBubble,
        animatedStyle,
      ]}
    >
      <View style={localStyles.headerRow}>
        <Tag tone={isUser ? 'teal' : emergencyDetected ? 'amber' : 'blue'} size="compact">
          {senderLabel ?? (isUser ? 'You' : 'Clinical AI')}
        </Tag>
        <View style={localStyles.metaRight}>
          {model && !isUser ? <Text style={localStyles.modelLabel}>{model}</Text> : null}
          {createdAt ? <Text style={localStyles.timestamp}>{prettyDate(createdAt)}</Text> : null}
        </View>
      </View>

      {emergencyDetected && !isUser ? (
        <View style={localStyles.emergencyBanner}>
          <Icon name="alert-triangle" size={16} color={colors.warning} />
          <Text style={localStyles.emergencyText}>
            ACUTE EMERGENCY DIRECTIVE: If your child is experiencing a seizure, breathing difficulty, or loss of consciousness, seek immediate emergency medical care (call 112 / 911).
          </Text>
        </View>
      ) : null}

      <AIMarkdown content={content} isUser={isUser} />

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
            label={copied ? 'Copied' : copyUnsupported ? 'Select text to copy' : 'Copy Response'}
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
  emergencyBubble: {
    borderColor: colors.warningBorder,
    backgroundColor: colors.warningPale,
  },
  headerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  metaRight: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  modelLabel: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontSize: typography.size.tiny,
    fontFamily: fontFamily.mono,
  },
  timestamp: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontSize: typography.size.tiny,
  },
  emergencyBanner: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.xs,
    backgroundColor: colors.warningPale,
    borderColor: colors.warningBorder,
    borderWidth: borders.thin,
    borderRadius: radius.sm,
    padding: space.sm,
  },
  emergencyText: {
    ...typographyStyles.caption,
    color: colors.warning,
    fontWeight: typography.weight.semibold,
    flex: 1,
    lineHeight: typography.lineHeight.body,
  },
  noticeBox: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: space.sm,
  },
  noticeText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontStyle: 'italic',
  },
  sourcesWrap: {
    gap: space.xs,
    paddingTop: space.xs,
    borderTopWidth: borders.thin,
    borderTopColor: colors.border,
  },
  sourcesHeading: {
    ...typographyStyles.label,
    color: colors.textSecondary,
    fontSize: typography.size.tiny,
  },
  sourcesChips: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  sourceChip: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accentBorder,
    borderWidth: borders.thin,
    borderRadius: radius.badge,
    paddingHorizontal: space.sm,
    paddingVertical: 2,
    gap: 4,
    maxWidth: 220,
  },
  sourceBadge: {
    ...typographyStyles.caption,
    color: colors.accentDeep,
    fontWeight: typography.weight.bold,
    fontSize: typography.size.tiny,
  },
  sourceTitle: {
    ...typographyStyles.caption,
    color: colors.primary,
    fontSize: typography.size.tiny,
  },
  footerActions: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingTop: space.xs,
  },
});
