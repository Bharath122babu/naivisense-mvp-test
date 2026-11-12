import React, { useEffect, useRef, useState } from 'react';
import { Animated, Pressable, StyleSheet, Text, View } from 'react-native';
import { insertDictation, speechService, type SpeechStatus } from '../services/SpeechService';
import { useReducedMotion } from '../theme/ThemeProvider';
import { borders, colors, layout, radius, space, typography, typographyStyles } from '../theme/tokens';
import { Icon } from './Icons';

interface VoiceDictationButtonProps {
  currentText: string;
  onUpdateText: (newText: string) => void;
  onError?: (message: string) => void;
  disabled?: boolean;
}

export function VoiceDictationButton({
  currentText,
  onUpdateText,
  onError,
  disabled = false,
}: VoiceDictationButtonProps) {
  const [status, setStatus] = useState<SpeechStatus>('idle');
  const [localError, setLocalError] = useState<string | null>(null);
  const pulse = useRef(new Animated.Value(1)).current;
  const loopRef = useRef<Animated.CompositeAnimation | null>(null);
  const prefersReducedMotion = useReducedMotion();

  const isListening = status === 'listening';

  useEffect(() => {
    loopRef.current?.stop();
    loopRef.current = null;

    if (isListening && !prefersReducedMotion) {
      const loop = Animated.loop(
        Animated.sequence([
          Animated.timing(pulse, {
            toValue: 1.12,
            duration: 600,
            useNativeDriver: true,
          }),
          Animated.timing(pulse, {
            toValue: 1,
            duration: 600,
            useNativeDriver: true,
          }),
        ])
      );
      loopRef.current = loop;
      loop.start();
    } else {
      pulse.stopAnimation();
      pulse.setValue(1);
    }

    return () => {
      loopRef.current?.stop();
      loopRef.current = null;
      pulse.stopAnimation();
    };
  }, [isListening, prefersReducedMotion, pulse]);

  useEffect(() => {
    return () => {
      speechService.cancel();
    };
  }, []);

  const toggleListening = async () => {
    if (disabled) return;
    setLocalError(null);

    if (isListening) {
      speechService.stop();
      setStatus('idle');
      return;
    }

    await speechService.start({
      onTranscript: (words) => {
        const merged = insertDictation(currentText, words);
        onUpdateText(merged);
      },
      onError: (errMsg) => {
        setStatus('idle');
        if (onError) {
          onError(errMsg);
        } else {
          setLocalError(errMsg);
        }
      },
      onStatusChange: (newStatus) => {
        setStatus(newStatus);
      },
    });
  };

  return (
    <View style={localStyles.wrapper}>
      <View style={localStyles.container}>
        {isListening ? (
          <View style={localStyles.listeningBadge}>
            <View style={localStyles.recordingDot} />
            <Text style={localStyles.listeningText}>Listening…</Text>
          </View>
        ) : null}

        <Animated.View style={{ transform: [{ scale: pulse }] }}>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={
              isListening ? 'Stop voice dictation' : 'Start speech-to-text dictation'
            }
            disabled={disabled}
            onPress={() => void toggleListening()}
            style={[
              localStyles.micButton,
              isListening && localStyles.micButtonListening,
              disabled && localStyles.micButtonDisabled,
            ]}
          >
            <Icon
              name="activity"
              size={16}
              color={isListening ? colors.primaryForeground : colors.primary}
            />
          </Pressable>
        </Animated.View>
      </View>

      {localError ? <Text style={localStyles.errorText}>{localError}</Text> : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  wrapper: {
    alignItems: 'flex-end',
    gap: space.xxs,
  },
  container: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  listeningBadge: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.errorPale,
    borderWidth: borders.thin,
    borderColor: colors.errorBorder,
    paddingHorizontal: space.sm,
    paddingVertical: space.xxs,
    borderRadius: radius.full,
    gap: space.xs,
  },
  recordingDot: {
    width: 7,
    height: 7,
    borderRadius: radius.full,
    backgroundColor: colors.error,
  },
  listeningText: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
    color: colors.error,
  },
  micButton: {
    width: layout.minTouchTarget - 8,
    height: layout.minTouchTarget - 8,
    borderRadius: radius.full,
    backgroundColor: colors.primaryPale,
    borderWidth: borders.thin,
    borderColor: colors.primaryBorder,
    justifyContent: 'center',
    alignItems: 'center',
  },
  micButtonListening: {
    backgroundColor: colors.error,
    borderColor: colors.error,
  },
  micButtonDisabled: {
    opacity: 0.45,
  },
  errorText: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.error,
  },
});
