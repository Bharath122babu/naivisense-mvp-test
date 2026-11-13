import React, { useState, useEffect, useCallback, useMemo } from 'react';
import {
  View,
  Text,
  ScrollView,
  Pressable,
  RefreshControl,
  StyleSheet,
  useWindowDimensions,
} from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { useSafeBack } from '../../src/navigation/back';
import {
  localDraftStore,
  type LocalDraft,
  type DraftMetadata,
  type DraftStatus,
  type DraftEntityType,
} from '../../src/services/localDraftStore';
import { useConnectivity } from '../../src/services/connectivity';
import { useSyncEngine } from '../../src/services/syncEngine';
import {
  Action,
  AppHeader,
  BottomSheet,
  Button,
  Card,
  ConfirmationDialog,
  Divider,
  Empty,
  InlineError,
  LoadingIndicator,
  NoticeBanner,
  Screen,
  StatusBadge,
  Tag,
} from '../../src/components/Ui';
import { Icon, type IconName } from '../../src/components/Icons';
import {
  colors,
  space,
  radius,
  typographyStyles,
  layout,
} from '../../src/theme/tokens';

const ENTITY_TITLES: Record<DraftEntityType, { title: string; icon: IconName }> = {
  session_notes: { title: 'Session Notes Documentation', icon: 'file-text' },
  assessment: { title: 'Clinical Assessment Evaluation', icon: 'activity' },
  parent_alert: { title: 'Parent Care Alert', icon: 'alert-triangle' },
  clinical_observation: { title: 'Clinical Observation Record', icon: 'eye' },
  home_plan: { title: 'Home Intervention Plan', icon: 'home' },
  diet_plan: { title: 'Diet & Nutrition Plan', icon: 'diet' },
  child_enrollment: { title: 'Child Enrollment Application', icon: 'users' },
  concern_draft: { title: 'Clinical Concern Note', icon: 'alert-circle' },
};

