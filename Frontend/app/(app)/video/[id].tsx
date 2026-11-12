import React, { useEffect, useState } from 'react';
import { Platform, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useEvent } from 'expo';
import { useVideoPlayer, VideoView } from 'expo-video';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api, sessionStorage } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import { parsePrivateVideoMetadata } from '../../../src/api/protectedVideo';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  NoticeBanner,
  Panel,
  Screen,
  styles,
} from '../../../src/components/Ui';
import { color, radius, typography } from '../../../src/theme/tokens';
import { Icon } from '../../../src/components/Icons';
import { useSafeBack } from '../../../src/navigation/back';

export default function ProtectedVideo() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { id: raw } = useLocalSearchParams<{ id: string }>();
  const { state } = useAuth();
  const videoId = typeof raw === 'string' && /^[a-f\d]{24}$/i.test(raw) ? raw : '';
  const accountId = state.user?._id ?? state.user?.id ?? '';
  const player = useVideoPlayer(null);
  const { isPlaying } = useEvent(player, 'playingChange', { isPlaying: player.playing });
  const [generation, setGeneration] = useState(0);
  const [busy, setBusy] = useState(true);
  const [ready, setReady] = useState(false);
  const [title, setTitle] = useState('Protected Observation Video');
  const [error, setError] = useState<string | null>(null);
  const [webBlobUrl, setWebBlobUrl] = useState<string | null>(null);

  useEffect(() => {
    let cancelled = false;
    let localBlobUrl: string | null = null;
    const current = () => !cancelled && api.currentUserId === accountId;
    setBusy(true);
    setReady(false);
    setError(null);

    async function load() {
      try {
        if (!videoId || !accountId) throw Error('Please sign in and select a valid video.');
        const value = await api.get<unknown>(`/videos/${videoId}`);
        if (!current()) return;
        const video = parsePrivateVideoMetadata(api.baseUrl, videoId, value);
        const saved = await sessionStorage.read();
        if (!current() || !saved || saved.userId !== accountId || !saved.accessToken) {
          throw Error('Please sign in again to view this protected video.');
        }

        if (Platform.OS === 'web') {
          const res = await fetch(video.uri, {
            headers: { Authorization: `Bearer ${saved.accessToken}` },
          });
          if (!res.ok) throw Error(`Could not stream protected media (HTTP ${res.status}).`);
          const blob = await res.blob();
          if (!current()) return;
          localBlobUrl = URL.createObjectURL(blob);
          setWebBlobUrl(localBlobUrl);
          setTitle(video.title);
          setReady(true);
          return;
        }

        await player.replaceAsync({
          uri: video.uri,
          headers: { Authorization: `Bearer ${saved.accessToken}` },
          useCaching: false,
        });
        if (!current()) {
          player.pause();
          return;
        }
        setTitle(video.title);
        setReady(true);
      } catch (e) {
        if (!cancelled) {
          setError(
            e instanceof Error && e.message.includes('protected video')
              ? e.message
              : 'Could not stream this protected video. Verify permissions and network connection, then retry.'
          );
        }
      } finally {
        if (!cancelled) setBusy(false);
      }
    }

    void load();
    return () => {
      cancelled = true;
      player.pause();
      if (localBlobUrl && typeof URL !== 'undefined') {
        URL.revokeObjectURL(localBlobUrl);
      }
    };
  }, [videoId, accountId, generation, player]);

  if (!videoId) {
    return (
      <Screen>
        <AppHeader title="Video Playback" onBack={goBack} />
        <Heading title="Video Not Found" />
        <Empty title="Invalid Identifier" detail="The specified recording identifier is malformed." />
      </Screen>
    );
  }

  return (
    <Screen>
      <AppHeader
        title="Protected Media Player"
        subtitle="Confidential Observation Recording"
        onBack={() => {
          player.pause();
          goBack();
        }}
      />

      <Heading
        eyebrow="Clinical Video Player"
        title={title}
        description="Streamed in real-time using authenticated bearer tokens. No video frames are cached on the local file system."
      />

      <NoticeBanner
        tone="teal"
        title="Zero-Cache Clinical Stream"
        message="Observation media is ephemeral and monitored by audit logs. Screen capture and redistribution violate clinical consent agreements."
      />

      {busy && (
        <Panel style={{ padding: 18, alignItems: 'center' }}>
          <Text style={styles.body}>Initiating authenticated media stream…</Text>
        </Panel>
      )}

      <InlineError message={error} />

      {ready && !error && Platform.OS === 'web' && webBlobUrl ? (
        <View style={localStyles.playerContainer}>
          <video
            controls
            autoPlay
            src={webBlobUrl}
            style={{
              width: '100%',
              aspectRatio: '16/9',
              backgroundColor: '#0F172A',
              borderRadius: 16,
            }}
          />
        </View>
      ) : null}

      {ready && !error && Platform.OS !== 'web' && (
        <View style={localStyles.playerContainer}>
          <VideoView
            player={player}
            style={localStyles.videoView}
            nativeControls
            fullscreenOptions={{ enable: true }}
            contentFit="contain"
            allowsPictureInPicture={false}
          />
          <View style={localStyles.controlsRow}>
            <Action
              label={isPlaying ? 'Pause Video Stream' : 'Resume Playback'}
              onPress={() => (isPlaying ? player.pause() : player.play())}
            />
          </View>
        </View>
      )}

      <Action
        secondary
        label="Reload Stream & Renew Access Token"
        onPress={() => {
          player.pause();
          setGeneration((i) => i + 1);
        }}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  playerContainer: {
    marginVertical: 12,
    gap: 12,
  },
  videoView: {
    width: '100%',
    aspectRatio: 16 / 9,
    backgroundColor: '#0F172A',
    borderRadius: radius.lg,
    overflow: 'hidden',
  },
  controlsRow: {
    marginTop: 4,
  },
});
