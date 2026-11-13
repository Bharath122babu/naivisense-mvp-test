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
import { useLocalSearchParams } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { useSafeBack } from '../../src/navigation/back';
import { data } from '../../src/data/repositories';
import { asMessage } from '../../src/api/client';
import {
  recordId,
  type Child,
  type ChildConsentOverview,
  type ChildConsentPermissionItem,
  type ConsentPolicyItem,
  type GuardianVerificationInfo,
  type ConsentEventItem,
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
  SelectField,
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

const CATEGORY_ICONS: Record<string, IconName> = {
  clinical_service: 'activity',
  data_processing: 'shield',
  photo_video: 'video',
  ai_processing: 'workspace',
  communications: 'bell',
  data_sharing: 'users',
};

const CATEGORY_IMPACTS: Record<string, string> = {
  clinical_service:
    'Withdrawing clinical service consent will pause active therapeutic interventions, session bookings, and clinical evaluations until re-authorized.',
  data_processing:
    'Withdrawing data processing consent will place developmental records in restricted retention mode. Required statutory clinical records will remain archived.',
  photo_video:
    'Withdrawing photo & video consent will immediately block clinicians from uploading or attaching new session observation recordings. Previously archived recordings will remain restricted to supervisory review.',
  ai_processing:
    'Withdrawing AI processing consent will immediately exclude this child’s records from automated clinical summaries, transcription, and therapy draft generators.',
  communications:
    'Withdrawing communications consent will disable automated session reminders, appointment notifications, and non-critical care updates.',
  data_sharing:
    'Withdrawing data sharing consent will prevent sharing multidisciplinary summaries with external specialists, schools, or pediatricians.',
};

export default function ConsentScreen() {
  const { state } = useAuth();
  const user = state.user;
  const userRole = user?.role;
  const goBack = useSafeBack('/(app)/more');
  const params = useLocalSearchParams<{ childId?: string }>();
  const { width } = useWindowDimensions();
  const isDesktop = width >= layout.tabletBreakpoint;

  // Active view tab: 'permissions' | 'history'
  const [activeTab, setActiveTab] = useState<'permissions' | 'history'>('permissions');

  // Children selector
  const [children, setChildren] = useState<Child[]>([]);
  const [selectedChildId, setSelectedChildId] = useState<string>(params.childId || '');
  const [loadingChildren, setLoadingChildren] = useState(true);

  // Consent Overview
  const [overview, setOverview] = useState<ChildConsentOverview | null>(null);
  const [policies, setPolicies] = useState<ConsentPolicyItem[]>([]);
  const [guardianship, setGuardianship] = useState<GuardianVerificationInfo | null>(null);
  const [historyEvents, setHistoryEvents] = useState<ConsentEventItem[]>([]);
  const [loading, setLoading] = useState(false);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<{ tone: 'teal' | 'warning' | 'info'; message: string } | null>(null);

  // Expanded permission cards
  const [expandedCategories, setExpandedCategories] = useState<Record<string, boolean>>({});

  // Action states
  const [actionLoading, setActionLoading] = useState(false);

  // Withdrawal BottomSheet state
  const [withdrawTarget, setWithdrawTarget] = useState<ChildConsentPermissionItem | null>(null);
  const [withdrawReason, setWithdrawReason] = useState('');
  const [withdrawError, setWithdrawError] = useState<string | null>(null);

  // Guardianship Dispute BottomSheet state
  const [disputeModalOpen, setDisputeModalOpen] = useState(false);
  const [disputeReason, setDisputeReason] = useState('');
  const [disputeError, setDisputeError] = useState<string | null>(null);

  // Guardianship Resolution BottomSheet state (for Centre Heads)
  const [resolveModalOpen, setResolveModalOpen] = useState(false);
  const [resolveStatus, setResolveStatus] = useState<'verified' | 'rejected' | 'pending'>('verified');
  const [resolveNotes, setResolveNotes] = useState('');
  const [resolveError, setResolveError] = useState<string | null>(null);

  // Load children list on mount
  useEffect(() => {
    let active = true;
    (async () => {
      try {
        setLoadingChildren(true);
        const childList = await data.children.list();
        if (active) {
          setChildren(childList);
          if (!selectedChildId && childList.length > 0) {
            setSelectedChildId(recordId(childList[0]));
          }
        }
      } catch (err) {
        if (active) setError(asMessage(err));
      } finally {
        if (active) setLoadingChildren(false);
      }
    })();
    return () => {
      active = false;
    };
  }, []);

  // Fetch policies once
  useEffect(() => {
    let active = true;
    (async () => {
      try {
        const fetched = await data.consent.policies();
        if (active) setPolicies(fetched);
      } catch {
        // Fallback policies handled gracefully
      }
    })();
    return () => {
      active = false;
    };
  }, []);

  // Fetch consent overview, guardianship, and history for selected child
  const loadChildData = useCallback(async (isPullToRefresh = false) => {
    if (!selectedChildId) return;
    try {
      if (isPullToRefresh) setRefreshing(true);
      else setLoading(true);
      setError(null);

      const [childOverview, guardInfo, history] = await Promise.all([
        data.consent.overview(selectedChildId),
        data.consent.guardianship(selectedChildId).catch(() => null),
        data.consent.history(selectedChildId).catch(() => []),
      ]);

      setOverview(childOverview);
      setGuardianship(guardInfo);
      setHistoryEvents(history);
    } catch (err) {
      setError(asMessage(err));
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }, [selectedChildId]);

  useEffect(() => {
    loadChildData();
  }, [loadChildData]);

  // Handle Grant
  const handleGrant = async (item: ChildConsentPermissionItem) => {
    if (!selectedChildId) return;
    try {
      setActionLoading(true);
      setError(null);
      await data.consent.grant(selectedChildId, item.category, item.policy_version, {
        portal: 'mobile_app',
        granted_by: user?.name,
      });
      setNotice({ tone: 'teal', message: `Consent granted for "${item.name}".` });
      await loadChildData();
    } catch (err) {
      setError(asMessage(err));
    } finally {
      setActionLoading(false);
    }
  };

  // Handle Decline
  const handleDecline = async (item: ChildConsentPermissionItem) => {
    if (!selectedChildId) return;
    try {
      setActionLoading(true);
      setError(null);
      await data.consent.decline(selectedChildId, item.category, item.policy_version);
      setNotice({ tone: 'teal', message: `Declined consent for "${item.name}".` });
      await loadChildData();
    } catch (err) {
      setError(asMessage(err));
    } finally {
      setActionLoading(false);
    }
  };

  // Open Withdraw Dialog
  const openWithdrawModal = (item: ChildConsentPermissionItem) => {
    setWithdrawTarget(item);
    setWithdrawReason('');
    setWithdrawError(null);
  };

  // Confirm Withdraw
  const handleConfirmWithdraw = async () => {
    if (!selectedChildId || !withdrawTarget) return;
    if (!withdrawReason.trim() || withdrawReason.trim().length < 5) {
      setWithdrawError('A specific withdrawal reason of at least 5 characters is required for clinical compliance.');
      return;
    }
    try {
      setActionLoading(true);
      setWithdrawError(null);
      await data.consent.withdraw(selectedChildId, withdrawTarget.category, withdrawReason.trim());
      setWithdrawTarget(null);
      setNotice({ tone: 'teal', message: `Consent withdrawn for "${withdrawTarget.name}".` });
      await loadChildData();
    } catch (err) {
      setWithdrawError(asMessage(err));
    } finally {
      setActionLoading(false);
    }
  };

  // Dispute Guardianship
  const handleDisputeSubmit = async () => {
    if (!selectedChildId) return;
    if (!disputeReason.trim() || disputeReason.trim().length < 5) {
      setDisputeError('Please describe the reason for disputing legal authority (minimum 5 characters).');
      return;
    }
    try {
      setActionLoading(true);
      setDisputeError(null);
      await data.consent.dispute(selectedChildId, disputeReason.trim());
      setDisputeModalOpen(false);
      setNotice({ tone: 'warning', message: 'Guardianship dispute registered. Administrative hold applied.' });
      await loadChildData();
    } catch (err) {
      setDisputeError(asMessage(err));
    } finally {
      setActionLoading(false);
    }
  };

  // Resolve Guardianship (Centre Head)
  const handleResolveSubmit = async () => {
    if (!selectedChildId || !guardianship) return;
    try {
      setActionLoading(true);
      setResolveError(null);
      await data.consent.resolve(
        selectedChildId,
        guardianship.guardian_user_id,
        resolveStatus,
        resolveNotes.trim() || undefined
      );
      setResolveModalOpen(false);
      setNotice({ tone: 'teal', message: `Guardianship verification resolved as "${resolveStatus}".` });
      await loadChildData();
    } catch (err) {
      setResolveError(asMessage(err));
    } finally {
      setActionLoading(false);
    }
  };

  const toggleExpand = (category: string) => {
    setExpandedCategories((prev) => ({
      ...prev,
      [category]: !prev[category],
    }));
  };

  // Merge policies with current child permissions
  const policyLookup = useMemo(() => {
    const map = new Map<string, ConsentPolicyItem>();
    for (const p of policies) {
      map.set(p.category, p);
    }
    return map;
  }, [policies]);

  const isDisputed = guardianship?.verification_status === 'disputed';
  const isCentreHead = userRole === 'center_head' || userRole === 'platform_admin';
  const isParent = userRole === 'parent';

  // Metrics
  const metrics = useMemo(() => {
    if (!overview) return { total: 0, granted: 0, pending: 0, pendingRequired: 0, withdrawnOrDeclined: 0 };
    const perms = overview.permissions || [];
    const total = perms.length;
    const granted = perms.filter((p) => p.status === 'granted').length;
    const pending = perms.filter((p) => p.status === 'pending').length;
    const pendingRequired = perms.filter((p) => p.status === 'pending' && p.is_required).length;
    const withdrawnOrDeclined = perms.filter((p) => p.status === 'withdrawn' || p.status === 'declined').length;
    return { total, granted, pending, pendingRequired, withdrawnOrDeclined };
  }, [overview]);

  return (
    <Screen style={styles.screen}>
      <AppHeader
        title="Parent Consent & Permissions"
        subtitle={overview?.child_name ? `Child: ${overview.child_name}` : 'Digital Consent Management'}
        onBack={goBack}
      />

      <ScrollView
        contentContainerStyle={[styles.container, isDesktop && styles.desktopContainer]}
        refreshControl={<RefreshControl refreshing={refreshing} onRefresh={() => loadChildData(true)} />}
      >
        {/* Notice & Error Banners */}
        {notice && (
          <View style={styles.bannerRow}>
            <NoticeBanner tone={notice.tone} title="Consent Notification" message={notice.message} />
          </View>
        )}
        {error && (
          <View style={styles.bannerRow}>
            <InlineError message={error} />
          </View>
        )}

        {/* Child Selector */}
        {children.length > 1 && (
          <Card style={styles.childSelectorCard}>
            <SelectField
              label="Select Enrolled Child"
              value={selectedChildId}
              options={children.map((c) => ({
                label: `${c.name} (${c.dob ? new Date().getFullYear() - new Date(c.dob).getFullYear() + ' yrs' : 'Child'})`,
                value: recordId(c),
              }))}
              onSelect={(val) => {
                setSelectedChildId(val);
                setNotice(null);
                setError(null);
              }}
            />
          </Card>
        )}

        {/* Loading state */}
        {(loading || loadingChildren) && !overview && (
          <View style={styles.loaderWrap}>
            <LoadingIndicator size="large" />
            <Text style={styles.loaderText}>Loading digital consent records...</Text>
          </View>
        )}

        {overview && (
          <>
            {/* Guardian Authority Verification Card */}
            <Card style={styles.guardianCard}>
              <View style={styles.guardianHeader}>
                <View style={styles.guardianTitleWrap}>
                  <View style={styles.iconCircle}>
                    <Icon name="shield" size={20} color={colors.primary} />
                  </View>
                  <View>
                    <Text style={styles.guardianHeading}>Legal Guardian Authority</Text>
                    <Text style={styles.guardianSub}>
                      {guardianship
                        ? `Relationship: ${guardianship.relationship.toUpperCase()} • Child: ${overview.child_name}`
                        : `Authorized for ${overview.child_name}`}
                    </Text>
                  </View>
                </View>
                <StatusBadge
                  status={
                    isDisputed
                      ? 'flagged'
                      : guardianship?.verification_status === 'verified'
                      ? 'active'
                      : guardianship?.verification_status === 'rejected'
                      ? 'flagged'
                      : 'pending'
                  }
                  label={
                    isDisputed
                      ? 'Disputed Authority'
                      : guardianship?.verification_status === 'verified'
                      ? 'Verified Legal Guardian'
                      : guardianship?.verification_status === 'rejected'
                      ? 'Rejected Authority'
                      : 'Pending Verification'
                  }
                />
              </View>

              {isDisputed && (
                <View style={styles.disputeAlert}>
                  <Icon name="alert-triangle" size={18} color={colors.error} />
                  <Text style={styles.disputeAlertText}>
                    Administrative Hold Active: Legal guardianship has been disputed. Modifications to digital
                    permissions are temporarily locked pending clinical and legal dispute resolution.
                  </Text>
                </View>
              )}

              {guardianship?.disputed_reason && (
                <Text style={styles.disputeReasonText}>Dispute Note: {guardianship.disputed_reason}</Text>
              )}

              <View style={styles.guardianActions}>
                {isCentreHead && (
                  <Button
                    label="Resolve Authority Dispute"
                    variant="outline"
                    size="small"
                    fullWidth={false}
                    onPress={() => {
                      setResolveStatus('verified');
                      setResolveNotes('');
                      setResolveError(null);
                      setResolveModalOpen(true);
                    }}
                  />
                )}
                {isParent && !isDisputed && (
                  <Button
                    label="Dispute Legal Guardianship"
                    variant="ghost"
                    size="small"
                    fullWidth={false}
                    onPress={() => {
                      setDisputeReason('');
                      setDisputeError(null);
                      setDisputeModalOpen(true);
                    }}
                  />
                )}
              </View>
            </Card>

            {/* Metrics Overview */}
            <View style={styles.metricsGrid}>
              <Card style={styles.metricCard}>
                <Text style={styles.metricValue}>{metrics.total}</Text>
                <Text style={styles.metricLabel}>Total Categories</Text>
              </Card>
              <Card style={[styles.metricCard, styles.metricCardSuccess]}>
                <Text style={[styles.metricValue, { color: colors.success }]}>{metrics.granted}</Text>
                <Text style={styles.metricLabel}>Active / Granted</Text>
              </Card>
              <Card
                style={[
                  styles.metricCard,
                  metrics.pendingRequired > 0 ? styles.metricCardWarning : undefined,
                ]}
              >
                <Text
                  style={[
                    styles.metricValue,
                    metrics.pendingRequired > 0 ? { color: colors.warning } : undefined,
                  ]}
                >
                  {metrics.pending}
                </Text>
                <Text style={styles.metricLabel}>
                  {metrics.pendingRequired > 0 ? `${metrics.pendingRequired} Mandatory Pending` : 'Pending Decision'}
                </Text>
              </Card>
              <Card style={styles.metricCard}>
                <Text style={styles.metricValue}>{metrics.withdrawnOrDeclined}</Text>
                <Text style={styles.metricLabel}>Withdrawn / Declined</Text>
              </Card>
            </View>

            {/* Tabs Navigation */}
            <View style={styles.tabContainer}>
              <Pressable
                style={[styles.tabButton, activeTab === 'permissions' && styles.tabButtonActive]}
                onPress={() => setActiveTab('permissions')}
              >
                <Icon
                  name="shield"
                  size={16}
                  color={activeTab === 'permissions' ? colors.primary : colors.textMuted}
                />
                <Text
                  style={[styles.tabText, activeTab === 'permissions' && styles.tabTextActive]}
                >
                  Permissions ({metrics.total})
                </Text>
              </Pressable>

              <Pressable
                style={[styles.tabButton, activeTab === 'history' && styles.tabButtonActive]}
                onPress={() => setActiveTab('history')}
              >
                <Icon
                  name="clock"
                  size={16}
                  color={activeTab === 'history' ? colors.primary : colors.textMuted}
                />
                <Text style={[styles.tabText, activeTab === 'history' && styles.tabTextActive]}>
                  Audit Timeline ({historyEvents.length})
                </Text>
              </Pressable>
            </View>

            {/* View Tab 1: Permissions List */}
            {activeTab === 'permissions' && (
              <View style={styles.permissionsList}>
                {overview.permissions.map((perm) => {
                  const isExpanded = !!expandedCategories[perm.category];
                  const policy = policyLookup.get(perm.category);
                  const iconName = CATEGORY_ICONS[perm.category] || 'shield';
                  const isGranted = perm.status === 'granted';
                  const isPending = perm.status === 'pending';
                  const isWithdrawn = perm.status === 'withdrawn';
                  const isDeclined = perm.status === 'declined';

                  let statusKey = 'pending';
                  let statusLabel = 'Pending Decision';
                  if (isGranted) {
                    statusKey = 'active';
                    statusLabel = 'Granted';
                  } else if (isWithdrawn) {
                    statusKey = 'flagged';
                    statusLabel = 'Withdrawn';
                  } else if (isDeclined) {
                    statusKey = 'inactive';
                    statusLabel = 'Declined';
                  } else if (perm.is_required) {
                    statusKey = 'pending';
                    statusLabel = 'Action Required';
                  }

                  return (
                    <Card key={perm.category} style={styles.permissionCard}>
                      <View style={styles.permHeader}>
                        <View style={styles.permIconAndTitle}>
                          <View
                            style={[
                              styles.permIconWrap,
                              isGranted && styles.permIconWrapGranted,
                              isWithdrawn && styles.permIconWrapWithdrawn,
                            ]}
                          >
                            <Icon
                              name={iconName}
                              size={20}
                              color={
                                isGranted
                                  ? colors.success
                                  : isWithdrawn
                                  ? colors.error
                                  : colors.primary
                              }
                            />
                          </View>
                          <View style={styles.permTitleTextWrap}>
                            <View style={styles.tagRow}>
                              <Text style={styles.permName}>{perm.name}</Text>
                              <Tag tone={perm.is_required ? 'amber' : 'neutral'}>
                                {perm.is_required ? 'Required' : 'Optional'}
                              </Tag>
                            </View>
                            <Text style={styles.permPurpose}>
                              Purpose: {perm.purpose} • Version: {perm.policy_version}
                            </Text>
                          </View>
                        </View>
                        <StatusBadge status={statusKey} label={statusLabel} />
                      </View>

                      <Text style={styles.permDescription}>{perm.description}</Text>

                      {/* Timestamps and Revocation Details */}
                      <View style={styles.metaRow}>
                        {perm.granted_at && (
                          <Text style={styles.metaText}>
                            Granted: {new Date(perm.granted_at).toLocaleDateString()}
                          </Text>
                        )}
                        {perm.revoked_at && (
                          <Text style={styles.metaTextWithdrawn}>
                            Withdrawn: {new Date(perm.revoked_at).toLocaleDateString()}
                          </Text>
                        )}
                        {perm.declined_at && (
                          <Text style={styles.metaText}>
                            Declined: {new Date(perm.declined_at).toLocaleDateString()}
                          </Text>
                        )}
                      </View>

                      {isWithdrawn && perm.revocation_reason && (
                        <View style={styles.revocationReasonBox}>
                          <Text style={styles.revocationReasonLabel}>Reason for withdrawal:</Text>
                          <Text style={styles.revocationReasonText}>{perm.revocation_reason}</Text>
                        </View>
                      )}

                      {/* Expanded Policy Points */}
                      {isExpanded && policy && policy.summary_points?.length > 0 && (
                        <View style={styles.policySummaryBox}>
                          <Text style={styles.policySummaryTitle}>Key Clinical & Privacy Terms:</Text>
                          {policy.summary_points.map((pt, idx) => (
                            <View key={idx} style={styles.policyPointRow}>
                              <Text style={styles.bulletDot}>•</Text>
                              <Text style={styles.policyPointText}>{pt}</Text>
                            </View>
                          ))}
                          <Text style={styles.retentionNotice}>
                            Statutory retention period: {policy.retention_period_days} days.
                            {policy.requires_supervision
                              ? ' Supervisory clinical review is required prior to external disclosure.'
                              : ''}
                          </Text>
                        </View>
                      )}

                      {/* Card Footer Actions */}
                      <Divider style={styles.cardDivider} />
                      <View style={styles.cardFooter}>
                        <Action
                          label={isExpanded ? 'Hide Policy Details' : 'View Policy Details'}
                          onPress={() => toggleExpand(perm.category)}
                          ghost
                          compact
                        />

                        {!isDisputed && (
                          <View style={styles.actionButtonGroup}>
                            {/* If not granted, can Grant */}
                            {!isGranted && (
                              <Button
                                label={isWithdrawn ? 'Re-Grant Consent' : 'Grant Consent'}
                                variant="primary"
                                size="small"
                                fullWidth={false}
                                loading={actionLoading}
                                onPress={() => handleGrant(perm)}
                              />
                            )}

                            {/* If optional and pending, can Decline */}
                            {isPending && !perm.is_required && (
                              <Button
                                label="Decline"
                                variant="outline"
                                size="small"
                                fullWidth={false}
                                loading={actionLoading}
                                onPress={() => handleDecline(perm)}
                              />
                            )}

                            {/* If granted, can Withdraw */}
                            {isGranted && (
                              <Button
                                label="Withdraw Consent"
                                variant="destructive"
                                size="small"
                                fullWidth={false}
                                onPress={() => openWithdrawModal(perm)}
                              />
                            )}
                          </View>
                        )}
                      </View>
                    </Card>
                  );
                })}
              </View>
            )}

            {/* View Tab 2: History & Audit Timeline */}
            {activeTab === 'history' && (
              <View style={styles.historyList}>
                {historyEvents.length === 0 ? (
                  <Empty
                    icon="clock"
                    title="No Consent Events Recorded"
                    detail="Every grant, decline, or withdrawal is recorded in an immutable ledger for clinical compliance."
                  />
                ) : (
                  historyEvents.map((evt) => {
                    const isGrant = evt.decision === 'granted';
                    const isRevoke = evt.decision === 'revoked' || evt.decision === 'withdrawn';
                    const statusKey = isGrant ? 'active' : isRevoke ? 'flagged' : 'inactive';
                    const label = isGrant ? 'Granted' : isRevoke ? 'Withdrawn' : 'Declined';

                    return (
                      <Card key={evt.id} style={styles.historyItemCard}>
                        <View style={styles.historyHeader}>
                          <View style={styles.historyDecisionWrap}>
                            <StatusBadge status={statusKey} label={label} />
                            <Text style={styles.historyCategory}>{evt.purpose.toUpperCase()}</Text>
                          </View>
                          <Text style={styles.historyTimestamp}>
                            {new Date(evt.recorded_at).toLocaleString()}
                          </Text>
                        </View>

                        <Text style={styles.historyMeta}>
                          Policy: {evt.policy_version} • Method: {evt.method} • Role: {evt.user_role}
                        </Text>

                        {evt.reason && (
                          <View style={styles.historyReasonWrap}>
                            <Text style={styles.historyReasonLabel}>Reason:</Text>
                            <Text style={styles.historyReasonText}>{evt.reason}</Text>
                          </View>
                        )}
                      </Card>
                    );
                  })
                )}
              </View>
            )}
          </>
        )}
      </ScrollView>

      {/* Withdrawal Dialog / BottomSheet */}
      {withdrawTarget && (
        <BottomSheet
          visible={!!withdrawTarget}
          onClose={() => setWithdrawTarget(null)}
          title={`Withdraw Consent: ${withdrawTarget.name}`}
        >
          <View style={styles.modalContent}>
            <View style={styles.warningCallout}>
              <Icon name="alert-triangle" size={20} color={colors.warning} />
              <Text style={styles.warningCalloutText}>
                {CATEGORY_IMPACTS[withdrawTarget.category] ||
                  'Withdrawing consent will stop further processing of this category. Historical records remain safely archived for clinical continuity.'}
              </Text>
            </View>

            {withdrawTarget.is_required && (
              <View style={styles.requiredWarningCallout}>
                <Text style={styles.requiredWarningText}>
                  Note: This is a foundational clinical category. While withdrawal is legally permitted, active
                  clinical services for this child may need to be paused until renewed.
                </Text>
              </View>
            )}

            <FormField
              label="Mandatory Reason for Withdrawal"
              value={withdrawReason}
              onChangeText={setWithdrawReason}
              placeholder="e.g. Family moving out of area / Requesting restriction of media..."
              multiline
              numberOfLines={3}
              error={withdrawError || undefined}
            />

            <View style={styles.modalActions}>
              <Button
                label="Cancel"
                variant="outline"
                fullWidth={false}
                onPress={() => setWithdrawTarget(null)}
                style={styles.modalBtn}
              />
              <Button
                label="Confirm Withdrawal"
                variant="destructive"
                fullWidth={false}
                loading={actionLoading}
                onPress={handleConfirmWithdraw}
                style={styles.modalBtn}
              />
            </View>
          </View>
        </BottomSheet>
      )}

      {/* Guardianship Dispute Modal */}
      {disputeModalOpen && (
        <BottomSheet
          visible={disputeModalOpen}
          onClose={() => setDisputeModalOpen(false)}
          title="Dispute Legal Guardianship"
        >
          <View style={styles.modalContent}>
            <Text style={styles.modalNote}>
              If you or another party have grounds to challenge legal authority, submitting this dispute will
              immediately lock consent changes and place this record under administrative hold for clinical
              review.
            </Text>

            <FormField
              label="Reason for Dispute"
              value={disputeReason}
              onChangeText={setDisputeReason}
              placeholder="Explain the legal or custody circumstances requiring verification..."
              multiline
              numberOfLines={3}
              error={disputeError || undefined}
            />

            <View style={styles.modalActions}>
              <Button
                label="Cancel"
                variant="outline"
                fullWidth={false}
                onPress={() => setDisputeModalOpen(false)}
                style={styles.modalBtn}
              />
              <Button
                label="Submit Dispute"
                variant="destructive"
                fullWidth={false}
                loading={actionLoading}
                onPress={handleDisputeSubmit}
                style={styles.modalBtn}
              />
            </View>
          </View>
        </BottomSheet>
      )}

      {/* Guardianship Resolution Modal (Centre Head) */}
      {resolveModalOpen && (
        <BottomSheet
          visible={resolveModalOpen}
          onClose={() => setResolveModalOpen(false)}
          title="Resolve Guardianship Authority"
        >
          <View style={styles.modalContent}>
            <Text style={styles.modalNote}>
              As Centre Head, review legal custody documentation and update the legal guardian verification status.
            </Text>

            <SelectField
              label="Verification Decision"
              value={resolveStatus}
              options={[
                { label: 'Verified (Valid Legal Guardian)', value: 'verified' },
                { label: 'Rejected (Authority Disallowed)', value: 'rejected' },
                { label: 'Pending Documentation', value: 'pending' },
              ]}
              onSelect={(val) => setResolveStatus(val as 'verified' | 'rejected' | 'pending')}
            />

            <FormField
              label="Administrative Resolution Notes"
              value={resolveNotes}
              onChangeText={setResolveNotes}
              placeholder="Document ID, court order reference, or supervisory rationale..."
              multiline
              numberOfLines={2}
              error={resolveError || undefined}
            />

            <View style={styles.modalActions}>
              <Button
                label="Cancel"
                variant="outline"
                fullWidth={false}
                onPress={() => setResolveModalOpen(false)}
                style={styles.modalBtn}
              />
              <Button
                label="Save Resolution"
                variant="primary"
                fullWidth={false}
                loading={actionLoading}
                onPress={handleResolveSubmit}
                style={styles.modalBtn}
              />
            </View>
          </View>
        </BottomSheet>
      )}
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
  bannerRow: {
    marginBottom: space.md,
  },
  childSelectorCard: {
    marginBottom: space.lg,
    padding: space.md,
  },
  loaderWrap: {
    padding: space.huge,
    alignItems: 'center',
    justifyContent: 'center',
  },
  loaderText: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
    marginTop: space.md,
  },
  guardianCard: {
    padding: space.lg,
    marginBottom: space.lg,
  },
  guardianHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  guardianTitleWrap: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
  },
  iconCircle: {
    width: 36,
    height: 36,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceMuted,
    alignItems: 'center',
    justifyContent: 'center',
  },
  guardianHeading: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  guardianSub: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 2,
  },
  disputeAlert: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    backgroundColor: colors.errorPale,
    padding: space.md,
    borderRadius: radius.md,
    marginTop: space.md,
  },
  disputeAlertText: {
    ...typographyStyles.caption,
    color: colors.error,
    flex: 1,
    fontWeight: '600',
  },
  disputeReasonText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: space.sm,
    fontStyle: 'italic',
  },
  guardianActions: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.md,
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
  metricCardSuccess: {
    borderLeftWidth: 3,
    borderLeftColor: colors.success,
  },
  metricCardWarning: {
    borderLeftWidth: 3,
    borderLeftColor: colors.warning,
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
  tabContainer: {
    flexDirection: 'row',
    gap: space.sm,
    marginBottom: space.lg,
  },
  tabButton: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: space.sm,
    paddingHorizontal: space.md,
    borderRadius: radius.md,
    backgroundColor: colors.surfaceMuted,
  },
  tabButtonActive: {
    backgroundColor: colors.surface,
    borderWidth: 1,
    borderColor: colors.primary,
  },
  tabText: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    fontWeight: '500',
  },
  tabTextActive: {
    color: colors.primary,
    fontWeight: '700',
  },
  permissionsList: {
    gap: space.md,
  },
  permissionCard: {
    padding: space.lg,
  },
  permHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  permIconAndTitle: {
    flexDirection: 'row',
    gap: space.md,
    flex: 1,
  },
  permIconWrap: {
    width: 36,
    height: 36,
    borderRadius: radius.md,
    backgroundColor: colors.surfaceMuted,
    alignItems: 'center',
    justifyContent: 'center',
  },
  permIconWrapGranted: {
    backgroundColor: colors.successPale,
  },
  permIconWrapWithdrawn: {
    backgroundColor: colors.errorPale,
  },
  permTitleTextWrap: {
    flex: 1,
  },
  tagRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    flexWrap: 'wrap',
  },
  permName: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  permPurpose: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 2,
  },
  permDescription: {
    ...typographyStyles.body,
    color: colors.textSecondary,
    marginTop: space.md,
    lineHeight: 20,
  },
  metaRow: {
    flexDirection: 'row',
    gap: space.lg,
    marginTop: space.sm,
  },
  metaText: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
  metaTextWithdrawn: {
    ...typographyStyles.caption,
    color: colors.error,
    fontWeight: '600',
  },
  revocationReasonBox: {
    backgroundColor: colors.surfaceMuted,
    padding: space.sm,
    borderRadius: radius.sm,
    marginTop: space.sm,
  },
  revocationReasonLabel: {
    ...typographyStyles.caption,
    fontWeight: '600',
    color: colors.textSecondary,
  },
  revocationReasonText: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    marginTop: 2,
  },
  policySummaryBox: {
    backgroundColor: colors.surfaceMuted,
    padding: space.md,
    borderRadius: radius.md,
    marginTop: space.md,
  },
  policySummaryTitle: {
    ...typographyStyles.caption,
    fontWeight: '700',
    color: colors.textPrimary,
    marginBottom: space.sm,
  },
  policyPointRow: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.sm,
    marginBottom: 4,
  },
  bulletDot: {
    ...typographyStyles.caption,
    color: colors.primary,
  },
  policyPointText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    flex: 1,
    lineHeight: 18,
  },
  retentionNotice: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    fontStyle: 'italic',
    marginTop: space.sm,
  },
  cardDivider: {
    marginVertical: space.md,
  },
  cardFooter: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  actionButtonGroup: {
    flexDirection: 'row',
    gap: space.sm,
  },
  historyList: {
    gap: space.md,
  },
  historyItemCard: {
    padding: space.md,
  },
  historyHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  historyDecisionWrap: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  historyCategory: {
    ...typographyStyles.caption,
    fontWeight: '700',
    color: colors.textPrimary,
  },
  historyTimestamp: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
  historyMeta: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 4,
  },
  historyReasonWrap: {
    marginTop: space.sm,
    backgroundColor: colors.surfaceMuted,
    padding: space.sm,
    borderRadius: radius.sm,
  },
  historyReasonLabel: {
    ...typographyStyles.caption,
    fontWeight: '600',
    color: colors.textSecondary,
  },
  historyReasonText: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
  },
  modalContent: {
    padding: space.sm,
    gap: space.md,
  },
  warningCallout: {
    flexDirection: 'row',
    gap: space.sm,
    backgroundColor: colors.warningPale,
    padding: space.md,
    borderRadius: radius.md,
  },
  warningCalloutText: {
    ...typographyStyles.caption,
    color: colors.warning,
    flex: 1,
    fontWeight: '500',
  },
  requiredWarningCallout: {
    backgroundColor: colors.surfaceMuted,
    padding: space.md,
    borderRadius: radius.md,
    borderLeftWidth: 3,
    borderLeftColor: colors.warning,
  },
  requiredWarningText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  modalNote: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
  },
  modalActions: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.sm,
  },
  modalBtn: {
    minWidth: 120,
  },
});
