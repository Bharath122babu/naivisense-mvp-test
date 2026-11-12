import React, { useEffect, useState } from 'react';
import { Platform, StyleSheet, View } from 'react-native';
import { useLocalSearchParams } from 'expo-router';
import { useEvent } from 'expo';
import { useVideoPlayer, VideoView } from 'expo-video';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api, sessionStorage } from '../../../src/api/session';
import { parsePrivateVideoMetadata } from '../../../src/api/protectedVideo';
import { isValidObjectId } from '../../../src/components/child/helpers';
import {
  Button,
  EmptyState,
  NoticeBanner,
  PageHeader,
  Screen,
} from '../../../src/components/Ui';
import { VideoPlayerContainer, redactMediaSecrets } from '../../../src/components/media';
import { colors, radius } from '../../../src/theme/tokens';
import { useSafeBack } from '../../../src/navigation/back';

export default function ProtectedVideo() {
  const goBack = useSafeBack();
  const { id: raw } = useLocalSearchParams<{ id: string }>();
  const { state } = useAuth();
  const videoId = typeof raw === 'string' && isValidObjectId(raw) ? raw : '';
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
          const rawMsg =
            e instanceof Error && e.message.includes('protected')
              ? e.message
              : 'Could not stream this protected video. Verify permissions and network connection, then retry.';
          setError(redactMediaSecrets(rawMsg));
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
        <PageHeader title="Video Playback" onBack={goBack} />
        <EmptyState
          title="Invalid Video Identifier"
          detail="The requested clinical recording identifier is malformed."
          icon="video"
        />
      </Screen>
    );
  }

  return (
    <Screen>
      <PageHeader
        eyebrow="Protected Media Player"
        title={title}
        subtitle="Zero-Cache Confidential Stream"
        onBack={() => {
          player.pause();
          goBack();
        }}
      />

      <NoticeBanner
        tone="teal"
        title="Zero-Cache Clinical Stream"
        message="Streamed with authenticated bearer verification. Observation frames are never persisted locally and access is audited."
      />

      <VideoPlayerContainer
        loading={busy}
        error={error}
        ready={ready}
        onRetry={() => {
          player.pause();
          setGeneration((i) => i + 1);
        }}
      >
        {Platform.OS === 'web' && webBlobUrl ? (
          <video
            controls
            autoPlay
            src={webBlobUrl}
            style={{
              width: '100%',
              aspectRatio: '16/9',
              backgroundColor: colors.primaryDeep,
            }}
          />
        ) : Platform.OS !== 'web' ? (
          <VideoView
            player={player}
            style={localStyles.videoView}
            nativeControls
            fullscreenOptions={{ enable: true }}
            contentFit="contain"
            allowsPictureInPicture={false}
          />
        ) : null}
      </VideoPlayerContainer>

      {ready && !error && Platform.OS !== 'web' ? (
        <View style={localStyles.controlsRow}>
          <Button
            label={isPlaying ? 'Pause Stream' : 'Resume Playback'}
            variant="primary"
            leadingIcon="video"
            onPress={() => (isPlaying ? player.pause() : player.play())}
          />
        </View>
      ) : null}

      <Button
        label="Reload Stream & Renew Token"
        variant="secondary"
        leadingIcon="refresh"
        onPress={() => {
          player.pause();
          setGeneration((i) => i + 1);
        }}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  videoView: {
    width: '100%',
    aspectRatio: 16 / 9,
    backgroundColor: colors.primaryDeep,
    borderRadius: radius.lg,
    overflow: 'hidden',
  },
  controlsRow: {
    marginTop: 4,
  },
});
