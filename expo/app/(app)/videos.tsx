import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { api } from '../../src/api/session';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';
import { Icon } from '../../src/components/Icons';

export default function ClinicalVideos() {
  const router = useRouter();
  const { childId: raw } = useLocalSearchParams<{ childId?: string }>();
  const childId = typeof raw === 'string' && /^[a-f\d]{24}$/i.test(raw) ? raw : '';
  const videos = useRemote<Record<string, unknown>[]>(
    () => api.get('/videos', childId ? { childId } : undefined),
    [childId]
  );

  return (
    <Screen>
      <AppHeader
        title="Clinical Recordings"
        subtitle="Confidential Observation Media"
        onBack={() => router.back()}
      />

      <Heading
        eyebrow="Therapy Media"
        title="Session Observation Recordings"
        description="Encrypted clinical recordings approved for your access. Playback uses temporary bearer authorizations with zero offline caching."
      />

      <NoticeBanner
        tone="teal"
        title="Protected Healthcare Media"
        message="Recordings contain sensitive pediatric observations. Capturing screens, re-streaming, or downloading is strictly prohibited by clinical policy."
      />

      <SectionHeading count={videos.data?.length}>Accessible Recordings</SectionHeading>

      <LoadState loading={videos.loading} error={videos.error} retry={() => void videos.reload()}>
        {videos.data?.length ? (
          <View style={{ gap: 8 }}>
            {videos.data.map((video, i) => {
              const id = recordId(video);
              const title = String(video.title ?? 'Therapy Observation Recording');
              const category = String(video.category ?? 'Clinical Video');
              return (
                <Panel key={id || i} style={localStyles.videoCard}>
                  <RecordRow
                    title={title}
                    description={`Category: ${category} · ID: ${id ? id.slice(-6) : '—'}`}
                    right="Stream Video"
                    onPress={() => {
                      if (/^[a-f\d]{24}$/i.test(id)) {
                        router.push({ pathname: '/(app)/video/[id]', params: { id } });
                      }
                    }}
                  />
                </Panel>
              );
            })}
          </View>
        ) : (
          <Empty
            title="No Video Recordings"
            detail="There are no observation recordings authorized for your account in this category."
          />
        )}
      </LoadState>

      <Action label="Refresh Video Directory" secondary onPress={() => void videos.reload()} />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  videoCard: {
    padding: 12,
  },
});