export default function OfflineDraftsScreen() {
  const { state: authState } = useAuth();
  const userId = authState.user?._id;
  const centerId = authState.user?.center_id || userId;
  const goBack = useSafeBack('/(app)/more');
  const { width } = useWindowDimensions();
  const isDesktop = width >= layout.tabletBreakpoint;

  const conn = useConnectivity();
  const sync = useSyncEngine(userId, centerId);

  const [drafts, setDrafts] = useState<DraftMetadata[]>([]);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [filter, setFilter] = useState<'all' | 'pending' | 'conflict' | 'failed'>('all');

  // Conflict review state
  const [selectedConflictDraft, setSelectedConflictDraft] = useState<LocalDraft | null>(null);
  const [loadingConflict, setLoadingConflict] = useState(false);

  // Discard draft confirmation state
  const [discardTarget, setDiscardTarget] = useState<DraftMetadata | null>(null);
  const [busyActionId, setBusyActionId] = useState<string | null>(null);

  // Load local drafts list
  const loadDrafts = useCallback(
    async (isPull = false) => {
      if (!userId) return;
      if (isPull) setRefreshing(true);
      else setLoading(true);
      try {
        const items = await localDraftStore.listDrafts(userId);
        setDrafts(items);
        await sync.refreshCounts();
      } finally {
        setLoading(false);
        setRefreshing(false);
      }
    },
    [userId, sync]
  );

  useEffect(() => {
    loadDrafts();
  }, [loadDrafts]);

  // Open conflict inspection BottomSheet
  const openConflictModal = async (meta: DraftMetadata) => {
    if (!userId) return;
    setLoadingConflict(true);
    try {
      const full = await localDraftStore.getDraft(userId, meta.localDraftId);
      if (full) setSelectedConflictDraft(full);
    } finally {
      setLoadingConflict(false);
    }
  };

  // Resolve conflict
  const handleResolveConflict = async (decision: 'keep_local' | 'accept_server') => {
    if (!selectedConflictDraft || !userId || !centerId) return;
    setBusyActionId(selectedConflictDraft.localDraftId);
    try {
      await sync.resolveConflict(selectedConflictDraft.localDraftId, decision);
      setSelectedConflictDraft(null);
      await loadDrafts();
    } finally {
      setBusyActionId(null);
    }
  };

  // Retry single draft
  const handleRetry = async (meta: DraftMetadata) => {
    if (!userId || !centerId) return;
    setBusyActionId(meta.localDraftId);
    try {
      await sync.retryDraft(meta.localDraftId);
      await loadDrafts();
    } finally {
      setBusyActionId(null);
    }
  };

  // Confirm discard
  const handleConfirmDiscard = async () => {
    if (!discardTarget || !userId) return;
    setBusyActionId(discardTarget.localDraftId);
    try {
      await sync.discardDraft(discardTarget.localDraftId);
      setDiscardTarget(null);
      await loadDrafts();
    } finally {
      setBusyActionId(null);
    }
  };

  // Filtered drafts list
  const filteredDrafts = useMemo(() => {
    if (filter === 'pending') {
      return drafts.filter((d) => d.status === 'PENDING_SYNC' || d.status === 'SYNCING');
    }
    if (filter === 'conflict') {
      return drafts.filter((d) => d.status === 'CONFLICT');
    }
    if (filter === 'failed') {
      return drafts.filter((d) => d.status === 'FAILED');
    }
    return drafts;
  }, [drafts, filter]);

  // Metrics
  const metrics = useMemo(() => {
    const total = drafts.length;
    const pending = drafts.filter((d) => d.status === 'PENDING_SYNC' || d.status === 'SYNCING').length;
    const conflict = drafts.filter((d) => d.status === 'CONFLICT').length;
    const failed = drafts.filter((d) => d.status === 'FAILED').length;
    const synced = drafts.filter((d) => d.status === 'SYNCED').length;
    return { total, pending, conflict, failed, synced };
  }, [drafts]);

  return (
    <Screen style={styles.screen}>
      <AppHeader
        title="Offline Drafts & Sync"
        subtitle="Local Persistence & Conflict Resolution"
        onBack={goBack}
      />

      <ScrollView
        contentContainerStyle={[styles.container, isDesktop && styles.desktopContainer]}
        refreshControl={<RefreshControl refreshing={refreshing} onRefresh={() => loadDrafts(true)} />}
      >
        {/* Connectivity Status Card */}
        <Card style={styles.statusCard}>
          <View style={styles.statusHeader}>
            <View style={styles.statusLeft}>
              <View
                style={[
                  styles.statusIconWrap,
                  conn.online
                    ? styles.statusIconOnline
                    : !conn.networkConnected
                    ? styles.statusIconOffline
                    : styles.statusIconUnreachable,
                ]}
              >
                <Icon
                  name={conn.online ? 'check-circle' : !conn.networkConnected ? 'alert-triangle' : 'alert-circle'}
                  size={20}
                  color={
                    conn.online
                      ? colors.success
                      : !conn.networkConnected
                      ? colors.warning
                      : colors.error
                  }
                />
              </View>
              <View>
                <Text style={styles.statusTitle}>
                  {conn.online
                    ? 'Connected & Operational'
                    : !conn.networkConnected
                    ? 'Device Offline — Network Unavailable'
                    : 'Server Unreachable — Working Locally'}
                </Text>
                <Text style={styles.statusSub}>
                  {conn.online
                    ? 'Local drafts automatically synchronize with centre servers.'
                    : 'All form edits are safely encrypted and preserved on this device.'}
                </Text>
              </View>
            </View>

            {conn.online && (
              <Button
                label={sync.isSyncing ? 'Syncing...' : 'Sync All Now'}
                variant="primary"
                size="small"
                fullWidth={false}
                loading={sync.isSyncing}
                onPress={() => sync.syncAll()}
              />
            )}
          </View>
        </Card>

        {/* Metrics Grid */}
        <View style={styles.metricsGrid}>
          <Card style={styles.metricCard}>
            <Text style={styles.metricValue}>{metrics.total}</Text>
            <Text style={styles.metricLabel}>Total Drafts</Text>
          </Card>
          <Card style={[styles.metricCard, metrics.pending > 0 && styles.metricCardWarning]}>
            <Text style={[styles.metricValue, metrics.pending > 0 ? { color: colors.warning } : undefined]}>
              {metrics.pending}
            </Text>
            <Text style={styles.metricLabel}>Waiting to Sync</Text>
          </Card>
          <Card style={[styles.metricCard, metrics.conflict > 0 && styles.metricCardError]}>
            <Text style={[styles.metricValue, metrics.conflict > 0 ? { color: colors.error } : undefined]}>
              {metrics.conflict}
            </Text>
            <Text style={styles.metricLabel}>Conflicts</Text>
          </Card>
          <Card style={styles.metricCard}>
            <Text style={styles.metricValue}>{metrics.synced}</Text>
            <Text style={styles.metricLabel}>Synchronised</Text>
          </Card>
        </View>

        {/* Filter Tabs */}
        <View style={styles.filterTabs}>
          <Pressable
            style={[styles.filterTab, filter === 'all' && styles.filterTabActive]}
            onPress={() => setFilter('all')}
          >
            <Text style={[styles.filterTabText, filter === 'all' && styles.filterTabTextActive]}>
              All ({metrics.total})
            </Text>
          </Pressable>

          <Pressable
            style={[styles.filterTab, filter === 'pending' && styles.filterTabActive]}
            onPress={() => setFilter('pending')}
          >
            <Text style={[styles.filterTabText, filter === 'pending' && styles.filterTabTextActive]}>
              Pending ({metrics.pending})
            </Text>
          </Pressable>

          <Pressable
            style={[styles.filterTab, filter === 'conflict' && styles.filterTabActive]}
            onPress={() => setFilter('conflict')}
          >
            <Text style={[styles.filterTabText, filter === 'conflict' && styles.filterTabTextActive]}>
              Conflicts ({metrics.conflict})
            </Text>
          </Pressable>

          <Pressable
            style={[styles.filterTab, filter === 'failed' && styles.filterTabActive]}
            onPress={() => setFilter('failed')}
          >
            <Text style={[styles.filterTabText, filter === 'failed' && styles.filterTabTextActive]}>
              Failed ({metrics.failed})
            </Text>
          </Pressable>
        </View>

        {/* Draft List */}
        {loading && !refreshing ? (
          <View style={styles.loaderWrap}>
            <LoadingIndicator size="large" />
            <Text style={styles.loaderText}>Accessing secure local draft store...</Text>
          </View>
        ) : filteredDrafts.length === 0 ? (
          <Empty
            icon="shield"
            title="No Local Drafts Found"
            detail={
              filter === 'conflict'
                ? 'No concurrency conflicts detected. All edits align with server revisions.'
                : filter === 'pending'
                ? 'No drafts are currently waiting to synchronize.'
                : 'Supported clinical notes, assessments, and forms are automatically stored here when offline.'
            }
          />
        ) : (
          <View style={styles.draftList}>
            {filteredDrafts.map((draft) => {
              const entityInfo = ENTITY_TITLES[draft.entityType] || {
                title: 'Clinical Form Draft',
                icon: 'file-text',
              };

              let badgeStatus = 'pending';
              let badgeLabel = 'Waiting to Sync';
              if (draft.status === 'SYNCED') {
                badgeStatus = 'active';
                badgeLabel = 'Synchronised';
              } else if (draft.status === 'CONFLICT') {
                badgeStatus = 'flagged';
                badgeLabel = 'Conflict — Review Required';
              } else if (draft.status === 'FAILED') {
                badgeStatus = 'flagged';
                badgeLabel = 'Sync Failed';
              } else if (draft.status === 'SYNCING') {
                badgeStatus = 'pending';
                badgeLabel = 'Synchronising...';
              } else if (draft.status === 'LOCAL_ONLY') {
                badgeStatus = 'inactive';
                badgeLabel = 'Saved on Device';
              }

              const isBusy = busyActionId === draft.localDraftId;

              return (
                <Card key={draft.localDraftId} style={styles.draftCard}>
                  <View style={styles.draftHeader}>
                    <View style={styles.draftTitleWrap}>
                      <View style={styles.entityIconCircle}>
                        <Icon name={entityInfo.icon} size={18} color={colors.primary} />
                      </View>
                      <View style={styles.draftTitleTexts}>
                        <Text style={styles.draftTitle}>{entityInfo.title}</Text>
                        <Text style={styles.draftKey}>
                          Scope: {draft.entityKey} • Rev #{draft.localVersion}
                        </Text>
                      </View>
                    </View>
                    <StatusBadge status={badgeStatus} label={badgeLabel} />
                  </View>

                  {/* Conflict Notice */}
                  {draft.status === 'CONFLICT' && (
                    <View style={styles.conflictBanner}>
                      <Icon name="alert-triangle" size={16} color={colors.error} />
                      <Text style={styles.conflictBannerText}>
                        Server record was updated by another session. Review differences before deciding which
                        version to retain.
                      </Text>
                    </View>
                  )}

                  {/* Error Notice */}
                  {draft.status === 'FAILED' && draft.errorMessage && (
                    <View style={styles.errorBanner}>
                      <Icon name="alert-circle" size={16} color={colors.error} />
                      <Text style={styles.errorBannerText}>{draft.errorMessage}</Text>
                    </View>
                  )}

                  {/* Meta Timestamps */}
                  <View style={styles.metaRow}>
                    <Text style={styles.metaText}>
                      Edited: {new Date(draft.updatedAt).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}
                    </Text>
                    {draft.sourceRecordVersion && (
                      <Text style={styles.metaText}>Base: {draft.sourceRecordVersion.slice(0, 16)}</Text>
                    )}
                  </View>

                  <Divider style={styles.cardDivider} />

                  {/* Actions */}
                  <View style={styles.cardActions}>
                    <Button
                      label="Discard"
                      variant="ghost"
                      size="small"
                      fullWidth={false}
                      disabled={isBusy}
                      onPress={() => setDiscardTarget(draft)}
                    />

                    <View style={styles.actionButtonsRight}>
                      {draft.status === 'CONFLICT' ? (
                        <Button
                          label="Review Conflict"
                          variant="destructive"
                          size="small"
                          fullWidth={false}
                          loading={loadingConflict || isBusy}
                          onPress={() => openConflictModal(draft)}
                        />
                      ) : draft.status === 'FAILED' || draft.status === 'PENDING_SYNC' ? (
                        <Button
                          label="Sync Now"
                          variant="outline"
                          size="small"
                          fullWidth={false}
                          loading={isBusy}
                          onPress={() => handleRetry(draft)}
                        />
                      ) : null}
                    </View>
                  </View>
                </Card>
              );
            })}
          </View>
        )}
      </ScrollView>

      {/* Conflict Resolution BottomSheet */}
      {selectedConflictDraft && (
        <BottomSheet
          visible={!!selectedConflictDraft}
          onClose={() => setSelectedConflictDraft(null)}
          title="Review Version Conflict"
        >
          <View style={styles.conflictModalBody}>
            <View style={styles.conflictExplainer}>
              <Icon name="alert-triangle" size={18} color={colors.warning} />
              <Text style={styles.conflictExplainerText}>
                This clinical record was modified by another session or user while this device was offline.
                Please inspect both versions and decide how to proceed. Conflicting records are never merged
                automatically.
              </Text>
            </View>

            <View style={styles.versionColumns}>
              {/* Local Version */}
              <Card style={styles.versionCard}>
                <View style={styles.versionHeader}>
                  <Tag tone="teal">Your Local Draft</Tag>
                  <Text style={styles.versionTime}>
                    {new Date(selectedConflictDraft.updatedAt).toLocaleTimeString()}
                  </Text>
                </View>
                <ScrollView style={styles.snapshotScroll}>
                  <Text style={styles.snapshotText}>
                    {JSON.stringify(selectedConflictDraft.payload, null, 2)}
                  </Text>
                </ScrollView>
              </Card>

              {/* Server Version */}
              <Card style={styles.versionCard}>
                <View style={styles.versionHeader}>
                  <Tag tone="neutral">Current Server Version</Tag>
                  <Text style={styles.versionTime}>
                    {selectedConflictDraft.serverVersion
                      ? new Date(selectedConflictDraft.serverVersion).toLocaleTimeString()
                      : 'Server Record'}
                  </Text>
                </View>
                <ScrollView style={styles.snapshotScroll}>
                  <Text style={styles.snapshotText}>
                    {JSON.stringify(selectedConflictDraft.serverSnapshot || { message: 'Server record changed' }, null, 2)}
                  </Text>
                </ScrollView>
              </Card>
            </View>

            <View style={styles.conflictActions}>
              <Button
                label="Accept Server Version"
                variant="outline"
                loading={busyActionId === selectedConflictDraft.localDraftId}
                onPress={() => handleResolveConflict('accept_server')}
                style={styles.conflictBtn}
              />
              <Button
                label="Keep My Local Version"
                variant="primary"
                loading={busyActionId === selectedConflictDraft.localDraftId}
                onPress={() => handleResolveConflict('keep_local')}
                style={styles.conflictBtn}
              />
            </View>
          </View>
        </BottomSheet>
      )}

      {/* Discard Confirmation Dialog */}
      <ConfirmationDialog
        visible={!!discardTarget}
        title="Discard Offline Draft?"
        message="This permanently deletes the local un-synchronized draft from this device. This action cannot be undone."
        confirmLabel="Discard Draft"
        cancelLabel="Keep Draft"
        destructive
        loading={busyActionId === discardTarget?.localDraftId}
        onConfirm={handleConfirmDiscard}
        onCancel={() => setDiscardTarget(null)}
      />
    </Screen>
  );
}

