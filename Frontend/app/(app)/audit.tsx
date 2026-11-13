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
import { data } from '../../src/data/repositories';
import { asMessage } from '../../src/api/client';
import {
  recordId,
  type AuditLogItem,
  type ClinicalRevisionItem,
  type RevisionDiffResponse,
  type Child,
} from '../../src/data/domain';
import {
  Action,
  AppHeader,
  BottomSheet,
  Button,
  Card,
  Divider,
  Empty,
  FormField,
  InlineError,
  LoadingIndicator,
  NoticeBanner,
  Screen,
  SearchField,
  SelectField,
  StatusBadge,
  Tag,
  type Tone,
} from '../../src/components/Ui';
import { Icon, type IconName } from '../../src/components/Icons';
import {
  colors,
  space,
  round,
  typography,
  typographyStyles,
  layout,
} from '../../src/theme/tokens';

const TRACKED_RESOURCES = [
  { label: 'Child Profiles (children)', value: 'children' },
  { label: 'Assessments (assessments)', value: 'assessments' },
  { label: 'Sessions (sessions)', value: 'sessions' },
  { label: 'Goals (goals)', value: 'goals' },
  { label: 'Clinical Reviews (reviews)', value: 'reviews' },
  { label: 'Home Plans (home_plans)', value: 'home_plans' },
  { label: 'Diet Plans (diet_plans)', value: 'diet_plans' },
  { label: 'Clinical Concerns (concerns)', value: 'concerns' },
  { label: 'Alerts (alerts)', value: 'alerts' },
  { label: 'Verifications (verifications)', value: 'verifications' },
  { label: 'Payments (payments)', value: 'payments' },
] as const;

function formatTimestamp(isoString?: string | null): string {
  if (!isoString) return '—';
  try {
    const d = new Date(isoString);
    if (Number.isNaN(d.getTime())) return isoString;
    return d.toLocaleString('en-GB', {
      day: '2-digit',
      month: 'short',
      year: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
    });
  } catch {
    return isoString;
  }
}

