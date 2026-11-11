import { Platform } from 'react-native';

export type SpeechStatus = 'idle' | 'initializing' | 'listening' | 'processing' | 'stopped';

export interface SpeechCallbacks {
  onTranscript: (words: string, isFinal: boolean) => void;
  onError: (message: string) => void;
  onStatusChange: (status: SpeechStatus) => void;
}

class SpeechService {
  private recognition: any = null;
  private status: SpeechStatus = 'idle';
  private generation = 0;
  private isListening = false;

  isAvailable(): boolean {
    if (typeof window !== 'undefined') {
      return Boolean(
        (window as any).SpeechRecognition ||
        (window as any).webkitSpeechRecognition
      );
    }
    return false;
  }

  async start(callbacks: SpeechCallbacks): Promise<void> {
    if (this.isListening) {
      this.stop();
      return;
    }

    const currentGen = ++this.generation;
    callbacks.onStatusChange('initializing');

    if (!this.isAvailable()) {
      callbacks.onStatusChange('idle');
      callbacks.onError(
        'Speech recognition is not supported on this browser/device. You can continue typing manually.'
      );
      return;
    }

    try {
      const SpeechRecognition =
        (window as any).SpeechRecognition ||
        (window as any).webkitSpeechRecognition;

      this.recognition = new SpeechRecognition();
      this.recognition.continuous = true;
      this.recognition.interimResults = true;
      this.recognition.lang = 'en-US';

      this.recognition.onstart = () => {
        if (currentGen !== this.generation) return;
        this.status = 'listening';
        this.isListening = true;
        callbacks.onStatusChange('listening');
      };

      this.recognition.onresult = (event: any) => {
        if (currentGen !== this.generation) return;
        let interimTranscript = '';
        let finalTranscript = '';

        for (let i = event.resultIndex; i < event.results.length; ++i) {
          const item = event.results[i];
          if (item.isFinal) {
            finalTranscript += item[0].transcript;
          } else {
            interimTranscript += item[0].transcript;
          }
        }

        const transcript = finalTranscript || interimTranscript;
        if (transcript.trim()) {
          callbacks.onTranscript(transcript.trim(), Boolean(finalTranscript));
        }
      };

      this.recognition.onerror = (event: any) => {
        if (currentGen !== this.generation) return;
        this.isListening = false;
        this.status = 'idle';
        callbacks.onStatusChange('idle');

        const error = event.error || '';
        if (error === 'not-allowed' || error === 'permission-denied') {
          callbacks.onError(
            'Microphone permission was denied. Please grant microphone access in settings or keep typing.'
          );
        } else if (error === 'no-speech') {
          callbacks.onError('No speech detected. Speak clearly into the microphone or type.');
        } else if (error === 'network') {
          callbacks.onError('Network connection error during speech processing. You can continue typing.');
        } else {
          callbacks.onError(`Voice input error: ${error || 'Unknown'}. You can continue typing.`);
        }
      };

      this.recognition.onend = () => {
        if (currentGen !== this.generation) return;
        this.isListening = false;
        this.status = 'idle';
        callbacks.onStatusChange('idle');
      };

      this.recognition.start();
    } catch (e: any) {
      this.isListening = false;
      this.status = 'idle';
      callbacks.onStatusChange('idle');
      callbacks.onError(
        `Voice input could not start (${e?.message || 'Permission denied'}). You can continue typing.`
      );
    }
  }

  stop(): void {
    this.generation++;
    this.isListening = false;
    this.status = 'stopped';
    if (this.recognition) {
      try {
        this.recognition.stop();
      } catch {}
      this.recognition = null;
    }
  }

  cancel(): void {
    this.generation++;
    this.isListening = false;
    this.status = 'idle';
    if (this.recognition) {
      try {
        this.recognition.abort();
      } catch {}
      this.recognition = null;
    }
  }
}

export const speechService = new SpeechService();

/**
 * Inserts recognized speech into an input text buffer cleanly, matching Flutter's insertDictation.
 */
export function insertDictation(before: string, transcript: string): string {
  const trimmedBefore = before.trim();
  const trimmedTranscript = transcript.trim();
  if (!trimmedBefore) return trimmedTranscript;
  if (!trimmedTranscript) return trimmedBefore;
  return `${trimmedBefore} ${trimmedTranscript}`;
}
