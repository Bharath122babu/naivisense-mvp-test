import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { Platform, Pressable, RefreshControl, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { api, sessionStorage } from '../../src/api/session';
import { data } from '../../src/data/repositories';
import type { Child, VideoItem } from '../../src/data/domain';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { asMessage } from '../../src/api/client';
import { pickVideo as pickNativeVideo } from '../../src/lib/nativePicker';
import { isValidObjectId } from '../../src/components/child/helpers';
import {
  Button,
  Card,
  ConfirmationDialog,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  PageHeader,
  Screen,
  SectionHeader,
  SelectField,
  Tag,
} from '../../src/components/Ui';
import {
  MAX_VIDEO_UPLOAD_BYTES,
  MediaEmptyState,
  UploadProgress,
  VIDEO_CATEGORIES,
  VideoCard,
  allowedUploadCategoriesForRole,
  canManageVideoRecord,
  canUploadClinicalVideo,
  formatMediaBytes,
  formatVideoCategoryLabel,
  redactMediaSecrets,
  validateVideoUploadSelection,
  type MediaUploadState,
} from '../../src/components/media';
import { borders, colors, layout, radius, space, typography, typographyStyles } from '../../src/theme/tokens';
import { useSafeBack } from '../../src/navigation/back';

const PAGE_SIZE = 20;

interface SelectedVideoFile {
  name: string;
  size: number;
  mimeType: string;
  uri: string;
}

export default function ClinicalVideos() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const user = state.user;
  const userId = user?._id ?? user?.id ?? '';
  const role = user?.role;
  const params = useLocalSearchParams<{ childId?: string }>();
  const initialChildId =
    typeof params.childId === 'string' && isValidObjectId(params.childId) ? params.childId : '';

  const [activeCategory, setActiveCategory] = useState<string>('all');
  const [selectedChildId, setSelectedChildId] = useState<string>(initialChildId);
  const [showUploadForm, setShowUploadForm] = useState(Boolean(initialChildId));

  // Upload Form State
  const roleCategories = useMemo(() => allowedUploadCategoriesForRole(role), [role]);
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
  const [selectedFile, setSelectedFile] = useState<SelectedVideoFile | null>(null);

  // Upload Progress & Retry State (retains selectedFile cleanly across transient failures)
  const [uploadState, setUploadState] = useState<MediaUploadState>('idle');
  const [uploadProgress, setUploadProgress] = useState(0);
  const [uploadError, setUploadError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const xhrRef = useRef<XMLHttpRequest | null>(null);

  // Paginated Video List State
  const [items, setItems] = useState<VideoItem[]>([]);
  const [nextOffset, setNextOffset] = useState<number | null>(null);
  const [listLoading, setListLoading] = useState(true);
  const [loadingMore, setLoadingMore] = useState(false);
  const [listError, setListError] = useState<string | null>(null);

  // Manage actions (visibility toggle / delete confirmation)
  const [actionBusyId, setActionBusyId] = useState<string | null>(null);
  const [confirmVisibilityTarget, setConfirmVisibilityTarget] = useState<VideoItem | null>(null);
  const [confirmDeleteTarget, setConfirmDeleteTarget] = useState<VideoItem | null>(null);

  const children = useRemote<Child[]>(() => data.children.list(), []);
  const canUpload = canUploadClinicalVideo(role);

  const childMap = useMemo(() => {
    const map = new Map<string, string>();
    for (const c of children.data ?? []) {
      map.set(recordId(c), c.name);
    }
    return map;
  }, [children.data]);

  const childOptions = useMemo(
    () => [
      ...(selectedChildId ? [{ value: '', label: 'All Authorized Children', description: 'Show recordings across children' }] : []),
      ...(children.data ?? []).map((c) => ({
        value: recordId(c),
        label: c.name,
        description: c.age_years ? `Age ${c.age_years} yrs` : 'Active Child Record',
      })),
    ],
    [children.data, selectedChildId]
  );

  const uploadChildOptions = useMemo(
    () =>
      (children.data ?? []).map((c) => ({
        value: recordId(c),
        label: c.name,
        description: c.age_years ? `Age ${c.age_years} yrs` : 'Authorized Child Record',
      })),
    [children.data]
  );

  const loadVideos = useCallback(
    async (offset = 0, append = false) => {
      if (append) {
        setLoadingMore(true);
      } else {
        setListLoading(true);
        setListError(null);
      }
      try {
        const res = await data.videos.listPage({
          childId: selectedChildId || undefined,
          category: activeCategory === 'all' ? undefined : activeCategory,
          limit: PAGE_SIZE,
          offset,
        });
        const rows = Array.isArray(res.data) ? res.data : [];
        const rawNext = res.headers.get('x-next-offset');
        const parsedNext = rawNext !== null && /^\d+$/.test(rawNext) ? Number(rawNext) : null;
        setItems((prev) => {
          if (!append) return rows;
          const seen = new Set(prev.map((v) => recordId(v)));
          const merged = [...prev];
          for (const row of rows) {
            const id = recordId(row);
            if (!id || !seen.has(id)) merged.push(row);
          }
          return merged;
        });
        setNextOffset(parsedNext);
      } catch (e) {
        setListError(redactMediaSecrets(asMessage(e)));
      } finally {
        setListLoading(false);
        setLoadingMore(false);
      }
    },
    [selectedChildId, activeCategory]
  );

  useEffect(() => {
    void loadVideos(0, false);
  }, [loadVideos]);

  const pickVideo = async () => {
    setUploadError(null);
    setUploadState('validating');
    try {
      const picked = await pickNativeVideo({ maxSizeBytes: MAX_VIDEO_UPLOAD_BYTES });
      if (!picked) {
        setUploadState(selectedFile ? 'idle' : 'idle');
        return;
      }
      let resolvedSize = picked.size;
      let resolvedMime = picked.mimeType;
      if (Platform.OS === 'web' && typeof fetch !== 'undefined') {
        const probe = await fetch(picked.uri);
        const blob = await probe.blob();
        if (blob.size > 0) resolvedSize = blob.size;
        if (blob.type) resolvedMime = blob.type;
      }
      const check = validateVideoUploadSelection({
        name: picked.name,
        size: resolvedSize,
        mimeType: resolvedMime,
      });
      if (!check.valid) {
        setUploadState('failed');
        setUploadError(check.error || 'Selected video failed clinical upload validation.');
        return;
      }
      setSelectedFile({
        name: picked.name,
        size: resolvedSize,
        mimeType: resolvedMime,
        uri: picked.uri,
      });
      setUploadState('idle');
      if (!uploadTitle.trim()) {
        setUploadTitle(picked.name.replace(/\.[^/.]+$/, ''));
      }
    } catch (e) {
      setUploadState('failed');
      setUploadError(redactMediaSecrets(asMessage(e)));
    }
  };

  const handleCancelUpload = () => {
    if (xhrRef.current) {
      xhrRef.current.abort();
      xhrRef.current = null;
    }
    setUploadState('cancelled');
    setUploadProgress(0);
    setUploadError('Upload cancelled. Your selected file remains attached so you can retry.');
  };

  const handleStartUpload = async () => {
    if (!canUpload) return;
    if (!uploadChildId && role !== 'center_head') {
      setUploadError('Please select a child for this video observation.');
      return;
    }
    if (!uploadTitle.trim()) {
      setUploadError('Please enter a descriptive title for this recording.');
      return;
    }
    if (!selectedFile) {
      setUploadError('Please choose a video file to upload.');
      return;
    }

    setUploadError(null);
    setNotice(null);
    setUploadState('uploading');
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

      if (Platform.OS === 'web' && typeof fetch !== 'undefined') {
        const res = await fetch(selectedFile.uri);
        const blob = await res.blob();
        const check = validateVideoUploadSelection({
          name: selectedFile.name,
          size: blob.size || selectedFile.size,
          mimeType: blob.type || selectedFile.mimeType,
        });
        if (!check.valid) {
          throw new Error(check.error || 'Video exceeds the 150 MB upload limit.');
        }
        formData.append('video', blob, selectedFile.name);
      } else {
        formData.append('video', {
          uri: selectedFile.uri,
          name: selectedFile.name,
          type: selectedFile.mimeType || 'video/mp4',
        } as unknown as Blob);
      }

      await new Promise<void>((resolve, reject) => {
        const xhr = new XMLHttpRequest();
        xhrRef.current = xhr;

        xhr.upload.onprogress = (event) => {
          if (event.lengthComputable && event.total > 0) {
            setUploadProgress(Math.round((event.loaded / event.total) * 100));
          }
        };

        xhr.onload = () => {
          xhrRef.current = null;
          if (xhr.status >= 200 && xhr.status < 300) {
            resolve();
          } else {
            let msg = `Upload failed (HTTP ${xhr.status}).`;
            try {
              const res = JSON.parse(xhr.responseText);
              if (res?.error?.message) msg = String(res.error.message);
            } catch {
              // ignore non-JSON payload
            }
            reject(new Error(msg));
          }
        };

        xhr.onerror = () => {
          xhrRef.current = null;
          reject(new Error('Network connection failed during upload. Check connection and retry.'));
        };

        xhr.onabort = () => {
          xhrRef.current = null;
          reject(new Error('Upload cancelled.'));
        };

        xhr.open('POST', `${api.baseUrl}/videos`);
        xhr.setRequestHeader('Authorization', `Bearer ${saved.accessToken}`);
        xhr.send(formData);
      });

      setUploadState('completed');
      setUploadProgress(100);
      setSelectedFile(null);
      setUploadTitle('');
      setUploadDescription('');
      setShowUploadForm(false);
      setNotice('Observation video securely encrypted and saved for authorized clinical playback.');
      await loadVideos(0, false);
    } catch (e) {
      const msg = redactMediaSecrets(asMessage(e));
      if (msg.toLowerCase().includes('cancelled')) {
        setUploadState('cancelled');
      } else {
        setUploadState('failed');
      }
      setUploadError(msg);
    }
  };

  const confirmToggleVisibility = async (video: VideoItem) => {
    const id = recordId(video);
    if (!id) return;
    const nextVis = video.visibility === 'parent_visible' ? 'internal' : 'parent_visible';
    setConfirmVisibilityTarget(null);
    setActionBusyId(id);
    setListError(null);
    setNotice(null);
    try {
      await data.videos.update(id, { visibility: nextVis });
      setNotice(
        nextVis === 'parent_visible'
          ? 'Video shared with caregivers in the child profile.'
          : 'Video restricted to internal clinical team visibility.'
      );
      await loadVideos(0, false);
    } catch (e) {
      setListError(redactMediaSecrets(asMessage(e)));
    } finally {
      setActionBusyId(null);
    }
  };

  const confirmDeleteVideo = async (video: VideoItem) => {
    const id = recordId(video);
    if (!id) return;
    setConfirmDeleteTarget(null);
    setActionBusyId(id);
    setListError(null);
    setNotice(null);
    try {
      await data.videos.delete(id);
      setNotice('Observation recording permanently deleted.');
      await loadVideos(0, false);
    } catch (e) {
      setListError(redactMediaSecrets(asMessage(e)));
    } finally {
      setActionBusyId(null);
    }
  };

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={listLoading && items.length > 0}
          onRefresh={() => void loadVideos(0, false)}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        eyebrow="Protected Clinical Media"
        title="Observation Videos"
        subtitle="Encrypted Playback & Recordings"
        onBack={goBack}
        rightAction={
          canUpload ? (
            <Button
              label={showUploadForm ? 'Close' : 'Upload Video'}
              variant={showUploadForm ? 'outline' : 'primary'}
              size="small"
              leadingIcon={showUploadForm ? 'x' : 'plus'}
              fullWidth={false}
              onPress={() => setShowUploadForm((prev) => !prev)}
            />
          ) : undefined
        }
      />

      {notice ? <NoticeBanner tone="teal" title="Media Updated" message={notice} /> : null}

      <Card variant="standard" padding="compact">
        <ScrollView
          horizontal
          showsHorizontalScrollIndicator={false}
          contentContainerStyle={localStyles.filterRow}
        >
          {VIDEO_CATEGORIES.map((cat) => {
            const active = activeCategory === cat.key;
            return (
              <Pressable
                key={cat.key}
                accessibilityRole="tab"
                accessibilityState={{ selected: active }}
                onPress={() => setActiveCategory(cat.key)}
                style={[localStyles.catChip, active && localStyles.catChipActive]}
              >
                <Text style={[localStyles.catChipText, active && localStyles.catChipTextActive]}>
                  {cat.label}
                </Text>
              </Pressable>
            );
          })}
        </ScrollView>

        {childOptions.length > 0 ? (
          <View style={localStyles.childFilterWrap}>
            <SelectField
              label="Filter by Child"
              value={selectedChildId}
              options={childOptions}
              placeholder="All authorized children"
              onSelect={setSelectedChildId}
            />
          </View>
        ) : null}
      </Card>

      {showUploadForm && canUpload ? (
        <Card variant="clinical">
          <SectionHeader
            title={
              role === 'clinical_psychologist'
                ? 'New Clinical Observation'
                : role === 'parent'
                ? 'Upload Home Observation'
                : 'Upload Therapy Video'
            }
          />
          <NoticeBanner
            tone="info"
            title="Clinical Media Guardrails"
            message="Max size 150 MB (MP4, MOV, WebM, AVI). All streams require authenticated bearer tokens with zero local caching."
          />

          {uploadChildOptions.length > 0 ? (
            <SelectField
              label="Child"
              value={uploadChildId || null}
              options={uploadChildOptions}
              placeholder="Select authorized child…"
              required={role !== 'center_head'}
              disabled={uploadState === 'uploading'}
              onSelect={setUploadChildId}
            />
          ) : null}

          <Text style={localStyles.groupLabel}>Category</Text>
          <View style={localStyles.chipRow}>
            {roleCategories.map((cat) => {
              const selected = uploadCategory === cat;
              return (
                <Pressable
                  key={cat}
                  accessibilityRole="radio"
                  accessibilityState={{ checked: selected }}
                  disabled={uploadState === 'uploading'}
                  onPress={() => setUploadCategory(cat)}
                  style={[localStyles.formChip, selected && localStyles.formChipActive]}
                >
                  <Text style={[localStyles.formChipText, selected && localStyles.formChipTextActive]}>
                    {formatVideoCategoryLabel(cat)}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {role !== 'parent' ? (
            <>
              <Text style={localStyles.groupLabel}>Visibility</Text>
              <View style={localStyles.chipRow}>
                {(['internal', 'parent_visible'] as const).map((vis) => {
                  const selected = uploadVisibility === vis;
                  return (
                    <Pressable
                      key={vis}
                      accessibilityRole="radio"
                      accessibilityState={{ checked: selected }}
                      disabled={uploadState === 'uploading'}
                      onPress={() => setUploadVisibility(vis)}
                      style={[localStyles.formChip, selected && localStyles.formChipActive]}
                    >
                      <Text style={[localStyles.formChipText, selected && localStyles.formChipTextActive]}>
                        {vis === 'internal' ? 'Internal Only (Clinical)' : 'Parent Visible'}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>
            </>
          ) : null}

          <FormField
            label="Video Title"
            placeholder="e.g. Fine motor block-stacking assessment"
            value={uploadTitle}
            onChange={setUploadTitle}
            required
            disabled={uploadState === 'uploading'}
          />

          <FormField
            label="Observation Notes (Optional)"
            placeholder="Context, behavioural responses, therapist cues…"
            value={uploadDescription}
            onChange={setUploadDescription}
            type="multiline"
            disabled={uploadState === 'uploading'}
          />

          <View style={localStyles.filePickerBox}>
            <View style={localStyles.fileMeta}>
              <Text style={localStyles.fileNameText} numberOfLines={1}>
                {selectedFile ? selectedFile.name : 'No video selected'}
              </Text>
              <Text style={localStyles.fileSizeText}>
                {selectedFile
                  ? `${formatMediaBytes(selectedFile.size)} · Ready for encrypted transfer`
                  : 'Allowed: MP4, MOV, WebM, AVI (max 150 MB)'}
              </Text>
            </View>
            <Button
              label={selectedFile ? 'Change File' : 'Choose Video'}
              variant="secondary"
              size="small"
              leadingIcon="video"
              fullWidth={false}
              disabled={uploadState === 'uploading'}
              onPress={() => void pickVideo()}
            />
          </View>

          <UploadProgress
            state={uploadState}
            progressPct={uploadProgress}
            fileName={selectedFile?.name}
            fileSize={selectedFile?.size}
            errorMessage={uploadError}
            onCancel={handleCancelUpload}
            onRetry={() => void handleStartUpload()}
          />

          {uploadState === 'idle' && uploadError ? <InlineError message={uploadError} /> : null}

          <Button
            label={uploadState === 'uploading' ? `Uploading (${uploadProgress}%)` : 'Upload Protected Video'}
            variant="primary"
            leadingIcon="check"
            loading={uploadState === 'uploading'}
            disabled={!selectedFile || !uploadTitle.trim() || uploadState === 'uploading'}
            onPress={() => void handleStartUpload()}
          />
        </Card>
      ) : null}

      <SectionHeader title="Accessible Recordings" count={items.length} />

      <LoadState loading={listLoading && items.length === 0} error={listError} retry={() => void loadVideos(0, false)}>
        {items.length > 0 ? (
          <View style={localStyles.listStack}>
            {items.map((video) => {
              const id = recordId(video);
              const childName = video.child_id ? childMap.get(video.child_id) : undefined;
              const manageable = canManageVideoRecord(video, userId, role);

              return (
                <VideoCard
                  key={id}
                  video={video}
                  childName={childName}
                  canManage={manageable}
                  busy={actionBusyId === id}
                  onPlay={() => {
                    if (isValidObjectId(id)) {
                      router.push({ pathname: '/(app)/video/[id]', params: { id } });
                    }
                  }}
                  onToggleVisibility={
                    manageable ? () => setConfirmVisibilityTarget(video) : undefined
                  }
                  onDelete={manageable ? () => setConfirmDeleteTarget(video) : undefined}
                />
              );
            })}

            {nextOffset !== null ? (
              <Button
                label={loadingMore ? 'Loading More…' : 'Load Older Recordings'}
                variant="outline"
                loading={loadingMore}
                onPress={() => void loadVideos(nextOffset, true)}
              />
            ) : null}
          </View>
        ) : (
          <MediaEmptyState
            title="No Observation Videos Found"
            detail="Authorized observation recordings matching your filter appear here."
            icon="video"
            actionLabel={canUpload ? 'Upload First Video' : undefined}
            onAction={canUpload ? () => setShowUploadForm(true) : undefined}
          />
        )}
      </LoadState>

      <ConfirmationDialog
        visible={Boolean(confirmVisibilityTarget)}
        title={
          confirmVisibilityTarget?.visibility === 'parent_visible'
            ? 'Restrict Video to Internal Clinical Team?'
            : 'Share Video with Caregivers?'
        }
        message={
          confirmVisibilityTarget?.visibility === 'parent_visible'
            ? `Hides "${confirmVisibilityTarget?.title || 'this recording'}" from caregiver views while retaining clinical team access.`
            : `Makes "${confirmVisibilityTarget?.title || 'this recording'}" visible to linked parents inside the child record.`
        }
        confirmLabel={
          confirmVisibilityTarget?.visibility === 'parent_visible'
            ? 'Make Internal Only'
            : 'Share with Parent'
        }
        loading={Boolean(actionBusyId)}
        onConfirm={() => {
          if (confirmVisibilityTarget) void confirmToggleVisibility(confirmVisibilityTarget);
        }}
        onCancel={() => setConfirmVisibilityTarget(null)}
      />

      <ConfirmationDialog
        visible={Boolean(confirmDeleteTarget)}
        title="Delete Observation Video?"
        message={`Permanently remove "${confirmDeleteTarget?.title || 'this recording'}" from encrypted storage? This action cannot be undone.`}
        confirmLabel="Delete Permanently"
        destructive
        loading={Boolean(actionBusyId)}
        onConfirm={() => {
          if (confirmDeleteTarget) void confirmDeleteVideo(confirmDeleteTarget);
        }}
        onCancel={() => setConfirmDeleteTarget(null)}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  filterRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    paddingVertical: space.xxs,
  },
  catChip: {
    minHeight: layout.minTouchTarget - 8,
    paddingHorizontal: space.md,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceMuted,
    borderWidth: borders.thin,
    borderColor: colors.border,
    alignItems: 'center',
    justifyContent: 'center',
  },
  catChipActive: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  catChipText: {
    ...typographyStyles.caption,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  catChipTextActive: {
    color: colors.primaryForeground,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  childFilterWrap: {
    marginTop: space.sm,
  },
  groupLabel: {
    ...typographyStyles.label,
    marginTop: space.xs,
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  formChip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  formChipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  formChipText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
  },
  formChipTextActive: {
    color: colors.accentDeep,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  filePickerBox: {
    padding: space.md,
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.border,
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  fileMeta: {
    flex: 1,
    minWidth: 160,
    gap: 2,
  },
  fileNameText: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
    color: colors.textPrimary,
  },
  fileSizeText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  listStack: {
    gap: space.sm,
  },
});