const styles = StyleSheet.create({
  screen: {
    flex: 1,
    backgroundColor: colors.background,
  },
  container: {
    padding: space.lg,
    paddingBottom: space.huge,
  },
  desktopContainer: {
    maxWidth: 960,
    width: '100%',
    alignSelf: 'center',
  },
  statusCard: {
    padding: space.md,
    marginBottom: space.lg,
  },
  statusHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.md,
  },
  statusLeft: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    flex: 1,
    minWidth: 240,
  },
  statusIconWrap: {
    width: 40,
    height: 40,
    borderRadius: radius.full,
    alignItems: 'center',
    justifyContent: 'center',
  },
  statusIconOnline: {
    backgroundColor: colors.successPale,
  },
  statusIconOffline: {
    backgroundColor: colors.warningPale,
  },
  statusIconUnreachable: {
    backgroundColor: colors.errorPale,
  },
  statusTitle: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  statusSub: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 2,
  },
  metricsGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginBottom: space.lg,
  },
  metricCard: {
    flex: 1,
    minWidth: 140,
    padding: space.md,
    alignItems: 'center',
  },
  metricCardWarning: {
    borderLeftWidth: 3,
    borderLeftColor: colors.warning,
  },
  metricCardError: {
    borderLeftWidth: 3,
    borderLeftColor: colors.error,
  },
  metricValue: {
    ...typographyStyles.pageTitle,
    color: colors.textPrimary,
  },
  metricLabel: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    textAlign: 'center',
    marginTop: 2,
  },
  filterTabs: {
    flexDirection: 'row',
    gap: space.sm,
    marginBottom: space.lg,
    flexWrap: 'wrap',
  },
  filterTab: {
    paddingVertical: space.sm,
    paddingHorizontal: space.md,
    borderRadius: radius.md,
    backgroundColor: colors.surfaceMuted,
  },
  filterTabActive: {
    backgroundColor: colors.surface,
    borderWidth: 1,
    borderColor: colors.primary,
  },
  filterTabText: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    fontWeight: '500',
  },
  filterTabTextActive: {
    color: colors.primary,
    fontWeight: '700',
  },
  loaderWrap: {
    padding: space.huge,
    alignItems: 'center',
    justifyContent: 'center',
  },
  loaderText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: space.md,
  },
  draftList: {
    gap: space.md,
  },
  draftCard: {
    padding: space.lg,
  },
  draftHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  draftTitleWrap: {
    flexDirection: 'row',
    gap: space.md,
    flex: 1,
  },
  entityIconCircle: {
    width: 36,
    height: 36,
    borderRadius: radius.md,
    backgroundColor: colors.surfaceMuted,
    alignItems: 'center',
    justifyContent: 'center',
  },
  draftTitleTexts: {
    flex: 1,
  },
  draftTitle: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  draftKey: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 2,
  },
  conflictBanner: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    backgroundColor: colors.errorPale,
    padding: space.md,
    borderRadius: radius.md,
    marginTop: space.md,
  },
  conflictBannerText: {
    ...typographyStyles.caption,
    color: colors.error,
    flex: 1,
    fontWeight: '600',
  },
  errorBanner: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    backgroundColor: colors.errorPale,
    padding: space.sm,
    borderRadius: radius.sm,
    marginTop: space.sm,
  },
  errorBannerText: {
    ...typographyStyles.caption,
    color: colors.error,
    flex: 1,
  },
  metaRow: {
    flexDirection: 'row',
    gap: space.lg,
    marginTop: space.md,
  },
  metaText: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
  cardDivider: {
    marginVertical: space.md,
  },
  cardActions: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  actionButtonsRight: {
    flexDirection: 'row',
    gap: space.sm,
  },
  conflictModalBody: {
    padding: space.sm,
    gap: space.md,
  },
  conflictExplainer: {
    flexDirection: 'row',
    gap: space.sm,
    backgroundColor: colors.warningPale,
    padding: space.md,
    borderRadius: radius.md,
  },
  conflictExplainerText: {
    ...typographyStyles.caption,
    color: colors.warning,
    flex: 1,
    lineHeight: 18,
  },
  versionColumns: {
    flexDirection: 'row',
    gap: space.sm,
    flexWrap: 'wrap',
  },
  versionCard: {
    flex: 1,
    minWidth: 260,
    padding: space.md,
  },
  versionHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.sm,
  },
  versionTime: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
  snapshotScroll: {
    maxHeight: 180,
    backgroundColor: colors.surfaceMuted,
    padding: space.sm,
    borderRadius: radius.sm,
  },
  snapshotText: {
    fontFamily: 'monospace',
    fontSize: 11,
    color: colors.textPrimary,
  },
  conflictActions: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.sm,
  },
  conflictBtn: {
    minWidth: 150,
  },
});
