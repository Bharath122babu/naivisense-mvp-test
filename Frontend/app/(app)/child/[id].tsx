import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { RefreshControl, StyleSheet, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { ApiError } from '../../../src/api/client';
import { data } from '../../../src/data/repositories';
import type {
  AlertItem,
  AssessmentRecord,
  Child,
  ChildSnapshot,
  ClinicalReview,
  Concern,
  GoalItem,
  Session,
  VideoItem,
} from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import { useSafeBack } from '../../../src/navigation/back';
import { colors, space } from '../../../src/theme/tokens';
import {
  Button,
  EmptyState,
  ErrorState,
  PageHeader,
  Screen,
  SkeletonPlaceholder,
} from '../../../src/components/Ui';
import { ChildProgressTab } from '../../../src/components/ChildProgressTab';
import {
  ChildAssessmentsTab,
  ChildDietTab,
  ChildGoalsTab,
  ChildHomePlansTab,
  ChildMediaTab,
  ChildObservationsAlertsTab,
  ChildOverviewTab,
  ChildProfileHeader,
  ChildSectionNav,
  ChildSessionsTab,
  ChildTodayTab,
  getChildProfileCapabilities,
  isValidObjectId,
  type ChildTabId,
} from '../../../src/components/child';

function optional404<T>(load: () => Promise<T>): Promise<T | null> {
  return load().catch((error: unknown) => {
    if (error instanceof ApiError && error.status === 404) return null;
    throw error;
  });
}

/**
 * Multi-role Clinical Child Profile & Care Coordination Workspace (`/(app)/child/[id]`).
 * Enforces strict RBAC visibility, zero cross-role leaked endpoints, and domain-accurate clinical sub-workspaces.
 */
export default function ChildProfileScreen() {
  const params = useLocalSearchParams<{ id?: string | string[]; tab?: string | string[] }>();
  const rawId = Array.isArray(params.id) ? params.id[0] : params.id;
  const rawTab = Array.isArray(params.tab) ? params.tab[0] : params.tab;
  const requestedTab = typeof rawTab === 'string' ? rawTab.trim() : '';
  const id = typeof rawId === 'string' ? rawId.trim() : '';
  const validId = isValidObjectId(id);

  const router = useRouter();
  const goBack = useSafeBack();
  const role = useAuth().state.user?.role;

  const caps = useMemo(() => getChildProfileCapabilities(role), [role]);
  const canLoad = validId && caps.canAccessChildProfile;

  const [selectedTab, setSelectedTab] = useState<ChildTabId>('overview');
  const [refreshing, setRefreshing] = useState(false);

  useEffect(() => {
    if (requestedTab && caps.tabs.some((tab) => tab.id === requestedTab)) {
      setSelectedTab(requestedTab as ChildTabId);
      return;
    }
    setSelectedTab('overview');
  }, [id, requestedTab, caps.tabs]);

  useEffect(() => {
    if (caps.tabs.length > 0 && !caps.tabs.some((tab) => tab.id === selectedTab)) {
      setSelectedTab(caps.tabs[0]!.id);
    }
  }, [caps.tabs, selectedTab]);

  const activeTab: ChildTabId = caps.tabs.some((tab) => tab.id === selectedTab)
    ? selectedTab
    : caps.tabs[0]?.id ?? 'overview';

  const child = useRemote<Child | null>(
    () => (canLoad ? data.children.one(id) : Promise.resolve(null)),
    [id, canLoad]
  );

  const snapshot = useRemote<ChildSnapshot | null>(
    () => (canLoad ? optional404(() => data.children.snapshot(id)) : Promise.resolve(null)),
    [id, canLoad]
  );

  const sessions = useRemote<Session[]>(
    () => (canLoad ? data.sessions.list(id) : Promise.resolve([])),
    [id, canLoad]
  );

  const pendingAttendance = useRemote<Session[]>(
    () =>
      canLoad && role === 'parent'
        ? optional404(() => data.sessions.pending(id)).then((rows) => rows ?? [])
        : Promise.resolve([]),
    [id, canLoad, role]
  );

  const assessments = useRemote<AssessmentRecord[]>(
    () => (canLoad ? data.care.assessment(id) : Promise.resolve([])),
    [id, canLoad]
  );

  const goals = useRemote<GoalItem[]>(
    () => (canLoad ? data.care.goals(id) : Promise.resolve([])),
    [id, canLoad]
  );

  const reviews = useRemote<ClinicalReview[]>(
    () => (canLoad ? data.reviews.list(id) : Promise.resolve([])),
    [id, canLoad]
  );

  const concerns = useRemote<Concern[]>(
    () => (canLoad ? data.concerns.list(id) : Promise.resolve([])),
    [id, canLoad]
  );

  const alerts = useRemote<AlertItem[]>(
    () => (canLoad ? data.alerts.list(id) : Promise.resolve([])),
    [id, canLoad]
  );

  const videos = useRemote<VideoItem[]>(
    () => (canLoad ? data.videos.list(id) : Promise.resolve([])),
    [id, canLoad]
  );

  const reloadAll = useCallback(async () => {
    if (!canLoad) return;
    setRefreshing(true);
    try {
      await Promise.allSettled([
        child.reload(),
        snapshot.reload(),
        sessions.reload(),
        ...(role === 'parent' ? [pendingAttendance.reload()] : []),
        assessments.reload(),
        goals.reload(),
        reviews.reload(),
        concerns.reload(),
        alerts.reload(),
        videos.reload(),
      ]);
    } finally {
      setRefreshing(false);
    }
  }, [
    canLoad,
    role,
    child.reload,
    snapshot.reload,
    sessions.reload,
    pendingAttendance.reload,
    assessments.reload,
    goals.reload,
    reviews.reload,
    concerns.reload,
    alerts.reload,
    videos.reload,
  ]);

  const reloadSnapshotAndActivity = useCallback(async () => {
    if (!canLoad) return;
    await Promise.allSettled([
      snapshot.reload(),
      sessions.reload(),
      ...(role === 'parent' ? [pendingAttendance.reload()] : []),
      goals.reload(),
      reviews.reload(),
      concerns.reload(),
      alerts.reload(),
    ]);
  }, [
    canLoad,
    role,
    snapshot.reload,
    sessions.reload,
    pendingAttendance.reload,
    goals.reload,
    reviews.reload,
    concerns.reload,
    alerts.reload,
  ]);

  const navBadges = useMemo<Partial<Record<ChildTabId, number>>>(() => {
    const openAlerts = (alerts.data ?? []).filter(
      (a) => a.status === 'open' || a.status === 'seen' || a.status === 'in_progress'
    ).length;
    const openConcerns = (concerns.data ?? []).filter(
      (c) => c.status === 'open' || c.status === 'in_progress'
    ).length;
    const obsAlertsTotal = openAlerts + openConcerns;
    const todayPending = role === 'parent' ? (pendingAttendance.data?.length ?? 0) : 0;

    return {
      ...(todayPending > 0 ? { today: todayPending } : {}),
      ...(obsAlertsTotal > 0 ? { observations_alerts: obsAlertsTotal } : {}),
    };
  }, [alerts.data, concerns.data, pendingAttendance.data, role]);

  const openReport = useCallback(() => {
    router.push({ pathname: '/(app)/report/[id]', params: { id } });
  }, [router, id]);

  const openEditIntake = useCallback(() => {
    router.push({ pathname: '/(app)/child/new', params: { id } });
  }, [router, id]);

  const openAdminReport = useCallback(() => {
    router.push({ pathname: '/(app)/admin-child/[id]', params: { id } });
  }, [router, id]);

  const openSession = useCallback(
    (sessionId: string) => {
      router.push({ pathname: '/(app)/session/[id]', params: { id: sessionId } });
    },
    [router]
  );

  const scheduleSession = useCallback(() => {
    router.push('/(app)/session/new');
  }, [router]);

  const openAssessment = useCallback(
    (assessmentId: string) => {
      router.push({ pathname: '/(app)/assessment/[id]', params: { id: assessmentId } });
    },
    [router]
  );

  const startAssessment = useCallback(() => {
    router.push({ pathname: '/(app)/assessment/new', params: { childId: id } });
  }, [router, id]);

  const openNewDiet = useCallback(() => {
    router.push({ pathname: '/(app)/diet/new', params: { childId: id } });
  }, [router, id]);

  const openDietRequests = useCallback(() => {
    router.push({ pathname: '/(app)/diet/requests', params: { childId: id } });
  }, [router, id]);

  const openConcernsQueue = useCallback(() => {
    router.push({ pathname: '/(app)/concerns', params: { childId: id } });
  }, [router, id]);

  const openVideo = useCallback(
    (videoId: string) => {
      router.push({ pathname: '/(app)/video/[id]', params: { id: videoId } });
    },
    [router]
  );

  const uploadVideo = useCallback(() => {
    router.push({ pathname: '/(app)/videos', params: { childId: id } });
  }, [router, id]);

  if (!caps.canAccessChildProfile) {
    return (
      <Screen>
        <PageHeader
          title="Child Care Record"
          subtitle="Clinical Access Restricted"
          onBack={goBack}
        />
        <View style={localStyles.stateWrap}>
          <EmptyState
            icon="shield"
            title="Clinical workspace restricted to centre care roles"
            detail="Platform administrators manage centre onboarding and approvals rather than individual child clinical charts."
          />
          <Button label="Back to Workspace" variant="secondary" onPress={goBack} />
        </View>
      </Screen>
    );
  }

  if (!validId) {
    return (
      <Screen>
        <PageHeader
          title="Child Care Record"
          subtitle="Invalid identifier"
          onBack={goBack}
        />
        <View style={localStyles.stateWrap}>
          <ErrorState
            title="Invalid child identifier"
            message="The requested child profile reference is malformed or missing."
            onRetry={goBack}
            retryLabel="Go Back"
          />
        </View>
      </Screen>
    );
  }

  const headerTitle = child.data?.name || 'Child Profile';
  const headerSubtitle =
    role === 'parent' ? 'Family Care & Daily Activities' : 'Clinical Care Record';

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={refreshing}
          onRefresh={() => void reloadAll()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader title={headerTitle} subtitle={headerSubtitle} onBack={goBack} />

      {child.loading && !child.data ? (
        <View style={localStyles.skeletonStack}>
          <SkeletonPlaceholder variant="card" />
          <SkeletonPlaceholder variant="card" />
          <SkeletonPlaceholder variant="card" />
        </View>
      ) : child.error && !child.data ? (
        <ErrorState
          title="Could not load child record"
          message={child.error}
          onRetry={() => void reloadAll()}
        />
      ) : !child.data ? (
        <EmptyState
          icon="user"
          title="Child profile unavailable"
          detail="This clinical record could not be found or you do not have centre authorization to view it."
        />
      ) : (
        <View style={localStyles.workspace}>
          <ChildProfileHeader
            child={child.data}
            caps={caps}
            goals={goals.data}
            onOpenReport={openReport}
            onEditIntake={caps.canEditChildIntake ? openEditIntake : undefined}
            onOpenAdminReport={caps.canOpenAdminReport ? openAdminReport : undefined}
          />

          <ChildSectionNav
            tabs={caps.tabs}
            activeTab={activeTab}
            onSelect={setSelectedTab}
            badges={navBadges}
          />

          <View style={localStyles.tabContent}>
            {activeTab === 'overview' ? (
              <ChildOverviewTab
                child={child.data}
                role={role}
                caps={caps}
                snapshot={snapshot.data}
                sessions={sessions.data}
                pendingAttendance={pendingAttendance.data}
                goals={goals.data}
                reviews={reviews.data}
                concerns={concerns.data}
                alerts={alerts.data}
                assessments={assessments.data}
                onSelectTab={setSelectedTab}
                onOpenSession={openSession}
                onOpenAssessment={openAssessment}
              />
            ) : null}

            {activeTab === 'today' ? (
              <ChildTodayTab
                childId={id}
                onOpenSession={openSession}
                onDataChanged={() => void reloadSnapshotAndActivity()}
              />
            ) : null}

            {activeTab === 'progress' ? (
              <ChildProgressTab
                child={child.data}
                role={role}
                snapshot={snapshot.data}
                goals={goals.data}
              />
            ) : null}

            {activeTab === 'assessments' ? (
              <ChildAssessmentsTab
                assessments={assessments.data}
                loading={assessments.loading}
                error={assessments.error}
                caps={caps}
                role={role}
                onRetry={() => void assessments.reload()}
                onStartAssessment={startAssessment}
                onOpenAssessment={openAssessment}
              />
            ) : null}

            {activeTab === 'sessions' ? (
              <ChildSessionsTab
                sessions={sessions.data}
                pendingAttendance={pendingAttendance.data}
                loading={sessions.loading}
                error={sessions.error}
                caps={caps}
                role={role}
                onRetry={() => void sessions.reload()}
                onScheduleSession={scheduleSession}
                onOpenSession={openSession}
                onGoToToday={role === 'parent' ? () => setSelectedTab('today') : undefined}
              />
            ) : null}

            {activeTab === 'home_plan' ? (
              <ChildHomePlansTab
                child={child.data}
                caps={caps}
                onOpenToday={role === 'parent' ? () => setSelectedTab('today') : undefined}
                onDataChanged={() => void reloadSnapshotAndActivity()}
              />
            ) : null}

            {activeTab === 'diet' ? (
              <ChildDietTab
                child={child.data}
                caps={caps}
                onOpenNewDiet={openNewDiet}
                onOpenDietRequests={openDietRequests}
                onDataChanged={() => void reloadSnapshotAndActivity()}
              />
            ) : null}

            {activeTab === 'goals' ? (
              <ChildGoalsTab
                childId={id}
                caps={caps}
                goals={goals.data}
                loading={goals.loading}
                error={goals.error}
                onRetry={() => void goals.reload()}
                onReload={async () => {
                  await Promise.allSettled([goals.reload(), snapshot.reload()]);
                }}
              />
            ) : null}

            {activeTab === 'observations_alerts' ? (
              <ChildObservationsAlertsTab
                childId={id}
                role={role}
                caps={caps}
                reviews={reviews.data}
                concerns={concerns.data}
                alerts={alerts.data}
                loading={reviews.loading || concerns.loading || alerts.loading}
                error={reviews.error || concerns.error || alerts.error}
                onRetry={() => {
                  void Promise.allSettled([reviews.reload(), concerns.reload(), alerts.reload()]);
                }}
                onReload={async () => {
                  await Promise.allSettled([
                    reviews.reload(),
                    concerns.reload(),
                    alerts.reload(),
                    snapshot.reload(),
                  ]);
                }}
                onOpenConcernsQueue={openConcernsQueue}
              />
            ) : null}

            {activeTab === 'media' ? (
              <ChildMediaTab
                child={child.data}
                caps={caps}
                videos={videos.data}
                loading={videos.loading}
                error={videos.error}
                onRetry={() => void videos.reload()}
                onOpenVideo={openVideo}
                onUploadVideo={uploadVideo}
              />
            ) : null}
          </View>
        </View>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  workspace: {
    gap: space.md,
  },
  tabContent: {
    gap: space.md,
    paddingBottom: space.xl,
  },
  skeletonStack: {
    gap: space.md,
    paddingVertical: space.sm,
  },
  stateWrap: {
    gap: space.md,
    paddingVertical: space.md,
  },
});