export default function ClinicalAuditScreen() {
  const { state } = useAuth();
  const user = state.user;
  const userRole = user?.role;
  const goBack = useSafeBack('/(app)/more');
  const { width } = useWindowDimensions();
  const isDesktop = width >= layout.tabletBreakpoint;

  // Tabs: 'logs' | 'revisions'
  const [activeTab, setActiveTab] = useState<'logs' | 'revisions'>('logs');

  // Feedback notifications
  const [feedback, setFeedback] = useState<{ tone: 'teal' | 'warning' | 'info'; message: string } | null>(null);

  // ----------------------------------------------------
  // Tab 1: Audit Log State
  // ----------------------------------------------------
  const [logs, setLogs] = useState<AuditLogItem[]>([]);
  const [logsLoading, setLogsLoading] = useState(false);
  const [logsError, setLogsError] = useState<string | null>(null);
  const [page, setPage] = useState(1);
  const [totalPages, setTotalPages] = useState(1);
  const [totalCount, setTotalCount] = useState(0);
  const [searchQuery, setSearchQuery] = useState('');
  const [selectedActionFilter, setSelectedActionFilter] = useState<string>('all');
  const [expandedLogId, setExpandedLogId] = useState<string | null>(null);

  // ----------------------------------------------------
  // Tab 2: Revision History State
  // ----------------------------------------------------
  const [childrenList, setChildrenList] = useState<Child[]>([]);
  const [selectedResource, setSelectedResource] = useState<string>('children');
  const [targetRecordId, setTargetRecordId] = useState<string>('');
  const [revisions, setRevisions] = useState<ClinicalRevisionItem[]>([]);
  const [revisionsLoading, setRevisionsLoading] = useState(false);
  const [revisionsError, setRevisionsError] = useState<string | null>(null);

  // Diff comparison modal state
  const [diffModalVisible, setDiffModalVisible] = useState(false);
  const [diffData, setDiffData] = useState<RevisionDiffResponse | null>(null);
  const [diffLoading, setDiffLoading] = useState(false);
  const [diffError, setDiffError] = useState<string | null>(null);

  // Restoration workflow modal state
  const [restoreModalVisible, setRestoreModalVisible] = useState(false);
  const [revisionToRestore, setRevisionToRestore] = useState<ClinicalRevisionItem | null>(null);
  const [restoreReason, setRestoreReason] = useState('');
  const [restoreLoading, setRestoreLoading] = useState(false);
  const [restoreError, setRestoreError] = useState<string | null>(null);

  // ----------------------------------------------------
  // Load Audit Logs
  // ----------------------------------------------------
  const fetchAuditLogs = useCallback(
    async (targetPage = 1) => {
      if (userRole === 'parent') return;
      setLogsLoading(true);
      setLogsError(null);
      try {
        const params: Record<string, unknown> = {
          page: targetPage,
          per_page: 15,
        };
        if (selectedActionFilter !== 'all') {
          params.action = selectedActionFilter;
        }
        const res = await data.audit.logs(params);
        setLogs(res.items || []);
        setPage(res.page || 1);
        setTotalPages(res.pages || 1);
        setTotalCount(res.total || 0);
      } catch (err) {
        setLogsError(asMessage(err));
      } finally {
        setLogsLoading(false);
      }
    },
    [userRole, selectedActionFilter]
  );

  // Load children directory for quick picker
  const fetchChildren = useCallback(async () => {
    if (userRole === 'parent') return;
    try {
      const list = await data.children.list();
      setChildrenList(list || []);
      if (!targetRecordId && list && list.length > 0) {
        setTargetRecordId(recordId(list[0]));
      }
    } catch {
      // Non-blocking if children directory fetch fails
    }
  }, [userRole, targetRecordId]);

  useEffect(() => {
    fetchAuditLogs(1);
    fetchChildren();
  }, [fetchAuditLogs, fetchChildren]);

  // ----------------------------------------------------
  // Fetch Revisions for a Selected Entity
  // ----------------------------------------------------
  const fetchRevisions = useCallback(
    async (resource: string, recId: string) => {
      if (!recId.trim()) {
        setRevisionsError('Please specify or select a valid Record ID');
        return;
      }
      setRevisionsLoading(true);
      setRevisionsError(null);
      try {
        const items = await data.audit.revisions(resource, recId.trim());
        setRevisions(items || []);
      } catch (err) {
        setRevisionsError(asMessage(err));
        setRevisions([]);
      } finally {
        setRevisionsLoading(false);
      }
    },
    []
  );

  // ----------------------------------------------------
  // Open Diff Comparison
  // ----------------------------------------------------
  const handleOpenDiff = async (revId: string, compareWithRevId?: string) => {
    setDiffModalVisible(true);
    setDiffLoading(true);
    setDiffError(null);
    try {
      const diffResult = await data.audit.diff(
        selectedResource,
        targetRecordId.trim(),
        revId,
        compareWithRevId
      );
      setDiffData(diffResult);
    } catch (err) {
      setDiffError(asMessage(err));
      setDiffData(null);
    } finally {
      setDiffLoading(false);
    }
  };

  // ----------------------------------------------------
  // Execute Safe Restoration
  // ----------------------------------------------------
  const handleExecuteRestore = async () => {
    if (!revisionToRestore) return;
    if (!restoreReason || restoreReason.trim().length < 5) {
      setRestoreError('A clinical justification of at least 5 characters is mandatory.');
      return;
    }

    setRestoreLoading(true);
    setRestoreError(null);
    try {
      const res = await data.audit.restore(
        selectedResource,
        targetRecordId.trim(),
        revisionToRestore.id,
        restoreReason.trim()
      );
      setRestoreModalVisible(false);
      setRevisionToRestore(null);
      setRestoreReason('');
      setFeedback({
        tone: 'teal',
        message: `Successfully restored record to revision ${res.revision_id.slice(0, 8)}: ${res.restored_fields.join(', ')}`,
      });
      // Refresh revisions and logs
      fetchRevisions(selectedResource, targetRecordId.trim());
      fetchAuditLogs(1);
    } catch (err) {
      setRestoreError(asMessage(err));
    } finally {
      setRestoreLoading(false);
    }
  };

  // Filtered audit logs for search box
  const filteredLogs = useMemo(() => {
    if (!searchQuery.trim()) return logs;
    const q = searchQuery.toLowerCase();
    return logs.filter((item) => {
      return (
        item.action.toLowerCase().includes(q) ||
        item.actor_name.toLowerCase().includes(q) ||
        item.actor_role.toLowerCase().includes(q) ||
        (item.entity_type && item.entity_type.toLowerCase().includes(q)) ||
        (item.target_id && item.target_id.toLowerCase().includes(q)) ||
        (item.request_id && item.request_id.toLowerCase().includes(q))
      );
    });
  }, [logs, searchQuery]);

  // Restrict access for parents
  if (userRole === 'parent') {
    return (
      <Screen style={auditStyles.screen}>
        <AppHeader title="Clinical Audit & History" onBack={goBack} />
        <View style={auditStyles.restrictedContainer}>
          <NoticeBanner
            tone="warning"
            title="Access Restricted"
            message="Audit trails and clinical revision records are restricted to authorized clinicians, center administrators, and supervisory staff."
          />
          <View style={{ marginTop: space.lg, width: '100%', maxWidth: 280 }}>
            <Button label="Return to Home" onPress={goBack} variant="primary" />
          </View>
        </View>
      </Screen>
    );
  }

  return (
    <Screen style={auditStyles.screen}>
      <AppHeader
        title="Audit & Revision History"
        subtitle="Clinical Record Trail, Integrity & Restore"
        onBack={goBack}
      />

      <ScrollView
        contentContainerStyle={auditStyles.scrollContent}
        refreshControl={
          <RefreshControl
            refreshing={logsLoading || revisionsLoading}
            onRefresh={() => {
              if (activeTab === 'logs') fetchAuditLogs(page);
              else fetchRevisions(selectedResource, targetRecordId);
            }}
            tintColor={colors.accent}
          />
        }
      >
        {feedback ? (
          <View style={auditStyles.bannerSpacing}>
            <NoticeBanner
              tone={feedback.tone}
              title="Audit Action Complete"
              message={feedback.message}
            />
          </View>
        ) : null}

        {/* Tab Navigation Segmented Bar */}
        <View style={auditStyles.tabBar}>
          <Pressable
            accessibilityRole="tab"
            accessibilityState={{ selected: activeTab === 'logs' }}
            onPress={() => setActiveTab('logs')}
            style={[
              auditStyles.tabButton,
              activeTab === 'logs' && auditStyles.tabButtonActive,
            ]}
          >
            <Icon
              name="shield"
              size={18}
              color={activeTab === 'logs' ? colors.accent : colors.textSecondary}
            />
            <Text
              style={[
                auditStyles.tabText,
                activeTab === 'logs' && auditStyles.tabTextActive,
              ]}
            >
              Audit Trail ({totalCount})
            </Text>
          </Pressable>

          <Pressable
            accessibilityRole="tab"
            accessibilityState={{ selected: activeTab === 'revisions' }}
            onPress={() => {
              setActiveTab('revisions');
              if (targetRecordId && revisions.length === 0) {
                fetchRevisions(selectedResource, targetRecordId);
              }
            }}
            style={[
              auditStyles.tabButton,
              activeTab === 'revisions' && auditStyles.tabButtonActive,
            ]}
          >
            <Icon
              name="clock"
              size={18}
              color={activeTab === 'revisions' ? colors.accent : colors.textSecondary}
            />
            <Text
              style={[
                auditStyles.tabText,
                activeTab === 'revisions' && auditStyles.tabTextActive,
              ]}
            >
              Record Version History & Diff
            </Text>
          </Pressable>
        </View>

        {/* ========================================================================= */}
        {/* TAB 1: AUDIT TRAIL LOGS                                                   */}
        {/* ========================================================================= */}
        {activeTab === 'logs' ? (
          <View style={auditStyles.tabContainer}>
            {/* Filter Bar */}
            <Card style={auditStyles.filterCard}>
              <View style={[auditStyles.filterRow, isDesktop && auditStyles.filterRowDesktop]}>
                <View style={{ flex: 2 }}>
                  <SearchField
                    value={searchQuery}
                    onChangeText={setSearchQuery}
                    placeholder="Search by action, actor, target ID..."
                  />
                </View>
                <View style={{ flex: 1, minWidth: 160 }}>
                  <SelectField
                    label="Action Type"
                    value={selectedActionFilter}
                    onSelect={(val: string) => {
                      setSelectedActionFilter(val);
                      fetchAuditLogs(1);
                    }}
                    options={[
                      { label: 'All Operations', value: 'all' },
                      { label: 'Creates (.created)', value: 'create' },
                      { label: 'Updates (.updated)', value: 'update' },
                      { label: 'Restores (.restored)', value: 'restored' },
                      { label: 'Deletes (.deleted)', value: 'delete' },
                      { label: 'Logins (auth.login)', value: 'user.login' },
                    ]}
                  />
                </View>
              </View>
            </Card>

            {/* Error state */}
            {logsError ? (
              <View style={auditStyles.errorSpacing}>
                <InlineError message={logsError} />
                <Action
                  label="Retry"
                  onPress={() => fetchAuditLogs(page)}
                  secondary
                  compact
                  icon="refresh"
                  style={{ alignSelf: 'flex-start', marginTop: space.xs }}
                />
              </View>
            ) : null}

            {/* Loading indicator */}
            {logsLoading && logs.length === 0 ? (
              <LoadingIndicator message="Fetching encrypted audit events..." />
            ) : null}

            {/* Empty state */}
            {!logsLoading && filteredLogs.length === 0 ? (
              <Empty
                title="No Audit Events Found"
                detail="There are no recorded audit log entries matching your current filters."
                actionLabel="Refresh Logs"
                onAction={() => fetchAuditLogs(1)}
              />
            ) : null}

            {/* Timeline of Audit Events */}
            <View style={auditStyles.timelineList}>
              {filteredLogs.map((logItem) => {
                const isExpanded = expandedLogId === logItem.id;
                const isRestore = logItem.action.includes('restored');
                const isDelete = logItem.action.includes('delete') || logItem.action.includes('deactivated');
                const isCreate = logItem.action.includes('created') || logItem.action.includes('registered');

                let badgeTone: 'success' | 'warning' | 'error' | 'info' | 'clinical' = 'info';
                if (isRestore) badgeTone = 'clinical';
                else if (isCreate) badgeTone = 'success';
                else if (isDelete) badgeTone = 'warning';

                const outcomeTone: Tone = logItem.outcome === 'success' ? 'teal' : 'red';

                return (
                  <Card key={logItem.id} style={auditStyles.auditCard}>
                    <View style={auditStyles.auditHeaderRow}>
                      <View style={auditStyles.actionBadgeGroup}>
                        <StatusBadge
                          status={badgeTone}
                          label={logItem.action}
                        />
                        <Tag tone={outcomeTone} size="compact">
                          {logItem.outcome.toUpperCase()}
                        </Tag>
                      </View>
                      <Text style={auditStyles.timestampText}>
                        {formatTimestamp(logItem.timestamp)}
                      </Text>
                    </View>

                    <View style={auditStyles.auditActorRow}>
                      <View style={auditStyles.actorIdentity}>
                        <Icon name="user" size={14} color={colors.textSecondary} />
                        <Text style={auditStyles.actorNameText}>{logItem.actor_name}</Text>
                        <Tag tone="neutral" size="compact">
                          {logItem.actor_role}
                        </Tag>
                      </View>

                      {logItem.target_id ? (
                        <View style={auditStyles.targetIdentity}>
                          <Text style={auditStyles.metaLabel}>Target:</Text>
                          <Text style={auditStyles.metaValue} numberOfLines={1}>
                            {logItem.entity_type ? `${logItem.entity_type}/` : ''}
                            {logItem.target_id.slice(0, 12)}
                          </Text>
                        </View>
                      ) : null}
                    </View>

                    {/* Toggle details payload */}
                    <View style={auditStyles.cardFooterAction}>
                      <Pressable
                        onPress={() => setExpandedLogId(isExpanded ? null : logItem.id)}
                        style={auditStyles.expandButton}
                      >
                        <Text style={auditStyles.expandButtonText}>
                          {isExpanded ? 'Hide Details' : 'View Audit Event Details'}
                        </Text>
                        <Icon
                          name={isExpanded ? 'chevron-up' : 'chevron-down'}
                          size={14}
                          color={colors.accent}
                        />
                      </Pressable>
                    </View>

                    {isExpanded ? (
                      <View style={auditStyles.detailsContainer}>
                        <Divider spacing="sm" />
                        <View style={auditStyles.detailsGrid}>
                          <Text style={auditStyles.detailCodeKey}>
                            Event ID: <Text style={auditStyles.detailCodeVal}>{logItem.id}</Text>
                          </Text>
                          {logItem.request_id ? (
                            <Text style={auditStyles.detailCodeKey}>
                              Request ID: <Text style={auditStyles.detailCodeVal}>{logItem.request_id}</Text>
                            </Text>
                          ) : null}
                          <Text style={auditStyles.detailCodeKey}>
                            Centre ID: <Text style={auditStyles.detailCodeVal}>{logItem.center_id}</Text>
                          </Text>
                        </View>
                        <Text style={auditStyles.detailsPayloadTitle}>
                          Event Payload (Redacted & Sanitized):
                        </Text>
                        <View style={auditStyles.jsonContainer}>
                          <Text style={auditStyles.jsonText}>
                            {JSON.stringify(logItem.details, null, 2)}
                          </Text>
                        </View>
                      </View>
                    ) : null}
                  </Card>
                );
              })}
            </View>

            {/* Pagination controls */}
            {totalPages > 1 ? (
              <View style={auditStyles.paginationRow}>
                <Action
                  label="Previous"
                  onPress={() => {
                    if (page > 1) fetchAuditLogs(page - 1);
                  }}
                  secondary
                  compact
                  disabled={page <= 1 || logsLoading}
                />
                <Text style={auditStyles.pageIndicatorText}>
                  Page {page} of {totalPages}
                </Text>
                <Action
                  label="Next"
                  onPress={() => {
                    if (page < totalPages) fetchAuditLogs(page + 1);
                  }}
                  secondary
                  compact
                  disabled={page >= totalPages || logsLoading}
                />
              </View>
            ) : null}
          </View>
        ) : null}

        {/* ========================================================================= */}
        {/* TAB 2: RECORD VERSION HISTORY & DIFF                                      */}
        {/* ========================================================================= */}
        {activeTab === 'revisions' ? (
          <View style={auditStyles.tabContainer}>
            {/* Entity Selector Box */}
            <Card style={auditStyles.entitySelectCard}>
              <Text style={auditStyles.sectionHeadingText}>Select Clinical Record</Text>
              <Text style={auditStyles.sectionSubheadingText}>
                Inspect historical snapshots, view field-by-field diffs, or safely restore prior states.
              </Text>

              <View style={[auditStyles.selectGrid, isDesktop && auditStyles.selectGridDesktop]}>
                <View style={{ flex: 1 }}>
                  <SelectField
                    label="Resource Entity Type"
                    value={selectedResource}
                    onSelect={(val: string) => {
                      setSelectedResource(val);
                      setRevisions([]);
                    }}
                    options={TRACKED_RESOURCES}
                  />
                </View>

                {selectedResource === 'children' && childrenList.length > 0 ? (
                  <View style={{ flex: 1 }}>
                    <SelectField
                      label="Quick Child Pick"
                      value={targetRecordId}
                      onSelect={(childId: string) => {
                        setTargetRecordId(childId);
                        fetchRevisions('children', childId);
                      }}
                      options={childrenList.map((c) => ({
                        label: `${c.name} (${recordId(c).slice(0, 8)})`,
                        value: recordId(c),
                      }))}
                    />
                  </View>
                ) : null}

                <View style={{ flex: 1 }}>
                  <FormField
                    label="Record ID (UUID)"
                    value={targetRecordId}
                    onChangeText={setTargetRecordId}
                    placeholder="e.g. c_12345 or paste ID"
                    autoCapitalize="none"
                  />
                </View>

                <View style={auditStyles.fetchButtonAlign}>
                  <Button
                    label="Fetch History"
                    onPress={() => fetchRevisions(selectedResource, targetRecordId)}
                    variant="primary"
                    loading={revisionsLoading}
                    disabled={!targetRecordId.trim()}
                    fullWidth={!isDesktop}
                  />
                </View>
              </View>
            </Card>

            {/* Error feedback */}
            {revisionsError ? (
              <View style={auditStyles.errorSpacing}>
                <InlineError message={revisionsError} />
                <Action
                  label="Try Again"
                  onPress={() => fetchRevisions(selectedResource, targetRecordId)}
                  secondary
                  compact
                  icon="refresh"
                  style={{ alignSelf: 'flex-start', marginTop: space.xs }}
                />
              </View>
            ) : null}

            {/* Loading indicator */}
            {revisionsLoading && revisions.length === 0 ? (
              <LoadingIndicator message="Decrypting clinical revisions from zero-knowledge store..." />
            ) : null}

            {/* Revisions List */}
            {!revisionsLoading && revisions.length === 0 && !revisionsError ? (
              <Empty
                title="No Version History Loaded"
                detail="Enter or select a Record ID and press 'Fetch History' to view encrypted snapshots."
              />
            ) : null}

            {revisions.length > 0 ? (
              <View style={auditStyles.revisionsWrapper}>
                <View style={auditStyles.revisionsHeaderRow}>
                  <Text style={auditStyles.revisionsCountText}>
                    Found {revisions.length} historical revision{revisions.length > 1 ? 's' : ''}
                  </Text>
                  <Tag tone="teal" size="compact">
                    Target: {targetRecordId.slice(0, 10)}
                  </Tag>
                </View>

                {revisions.map((rev, idx) => {
                  const isLatest = idx === 0;
                  const canRestore =
                    userRole === 'center_head' ||
                    (userRole === 'lead_therapist' && selectedResource !== 'children') ||
                    (userRole === 'therapist' && ['sessions', 'goals', 'reviews'].includes(selectedResource));

                  const opTone: Tone =
                    rev.operation === 'create'
                      ? 'teal'
                      : rev.operation === 'update'
                      ? 'neutral'
                      : 'red';

                  return (
                    <Card key={rev.id} style={auditStyles.revisionCard}>
                      <View style={auditStyles.revHeaderRow}>
                        <View style={auditStyles.revBadgeRow}>
                          <Tag tone={isLatest ? 'teal' : 'neutral'} size="regular">
                            {isLatest ? 'Current / Latest' : `Revision ${rev.id.slice(0, 8)}`}
                          </Tag>
                          <Tag tone={opTone} size="compact">
                            {rev.operation.toUpperCase()}
                          </Tag>
                        </View>
                        <Text style={auditStyles.timestampText}>{formatTimestamp(rev.created_at)}</Text>
                      </View>

                      {/* Author Info */}
                      <View style={auditStyles.revAuthorRow}>
                        <Icon name="user" size={14} color={colors.textSecondary} />
                        <Text style={auditStyles.actorNameText}>{rev.actor_name}</Text>
                        <Tag tone="neutral" size="compact">
                          {rev.actor_role}
                        </Tag>
                        {rev.child_id ? (
                          <Text style={auditStyles.childRefText}>
                            Child: {rev.child_id.slice(0, 8)}
                          </Text>
                        ) : null}
                      </View>

                      {/* Correction Reason */}
                      {rev.correction_reason ? (
                        <View style={auditStyles.correctionReasonBox}>
                          <Text style={auditStyles.correctionReasonLabel}>Clinical Justification:</Text>
                          <Text style={auditStyles.correctionReasonText}>{rev.correction_reason}</Text>
                        </View>
                      ) : null}

                      {/* Changed Fields Chips */}
                      {rev.changed_fields && rev.changed_fields.length > 0 ? (
                        <View style={auditStyles.changedFieldsContainer}>
                          <Text style={auditStyles.metaLabel}>Modified Attributes:</Text>
                          <View style={auditStyles.chipsRow}>
                            {rev.changed_fields.map((field) => (
                              <View key={field} style={auditStyles.chip}>
                                <Text style={auditStyles.chipText}>{field}</Text>
                              </View>
                            ))}
                          </View>
                        </View>
                      ) : null}

                      {/* Action buttons */}
                      <View style={auditStyles.revActionsRow}>
                        <Action
                          label="Compare with Live"
                          onPress={() => handleOpenDiff(rev.id)}
                          secondary
                          compact
                          icon="eye"
                        />

                        {idx < revisions.length - 1 && revisions[idx + 1] ? (
                          <Action
                            label="Compare with Previous"
                            onPress={() => {
                              const nextRev = revisions[idx + 1];
                              if (nextRev) {
                                handleOpenDiff(rev.id, nextRev.id);
                              }
                            }}
                            secondary
                            compact
                            icon="clock"
                          />
                        ) : null}

                        {canRestore && !isLatest ? (
                          <Action
                            label="Restore This Version"
                            onPress={() => {
                              setRevisionToRestore(rev);
                              setRestoreReason('');
                              setRestoreError(null);
                              setRestoreModalVisible(true);
                            }}
                            compact
                            icon="refresh"
                          />
                        ) : null}
                      </View>
                    </Card>
                  );
                })}
              </View>
            ) : null}
          </View>
        ) : null}
      </ScrollView>

      {/* ========================================================================= */}
      {/* MODAL: DIFF COMPARISON                                                    */}
      {/* ========================================================================= */}
      <BottomSheet
        visible={diffModalVisible}
        onClose={() => setDiffModalVisible(false)}
        title="Clinical Version Comparison"
        subtitle={diffData ? `${diffData.v1_label} vs ${diffData.v2_label}` : 'Comparing revisions'}
      >
        <View style={auditStyles.modalBody}>
          {diffLoading ? (
            <LoadingIndicator message="Computing decrypted field differences..." />
          ) : null}

          {diffError ? (
            <InlineError message={diffError} />
          ) : null}

          {diffData ? (
            <View>
              {diffData.changed_fields.length === 0 ? (
                <Empty
                  title="Identical Revisions"
                  detail="There are no attribute differences between the two selected versions."
                />
              ) : (
                <View style={auditStyles.diffList}>
                  <Text style={auditStyles.diffSummaryHeader}>
                    {diffData.changed_fields.length} Field Difference{diffData.changed_fields.length > 1 ? 's' : ''} Detected
                  </Text>

                  {diffData.changed_fields.map((field) => {
                    const change = diffData.diff[field] || { before: null, after: null };
                    return (
                      <View key={field} style={auditStyles.diffFieldCard}>
                        <Text style={auditStyles.diffFieldName}>{field}</Text>
                        <View style={auditStyles.diffValuesRow}>
                          <View style={[auditStyles.diffValBox, auditStyles.diffBeforeBox]}>
                            <Text style={auditStyles.diffSideLabel}>Prior / Target (v1):</Text>
                            <Text style={auditStyles.diffValText}>
                              {change.before !== null && change.before !== undefined
                                ? typeof change.before === 'object'
                                  ? JSON.stringify(change.before)
                                  : String(change.before)
                                : 'None / Null'}
                            </Text>
                          </View>

                          <View style={[auditStyles.diffValBox, auditStyles.diffAfterBox]}>
                            <Text style={auditStyles.diffSideLabel}>Subsequent / Current (v2):</Text>
                            <Text style={auditStyles.diffValText}>
                              {change.after !== null && change.after !== undefined
                                ? typeof change.after === 'object'
                                  ? JSON.stringify(change.after)
                                  : String(change.after)
                                : 'None / Null'}
                            </Text>
                          </View>
                        </View>
                      </View>
                    );
                  })}
                </View>
              )}
            </View>
          ) : null}
        </View>
      </BottomSheet>

      {/* ========================================================================= */}
      {/* MODAL: SAFE RESTORATION WORKFLOW                                          */}
      {/* ========================================================================= */}
      <BottomSheet
        visible={restoreModalVisible}
        onClose={() => {
          if (!restoreLoading) setRestoreModalVisible(false);
        }}
        title="Authorized Clinical Record Restoration"
        subtitle={
          revisionToRestore
            ? `Restoring record to snapshot from ${formatTimestamp(revisionToRestore.created_at)}`
            : undefined
        }
        footer={
          <View style={auditStyles.modalFooterRow}>
            <Button
              label="Cancel"
              onPress={() => setRestoreModalVisible(false)}
              variant="secondary"
              disabled={restoreLoading}
              fullWidth={false}
            />
            <Button
              label="Confirm & Restore Record"
              onPress={handleExecuteRestore}
              variant="primary"
              loading={restoreLoading}
              fullWidth={false}
            />
          </View>
        }
      >
        <View style={auditStyles.modalBody}>
          <NoticeBanner
            tone="warning"
            title="Non-Destructive Audit Notice"
            message="Restoring this record writes a NEW audited revision documenting the restoration action. Existing version history is permanent and cannot be overwritten."
          />

          {restoreError ? (
            <View style={{ marginTop: space.md }}>
              <InlineError message={restoreError} />
            </View>
          ) : null}

          {revisionToRestore ? (
            <View style={auditStyles.restoreDetailsBox}>
              <Text style={auditStyles.restoreHeading}>Revision Target Details:</Text>
              <Text style={auditStyles.metaValue}>Revision ID: {revisionToRestore.id}</Text>
              <Text style={auditStyles.metaValue}>
                Author: {revisionToRestore.actor_name} ({revisionToRestore.actor_role})
              </Text>
              <Text style={auditStyles.metaValue}>
                Timestamp: {formatTimestamp(revisionToRestore.created_at)}
              </Text>
              <Text style={auditStyles.metaValue}>
                Fields Tracked: {revisionToRestore.changed_fields.join(', ') || 'Initial state'}
              </Text>
            </View>
          ) : null}

          <View style={{ marginTop: space.md }}>
            <FormField
              label="Clinical Restoration Reason (Mandatory)"
              value={restoreReason}
              onChangeText={setRestoreReason}
              placeholder="e.g. Correct accidental diagnostic update; restoring verified baseline"
              multiline
              numberOfLines={3}
              error={
                restoreReason.length > 0 && restoreReason.trim().length < 5
                  ? 'Minimum 5 characters required'
                  : undefined
              }
            />
          </View>
        </View>
      </BottomSheet>
    </Screen>
  );
}

