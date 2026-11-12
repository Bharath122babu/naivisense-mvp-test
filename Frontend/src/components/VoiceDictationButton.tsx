import React, { useEffect, useState } from 'react';
import {
  Alert,
  Animated,
  Pressable,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { insertDictation, speechService, type SpeechStatus } from '../services/SpeechService';
import { color, round, space, typography } from '../theme/tokens';
import { Icon } from './Icons';

interface VoiceDictationButtonProps {
  currentText: string;
  onUpdateText: (newText: string) => void;
  disabled?: boolean;
}

export function VoiceDictationButton({
  currentText,
  onUpdateText,
  disabled = false,
}: VoiceDictationButtonProps) {
  const [status, setStatus] = useState<SpeechStatus>('idle');
  const [pulse] = useState(() => new Animated.Value(1));

  const isListening = status === 'listening';

  useEffect(() => {
    if (isListening) {
      Animated.loop(
        Animated.sequence([
          Animated.timing(pulse, {
            toValue: 1.25,
            duration: 600,
            useNativeDriver: true,
          }),
          Animated.timing(pulse, {
            toValue: 1,
            duration: 600,
            useNativeDriver: true,
          }),
        ])
      ).start();
    } else {
      pulse.setValue(1);
    }
  }, [isListening, pulse]);

  useEffect(() => {
    return () => {
      speechService.cancel();
    };
  }, []);

  const toggleListening = async () => {
    if (disabled) return;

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
        Alert.alert('Voice Input', errMsg);
      },
      onStatusChange: (newStatus) => {
        setStatus(newStatus);
      },
    });
  };

  return (
    <View style={styles.container}>
      {isListening && (
        <View style={styles.listeningBadge}>
          <View style={styles.recordingDot} />
          <Text style={styles.listeningText}>Listening...</Text>
        </View>
      )}

      <Animated.View style={{ transform: [{ scale: pulse }] }}>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={isListening ? 'Stop voice dictation' : 'Start speech-to-text dictation'}
          disabled={disabled}
          onPress={() => void toggleListening()}
          style={[
            styles.micButton,
            isListening && styles.micButtonListening,
            disabled && styles.micButtonDisabled,
          ]}
        >
          <Icon
            name="activity"
            size={16}
            color={isListening ? color.inkInverse : color.primary}
          />
        </Pressable>
      </Animated.View>
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  listeningBadge: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
    backgroundColor: color.dangerPale,
    paddingHorizontal: 8,
    paddingVertical: 4,
    borderRadius: round.full,
    borderWidth: 1,
    borderColor: color.danger,
  },
  recordingDot: {
    width: 6,
    height: 6,
    borderRadius: round.full,
    backgroundColor: color.danger,
  },
  listeningText: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.bold,
    color: color.danger,
  },
  micButton: {
    width: 36,
    height: 36,
    borderRadius: round.full,
    backgroundColor: color.primaryPale,
    borderWidth: 1,
    borderColor: color.primaryBorder,
    alignItems: 'center',
    justifyContent: 'center',
  },
  micButtonListening: {
    backgroundColor: color.danger,
    borderColor: color.danger,
  },
  micButtonDisabled: {
    opacity: 0.5,
  },
});
