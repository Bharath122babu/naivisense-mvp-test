import React from 'react';
import { StyleSheet, View } from 'react-native';
import type { Child, VideoItem } from '../../data/domain';
import { prettyDate, recordId } from '../../data/domain';
import { space } from '../../theme/tokens';
import {
  Button,
  LoadState,
  NoticeBanner,
  SectionHeader,
} from '../Ui';
import { DocumentCard, MediaEmptyState, VideoCard } from '../media';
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
          <View style={localStyles.stack}>
            {(videos ?? []).map((video) => {
              const vid = recordId(video);
              return (
                <VideoCard
                  key={vid}
                  video={video}
                  childName={child.name}
                  onPlay={() => {
                    if (vid) onOpenVideo(vid);
                  }}
                />
              );
            })}
          </View>
        ) : (
          <MediaEmptyState
            title="No observation videos uploaded"
            detail="Therapy observation clips and family improvement videos linked to this child appear here."
            icon="video"
            actionLabel={caps.canUploadVideo ? 'Upload Observation Video' : undefined}
            onAction={caps.canUploadVideo ? onUploadVideo : undefined}
          />
        )}
      </LoadState>

      {caps.canViewDocuments ? (
        <View style={localStyles.docsSection}>
          <SectionHeader title="Clinical Intake Documents" count={docs.length} />
          <NoticeBanner
            tone="info"
            title="Protected Intake Records"
            message="Intake attachments recorded at enrolment are hidden from caregiver portals."
          />
          {docs.length > 0 ? (
            <View style={localStyles.stack}>
              {docs.map((doc, idx) => {
                const parsed = formatDocEntry(doc, idx);
                return (
                  <DocumentCard
                    key={idx}
                    title={parsed.title}
                    subtitle={parsed.subtitle}
                    status="read_only"
                    statusLabel="Intake Record"
                    readOnly
                  />
                );
              })}
            </View>
          ) : (
            <MediaEmptyState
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
  stack: {
    gap: space.sm,
  },
  docsSection: {
    marginTop: space.md,
    gap: space.sm,
  },
});