const auditStyles = StyleSheet.create({
  screen: {
    flex: 1,
    backgroundColor: colors.background,
  },
  scrollContent: {
    padding: space.md,
    paddingBottom: space.xxxl,
  },
  bannerSpacing: {
    marginBottom: space.md,
  },
  errorSpacing: {
    marginBottom: space.md,
    gap: space.xs,
  },
  restrictedContainer: {
    padding: space.lg,
    alignItems: 'center',
  },
  tabBar: {
    flexDirection: 'row',
    backgroundColor: colors.surfaceSecondary,
    borderRadius: round.md,
    padding: space.xs,
    marginBottom: space.md,
  },
  tabButton: {
    flex: 1,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    paddingVertical: space.sm,
    paddingHorizontal: space.md,
    borderRadius: round.sm,
    gap: space.xs,
  },
  tabButtonActive: {
    backgroundColor: colors.surface,
    elevation: 2,
    shadowColor: colors.primaryDeep,
    shadowOffset: { width: 0, height: 1 },
    shadowOpacity: 0.1,
    shadowRadius: 2,
  },
  tabText: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  tabTextActive: {
    color: colors.textPrimary,
    fontWeight: typography.weight.semibold,
  },
  tabContainer: {
    gap: space.md,
  },
  filterCard: {
    padding: space.md,
  },
  filterRow: {
    flexDirection: 'column',
    gap: space.md,
  },
  filterRowDesktop: {
    flexDirection: 'row',
    alignItems: 'flex-end',
  },
  timelineList: {
    gap: space.md,
  },
  auditCard: {
    padding: space.md,
  },
  auditHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.sm,
  },
  actionBadgeGroup: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    flexWrap: 'wrap',
  },
  timestampText: {
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
  },
  auditActorRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.sm,
    marginVertical: space.xs,
  },
  actorIdentity: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  actorNameText: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  targetIdentity: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  metaLabel: {
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
  },
  metaValue: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.medium,
    color: colors.textPrimary,
  },
  cardFooterAction: {
    marginTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
    paddingTop: space.xs,
  },
  expandButton: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingVertical: space.xs,
  },
  expandButtonText: {
    fontSize: typography.size.small,
    color: colors.accent,
    fontWeight: typography.weight.medium,
  },
  detailsContainer: {
    marginTop: space.xs,
    gap: space.xs,
  },
  detailsGrid: {
    backgroundColor: colors.surfaceSecondary,
    padding: space.sm,
    borderRadius: round.sm,
    gap: space.xs,
  },
  detailCodeKey: {
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
    fontFamily: typography.fontFamily.mono,
  },
  detailCodeVal: {
    color: colors.textPrimary,
    fontWeight: typography.weight.semibold,
  },
  detailsPayloadTitle: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
    marginTop: space.xs,
  },
  jsonContainer: {
    backgroundColor: colors.surfaceSecondary,
    padding: space.sm,
    borderRadius: round.sm,
    borderWidth: 1,
    borderColor: colors.border,
  },
  jsonText: {
    fontFamily: typography.fontFamily.mono,
    fontSize: typography.size.tiny,
    color: colors.textPrimary,
  },
  paginationRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: space.md,
    marginTop: space.sm,
  },
  pageIndicatorText: {
    fontSize: typography.size.small,
    color: colors.textSecondary,
    fontWeight: typography.weight.medium,
  },
  entitySelectCard: {
    padding: space.md,
  },
  sectionHeadingText: {
    fontSize: typography.size.titleMd,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  sectionSubheadingText: {
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
    marginBottom: space.md,
  },
  selectGrid: {
    flexDirection: 'column',
    gap: space.md,
  },
  selectGridDesktop: {
    flexDirection: 'row',
    alignItems: 'flex-end',
  },
  fetchButtonAlign: {
    justifyContent: 'flex-end',
    minWidth: 140,
  },
  revisionsWrapper: {
    gap: space.md,
  },
  revisionsHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  revisionsCountText: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  revisionCard: {
    padding: space.md,
    gap: space.sm,
  },
  revHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  revBadgeRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  revAuthorRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    flexWrap: 'wrap',
  },
  childRefText: {
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
    marginLeft: space.sm,
  },
  correctionReasonBox: {
    backgroundColor: colors.surfaceSoftTeal,
    padding: space.sm,
    borderRadius: round.sm,
    borderLeftWidth: 3,
    borderLeftColor: colors.accent,
  },
  correctionReasonLabel: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.semibold,
    color: colors.accentDeep,
  },
  correctionReasonText: {
    fontSize: typography.size.body,
    color: colors.textPrimary,
    marginTop: 2,
  },
  changedFieldsContainer: {
    gap: space.xs,
  },
  chipsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  chip: {
    backgroundColor: colors.surfaceSecondary,
    paddingHorizontal: space.sm,
    paddingVertical: 2,
    borderRadius: round.full,
    borderWidth: 1,
    borderColor: colors.border,
  },
  chipText: {
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
    fontFamily: typography.fontFamily.mono,
  },
  revActionsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.xs,
    paddingTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
  },
  modalBody: {
    padding: space.md,
    gap: space.md,
  },
  modalFooterRow: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    gap: space.sm,
    paddingHorizontal: space.md,
    paddingVertical: space.sm,
  },
  diffList: {
    gap: space.md,
  },
  diffSummaryHeader: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  diffFieldCard: {
    backgroundColor: colors.surfaceSecondary,
    borderRadius: round.sm,
    padding: space.sm,
    borderWidth: 1,
    borderColor: colors.border,
    gap: space.xs,
  },
  diffFieldName: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: colors.primary,
    fontFamily: typography.fontFamily.mono,
  },
  diffValuesRow: {
    flexDirection: 'row',
    gap: space.sm,
  },
  diffValBox: {
    flex: 1,
    padding: space.xs,
    borderRadius: round.xs,
  },
  diffBeforeBox: {
    backgroundColor: colors.errorPale,
    borderLeftWidth: 2,
    borderLeftColor: colors.error,
  },
  diffAfterBox: {
    backgroundColor: colors.successPale,
    borderLeftWidth: 2,
    borderLeftColor: colors.success,
  },
  diffSideLabel: {
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
    marginBottom: 2,
  },
  diffValText: {
    fontSize: typography.size.tiny,
    color: colors.textPrimary,
    fontFamily: typography.fontFamily.mono,
  },
  restoreDetailsBox: {
    backgroundColor: colors.surfaceSecondary,
    padding: space.sm,
    borderRadius: round.sm,
    gap: space.xs,
  },
  restoreHeading: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
});
