import React, { useState } from 'react';
import { Alert, Platform, Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { api, sessionStorage } from '../../src/api/session';
import { data } from '../../src/data/repositories';
import type { VideoItem, Child } from '../../src/data/domain';
import { prettyDate, recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { asMessage } from '../../src/api/client';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  Input,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
  type Tone,
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { color, round, space, typography } from '../../src/theme/tokens';

const MAX_VIDEO_BYTES = 150 * 1024 * 1024; // 150 MB

export default function ClinicalVideos() {
  const router = useRouter();
  const { state } = useAuth();
  const user = state.user!;
  const role = user.role;
  const params = useLocalSearchParams<{ childId?: string }>();
  const initialChildId = typeof params.childId === 'string' && /^[a-f\d]{24}$/i.test(params.childId) ? params.childId : '';

  const [activeCategory, setActiveCategory] = useState<string>('all');
  const [selectedChildId, setSelectedChildId] = useState<string>(initialChildId);
  const [showUploadModal, setShowUploadModal] = useState(false);

  // Upload Form State
  const defaultCategory =
    role === 'clinical_psychologist'
      ? 'clinical_observation'
      : role === 'parent'
      ? 'improvement'
      : 'session';
  const [uploadTitle, setUploadTitle] = useState('');
  const [uploadCategory, setUploadCategory] = useState(defaultCategory);
  const [uploadDescription, setUploadDescription] = useState('');
  const [uploadChildId, setUploadChildId] = useState(initialChildId);
  const [uploadVisibility, setUploadVisibility] = useState<'internal' | 'parent_visible'>(
    role === 'parent' ? 'parent_visible' : 'internal'
  );
  const [selectedFile, setSelectedFile] = useState<{
    name: string;
    size: number;
    fileObj?: File | Blob;
    uri?: string;
  } | null>(null);

  // Upload Progress & State
  const [uploading, setUploading] = useState(false);
  const [uploadProgress, setUploadProgress] = useState(0);
  const [uploadError, setCreateError] = useState<string | null>(null);
  const [activeXhr, setActiveXhr] = useState<XMLHttpRequest | null>(null);

  const children = useRemote<Child[]>(() => data.children.list(), []);
  const videos = useRemote<VideoItem[]>(
    () =>
      data.videos.list(
        selectedChildId || undefined,
        activeCategory === 'all' ? undefined : activeCategory
      ),
    [selectedChildId, activeCategory]
  );

  const canUpload =
    role === 'clinical_psychologist' ||
    role === 'parent' ||
    role === 'therapist' ||
    role === 'lead_therapist' ||
    role === 'center_head';

  const childMap = React.useMemo(() => {
    const map = new Map<string, string>();
    for (const c of children.data ?? []) {
      map.set(recordId(c), c.name);
    }
    return map;
  }, [children.data]);

  // Pick Video File
  const pickVideo = () => {
    setCreateError(null);
    if (Platform.OS === 'web' && typeof document !== 'undefined') {
      const input = document.createElement('input');
      input.type = 'file';
      input.accept = 'video/mp4,video/quicktime,video/webm,video/x-msvideo';
      input.onchange = (e: Event) => {
        const target = e.target as HTMLInputElement;
        if (target.files && target.files.length > 0) {
          const file = target.files[0];
          if (!file) return;
          if (file.size > MAX_VIDEO_BYTES) {
            setCreateError('Video must be at most 150 MB. Trim the clip before uploading.');
            return;
          }
          setSelectedFile({
            name: file.name,
            size: file.size,
            fileObj: file,
          });
          if (!uploadTitle.trim()) {
            setUploadTitle(file.name.replace(/\.[^/.]+$/, ''));
          }
        }
      };
      input.click();
    } else {
      Alert.alert(
        'Video Selection',
        'Please select a video recording from your device (maximum 150 MB).'
      );
    }
  };

  const handleCancelUpload = () => {
    if (activeXhr) {
      activeXhr.abort();
      setActiveXhr(null);
    }
    setUploading(false);
    setUploadProgress(0);
  };

  const handleStartUpload = async () => {
    if (!uploadChildId && role !== 'center_head') {
      setCreateError('Please select a child for this video observation.');
      return;
    }
    if (!uploadTitle.trim()) {
      setCreateError('Please enter a descriptive title for this recording.');
      return;
    }
    if (!selectedFile) {
      setCreateError('Please choose a video file to upload.');
      return;
    }

    setCreateError(null);
    setUploading(true);
    setUploadProgress(0);

    try {
      const saved = await sessionStorage.read();
      if (!saved?.accessToken) {
        throw new Error('Please sign in again to upload clinical media.');
      }

      const formData = new FormData();
      formData.append('title', uploadTitle.trim());
      formData.append('category', uploadCategory);
      if (uploadChildId) formData.append('child_id', uploadChildId);
      if (uploadDescription.trim()) formData.append('description', uploadDescription.trim());
      formData.append('visibility', role === 'parent' ? 'parent_visible' : uploadVisibility);

      if (selectedFile.fileObj) {
        formData.append('video', selectedFile.fileObj, selectedFile.name);
      } else if (selectedFile.uri) {
        formData.append('video', {
          uri: selectedFile.uri,
          name: selectedFile.name,
          type: 'video/mp4',
        } as unknown as Blob);
      }

      // XHR for real upload progress
      await new Promise<void>((resolve, reject) => {
        const xhr = new XMLHttpRequest();
        setActiveXhr(xhr);

        xhr.upload.onprogress = (event) => {
          if (event.lengthComputable) {
            const pct = Math.round((event.loaded / event.total) * 100);
            setUploadProgress(pct);
          }
        };

        xhr.onload = () => {
          setActiveXhr(null);
          if (xhr.status >= 200 && xhr.status < 300) {
            resolve();
          } else {
            let msg = `Upload failed (HTTP ${xhr.status})`;
            try {
              const res = JSON.parse(xhr.responseText);
              if (res.error?.message) msg = res.error.message;
            } catch {}
            reject(new Error(msg));
          }
        };

        xhr.onerror = () => {
          setActiveXhr(null);
          reject(new Error('Network connection failed during upload. Check connection and retry.'));
        };

        xhr.onabort = () => {
          setActiveXhr(null);
          reject(new Error('Upload cancelled.'));
        };

        xhr.open('POST', `${api.baseUrl}/videos`);
        xhr.setRequestHeader('Authorization', `Bearer ${saved.accessToken}`);
        xhr.send(formData);
      });

      // Reset and refresh
      setSelectedFile(null);
      setUploadTitle('');
      setUploadDescription('');
      setShowUploadModal(false);
      setUploading(false);
      setUploadProgress(0);
      await videos.reload();

      Alert.alert(
        'Upload Successful',
        'Observation video has been securely encrypted and stored for authorized clinical access.'
      );
    } catch (e) {
      setUploading(false);
      setCreateError(asMessage(e));
    }
  };

  const categories = [
    { key: 'all', label: 'All Media' },
    { key: 'clinical_observation', label: 'Clinical Observations' },
    { key: 'session', label: 'Sessions' },
    { key: 'improvement', label: 'Improvements' },
    { key: 'concern', label: 'Concerns' },
    { key: 'education', label: 'Education' },
  ];

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={videos.loading}
          onRefresh={() => void videos.reload()}
          tintColor={color.primary}
        />
      }
    >
      <AppHeader
        title="Clinical Observation Videos"
        subtitle="Confidential and Encrypted Observation Recordings"
        onBack={() => router.back()}
      />

      {/* Top Banner and Upload Action */}
      <View style={localStyles.topBar}>
        <View style={localStyles.filterRow}>
          {categories.map((cat) => {
            const active = activeCategory === cat.key;
            return (
              <Pressable
                key={cat.key}
                onPress={() => setActiveCategory(cat.key)}
                style={[localStyles.catChip, active && localStyles.catChipActive]}
              >
                <Text style={[localStyles.catChipText, active && localStyles.catChipTextActive]}>
                  {cat.label}
                </Text>
              </Pressable>
            );
          })}
        </View>

        {canUpload ? (
          <Action
            label={showUploadModal ? 'Close Form' : 'Upload Video'}
            icon={showUploadModal ? 'refresh' : 'plus'}
            secondary={!showUploadModal}
            compact
            onPress={() => setShowUploadModal(!showUploadModal)}
          />
        ) : null}
      </View>

      {/* Upload Observation Video Form */}
      {showUploadModal ? (
        <Panel style={localStyles.uploadPanel}>
          <SectionHeading>
            {role === 'clinical_psychologist'
              ? 'New Clinical Observation Recording'
              : role === 'parent'
              ? 'Upload Home Observation Video'
              : 'Upload Clinical Therapy Video'}
          </SectionHeading>
          <Text style={localStyles.formHint}>
            Max file size: 150 MB. Videos are stored securely with strictly audited role-based permissions.
          </Text>

          {/* Child Selection */}
          <Text style={localStyles.inputLabel}>Child</Text>
          <View style={localStyles.childPillRow}>
            {(children.data ?? []).map((c) => {
              const cid = recordId(c);
              const selected = uploadChildId === cid;
              return (
                <Pressable
                  key={cid}
                  onPress={() => setUploadChildId(cid)}
                  style={[localStyles.childPill, selected && localStyles.childPillSelected]}
                >
                  <Text style={[localStyles.childPillText, selected && localStyles.childPillTextSelected]}>
                    {c.name}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {/* Category Picker */}
          <Text style={[localStyles.inputLabel, { marginTop: space.sm }]}>Category</Text>
          <View style={localStyles.childPillRow}>
            {(role === 'clinical_psychologist'
              ? ['clinical_observation', 'session', 'review', 'education']
              : role === 'parent'
              ? ['improvement', 'concern', 'session']
              : ['session', 'clinical_observation', 'improvement', 'education']
            ).map((cat) => {
              const selected = uploadCategory === cat;
              return (
                <Pressable
                  key={cat}
                  onPress={() => setUploadCategory(cat)}
                  style={[localStyles.childPill, selected && localStyles.childPillSelected]}
                >
                  <Text style={[localStyles.childPillText, selected && localStyles.childPillTextSelected]}>
                    {cat.replace('_', ' ').toUpperCase()}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {/* Visibility Picker (non-parents) */}
          {role !== 'parent' ? (
            <>
              <Text style={[localStyles.inputLabel, { marginTop: space.sm }]}>Visibility</Text>
              <View style={localStyles.childPillRow}>
                {(['internal', 'parent_visible'] as const).map((vis) => {
                  const selected = uploadVisibility === vis;
                  return (
                    <Pressable
                      key={vis}
                      onPress={() => setUploadVisibility(vis)}
                      style={[localStyles.childPill, selected && localStyles.childPillSelected]}
                    >
                      <Text style={[localStyles.childPillText, selected && localStyles.childPillTextSelected]}>
                        {vis === 'internal' ? 'Internal Only (Clinical)' : 'Parent Visible'}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>
            </>
          ) : null}

          <Input
            label="Video Title"
            placeholder="e.g. Fine motor block-stacking assessment"
            value={uploadTitle}
            onChange={setUploadTitle}
          />

          <Input
            label="Observation Notes (Optional)"
            placeholder="Context, behavioural responses, therapist cues..."
            value={uploadDescription}
            onChange={setUploadDescription}
            multiline
          />

          {/* File Picker Display */}
          <View style={localStyles.filePickerBox}>
            <Text style={localStyles.fileNameText}>
              {selectedFile ? `Selected: ${selectedFile.name} (${(selectedFile.size / (1024 * 1024)).toFixed(1)} MB)` : 'No video file chosen'}
            </Text>
            <Action
              label={selectedFile ? 'Change Video' : 'Choose Video (Max 150 MB)'}
              secondary
              compact
              icon="video"
              onPress={pickVideo}
            />
          </View>

          {/* Upload Progress Bar */}
          {uploading ? (
            <View style={localStyles.progressContainer}>
              <View style={localStyles.progressTrack}>
                <View style={[localStyles.progressBar, { width: `${uploadProgress}%` }]} />
              </View>
              <View style={localStyles.progressRow}>
                <Text style={localStyles.progressText}>Uploading: {uploadProgress}%</Text>
                <Action label="Cancel Upload" secondary compact onPress={handleCancelUpload} />
              </View>
            </View>
          ) : null}

          <InlineError message={uploadError} />

          <View style={{ marginTop: space.sm }}>
            <Action
              label={uploading ? `Uploading (${uploadProgress}%)` : 'Upload Protected Video'}
              busy={uploading}
              disabled={!selectedFile || !uploadTitle.trim()}
              icon="check"
              onPress={() => void handleStartUpload()}
            />
          </View>
        </Panel>
      ) : null}

      {/* Video List */}
      <SectionHeading count={videos.data?.length}>Accessible Recordings</SectionHeading>

      <LoadState loading={videos.loading} error={videos.error} retry={() => void videos.reload()}>
        {videos.data?.length ? (
          <View style={{ gap: space.sm }}>
            {videos.data.map((video) => {
              const id = recordId(video);
              const childName = video.child_id ? childMap.get(video.child_id) || 'Assigned Child' : 'General Reference';
              const isInternal = video.visibility === 'internal';

              return (
                <Panel key={id} style={localStyles.videoCard}>
                  <View style={localStyles.videoMetaRow}>
                    <View style={{ flex: 1 }}>
                      <Text style={localStyles.videoTitle}>{video.title || 'Therapy Video'}</Text>
                      <Text style={localStyles.videoSubtitle}>
                        {childName} · {video.category.replace('_', ' ').toUpperCase()} · {prettyDate(video.created_at)}
                      </Text>
                    </View>
                    <View style={{ flexDirection: 'row', gap: space.xs }}>
                      {isInternal ? (
                        <Tag tone="amber" size="compact">
                          INTERNAL
                        </Tag>
                      ) : (
                        <Tag tone="teal" size="compact">
                          PARENT VISIBLE
                        </Tag>
                      )}
                    </View>
                  </View>

                  {video.description ? (
                    <Text style={localStyles.videoDesc}>{video.description}</Text>
                  ) : null}

                  <View style={{ marginTop: space.sm }}>
                    <Action
                      label="Stream Video Playback"
                      icon="video"
                      secondary
                      compact
                      onPress={() => {
                        if (/^[a-f\d]{24}$/i.test(id)) {
                          router.push({ pathname: '/(app)/video/[id]', params: { id } });
                        }
                      }}
                    />
                  </View>
                </Panel>
              );
            })}
          </View>
        ) : (
          <Empty
            title="No Video Recordings"
            detail="There are no observation recordings authorized for your account in this view."
            icon="video"
          />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  topBar: {
    marginBottom: space.md,
    gap: space.sm,
  },
  filterRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  catChip: {
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    borderRadius: round.full,
    backgroundColor: color.surfaceMuted,
    borderWidth: 1,
    borderColor: color.border,
  },
  catChipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primary,
  },
  catChipText: {
    fontSize: typography.size.small,
    fontWeight: '500',
    color: color.inkSecondary,
  },
  catChipTextActive: {
    color: color.primary,
    fontWeight: '700',
  },
  uploadPanel: {
    marginBottom: space.lg,
    borderColor: color.primary,
    borderWidth: 1,
  },
  formHint: {
    fontSize: typography.size.small,
    color: color.inkSecondary,
    marginBottom: space.md,
  },
  inputLabel: {
    fontSize: typography.size.tiny,
    fontWeight: '600',
    color: color.inkSecondary,
    marginBottom: space.xs,
    textTransform: 'uppercase',
  },
  childPillRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  childPill: {
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    borderRadius: round.md,
    backgroundColor: color.surfaceMuted,
    borderWidth: 1,
    borderColor: color.border,
  },
  childPillSelected: {
    backgroundColor: color.primary,
    borderColor: color.primary,
  },
  childPillText: {
    fontSize: typography.size.small,
    color: color.ink,
  },
  childPillTextSelected: {
    color: color.surface,
    fontWeight: '700',
  },
  filePickerBox: {
    padding: space.sm,
    backgroundColor: color.surfaceMuted,
    borderRadius: round.md,
    borderWidth: 1,
    borderColor: color.border,
    marginVertical: space.sm,
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  fileNameText: {
    fontSize: typography.size.small,
    color: color.ink,
    flex: 1,
  },
  progressContainer: {
    marginVertical: space.sm,
  },
  progressTrack: {
    height: 8,
    borderRadius: round.full,
    backgroundColor: color.border,
    overflow: 'hidden',
  },
  progressBar: {
    height: '100%',
    backgroundColor: color.primary,
  },
  progressRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginTop: space.xs,
  },
  progressText: {
    fontSize: typography.size.tiny,
    fontWeight: '600',
    color: color.inkSecondary,
  },
  videoCard: {
    padding: space.md,
  },
  videoMetaRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
  },
  videoTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: '700',
    color: color.ink,
  },
  videoSubtitle: {
    fontSize: typography.size.tiny,
    color: color.inkMuted,
    marginTop: 2,
  },
  videoDesc: {
    fontSize: typography.size.small,
    color: color.inkSecondary,
    lineHeight: 18,
    marginTop: space.xs,
  },
});
