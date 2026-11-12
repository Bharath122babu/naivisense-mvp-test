import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import type { Child, VideoItem } from '../../data/domain';
import { prettyDate, recordId } from '../../data/domain';
import { borders, colors, space, typography, typographyStyles } from '../../theme/tokens';
import {
  Button,
  Card,
  EmptyState,
  LoadState,
  NoticeBanner,
  SectionHeader,
  Tag,
} from '../Ui';
import type { ChildProfileCapabilities } from './helpers';

export interface ChildMediaTabProps {
  child: Child;
  caps: ChildProfileCapabilities;
  videos?: VideoItem[] | null;
  loading?: boolean;
  error?: string | null;
  onRetry: () => void;
  onOpenVideo: (videoId: string) => void;
  onUploadVideo: () => void;
}

function formatDocEntry(doc: unknown, index: number): { title: string; subtitle?: string } {
  if (typeof doc === 'string') {
    const clean = doc.trim();
    const parts = clean.split('/');
    return { title: parts[parts.length - 1] || `Document #${index + 1}` };
  }
  if (doc && typeof doc === 'object' && !Array.isArray(doc)) {
    const obj = doc as Record<string, unknown>;
    const title = String(obj.title || obj.name || obj.type || `Clinical Document #${index + 1}`);
    const subtitleParts = [
      typeof obj.category === 'string' ? obj.category : undefined,
      typeof obj.uploaded_at === 'string' ? prettyDate(obj.uploaded_at) : undefined,
    ].filter(Boolean);
    return { title, subtitle: subtitleParts.join(' · ') || undefined };
  }
  return { title: `Clinical Document #${index + 1}` };
}

/**
 * Child Observation Videos & Role-Protected Intake Documents workspace.
 * Enforces visibility tags cleanly and restricts intake document inspection from parents.
 */
export function ChildMediaTab({
  child,
  caps,
  videos,
  loading = false,
  error = null,
  onRetry,
  onOpenVideo,
  onUploadVideo,
}: ChildMediaTabProps) {
  const docs = Array.isArray(child.documents) ? child.documents : [];

  return (
    <View style={localStyles.container}>
      <SectionHeader title="Observation Videos" count={videos?.length} />

      {caps.canUploadVideo ? (
        <View style={localStyles.toolbar}>
          <Button
            label="Upload Observation Video"
            variant="primary"
            size="small"
            leadingIcon="video"
            fullWidth={false}
            onPress={onUploadVideo}
          />
        </View>
      ) : null}

      <LoadState loading={loading && !(videos ?? []).length} error={error} retry={onRetry}>
        {(videos ?? []).length > 0 ? (
          (videos ?? []).map((video) => {
            const vid = recordId(video);
            const isParentVisible = video.visibility === 'parent_visible';
            return (
              <Card
                key={vid}
                variant="interactive"
                leadingIcon="video"
                title={video.title}
                subtitle={
                  [
                    video.category.replace(/_/g, ' '),
                    video.created_at ? prettyDate(video.created_at) : undefined,
                  ]
                    .filter(Boolean)
                    .join(' · ')
                }
                trailing={
                  <Tag tone={isParentVisible ? 'teal' : 'neutral'} size="compact">
                    {isParentVisible ? 'Parent Visible' : 'Internal Team'}
                  </Tag>
                }
                onPress={() => {
                  if (vid) onOpenVideo(vid);
                }}
              >
                {video.description ? (
                  <Text style={localStyles.videoDesc}>{video.description}</Text>
                ) : null}
              </Card>
            );
          })
        ) : (
          <EmptyState
            title="No observation videos uploaded"
            detail="Therapy observation clips and family improvement videos linked to this child appear here."
            icon="video"
          />
        )}
      </LoadState>

      {caps.canViewDocuments ? (
        <View style={localStyles.docsSection}>
          <SectionHeader title="Clinical Intake Documents" count={docs.length} />
          <NoticeBanner
            tone="info"
            title="Protected Intake Records"
            message="Intake files are read-only metadata attached at enrolment and hidden from parent portals."
          />
          {docs.length > 0 ? (
            <Card variant="standard">
              {docs.map((doc, idx) => {
                const parsed = formatDocEntry(doc, idx);
                return (
                  <View
                    key={idx}
                    style={[
                      localStyles.docRow,
                      idx === docs.length - 1 && localStyles.docRowLast,
                    ]}
                  >
                    <Text style={localStyles.docTitle}>{parsed.title}</Text>
                    {parsed.subtitle ? (
                      <Text style={localStyles.docSub}>{parsed.subtitle}</Text>
                    ) : null}
                  </View>
                );
              })}
            </Card>
          ) : (
            <EmptyState
              title="No intake documents attached"
              detail="Diagnostic reports or signed intake attachments uploaded during child enrolment appear here."
              icon="file-text"
            />
          )}
        </View>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    gap: space.md,
  },
  toolbar: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  videoDesc: {
    ...typographyStyles.bodySecondary,
  },
  docsSection: {
    marginTop: space.md,
    gap: space.sm,
  },
  docRow: {
    paddingVertical: space.sm,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  docRowLast: {
    borderBottomWidth: borders.none,
    paddingBottom: space.none,
  },
  docTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.body,
  },
  docSub: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
});
