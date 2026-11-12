import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { asMessage } from '../../api/client';
import { data } from '../../data/repositories';
import type { AlertItem, ClinicalReview, Concern, Role } from '../../data/domain';
import { prettyDate, recordId } from '../../data/domain';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import {
  Button,
  Card,
  ConfirmationDialog,
  DateField,
  EmptyState,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  SectionHeader,
  StatusBadge,
  Tag,
} from '../Ui';
import { Icon } from '../Icons';
import {
  ALERT_CATEGORIES,
  ALERT_PRIORITIES,
  ALERT_SEVERITIES,
  findAlertCategoryMeta,
  validateAlertInput,
} from '../clinical/workflowSpecs';
import type { ChildProfileCapabilities } from './helpers';

export interface ChildObservationsAlertsTabProps {
  childId: string;
  role?: Role | string;
  caps: ChildProfileCapabilities;
  reviews?: ClinicalReview[] | null;
  concerns?: Concern[] | null;
  alerts?: AlertItem[] | null;
  loading?: boolean;
  error?: string | null;
  onRetry: () => void;
  onReload: () => Promise<void> | void;
  onOpenConcernsQueue: () => void;
}

const REVIEW_TYPES = ['monthly', 'quarterly', 'progress', 'discharge'] as const;
const CONCERN_CATEGORIES = ['behavior', 'sensory', 'health', 'regression', 'activity', 'other'] as const;

function todayStr(): string {
  return new Date().toISOString().slice(0, 10);
}

function monthAgoStr(): string {
  const d = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000);
  return d.toISOString().slice(0, 10);
}

/**
 * Strictly separated workspace preserving clinical distinction among:
 * 1) Clinical Observations & Periodic Reviews (`/reviews`, optimistic lock via `expected_version`)
 * 2) Clinical Concerns (`/concerns`)
 * 3) Safety & Care Alerts (`/alerts`, creation restricted to parent | therapist | clinical_psychologist)
 */
export function ChildObservationsAlertsTab({
  childId,
  role,
  caps,
  reviews,
  concerns,
  alerts,
  loading = false,
  error = null,
  onRetry,
  onReload,
  onOpenConcernsQueue,
}: ChildObservationsAlertsTabProps) {
  const isParent = role === 'parent';

  // Section 1: Observation Reviews state
  const [showReviewForm, setShowReviewForm] = useState(false);
  const [reviewType, setReviewType] = useState<(typeof REVIEW_TYPES)[number]>('monthly');
  const [periodStart, setPeriodStart] = useState(monthAgoStr);
  const [periodEnd, setPeriodEnd] = useState(todayStr);
  const [reviewObs, setReviewObs] = useState('');
  const [reviewAdminNotes, setReviewAdminNotes] = useState('');
  const [reviewStatus, setReviewStatus] = useState<'draft' | 'published'>('draft');
  const [editingReviewId, setEditingReviewId] = useState<string | null>(null);
  const [editObs, setEditObs] = useState('');
  const [editAdminNotes, setEditAdminNotes] = useState('');
  const [confirmPublishReview, setConfirmPublishReview] = useState<ClinicalReview | null>(null);
  const [reviewBusy, setReviewBusy] = useState<string | null>(null);
  const [reviewError, setReviewError] = useState<string | null>(null);
  const [reviewFeedback, setReviewFeedback] = useState<string | null>(null);

  // Section 2: Clinical Concerns state
  const [showConcernForm, setShowConcernForm] = useState(false);
  const [concernCategory, setConcernCategory] = useState<(typeof CONCERN_CATEGORIES)[number]>('behavior');
  const [concernDesc, setConcernDesc] = useState('');
  const [resolvingConcernId, setResolvingConcernId] = useState<string | null>(null);
  const [concernResolutionText, setConcernResolutionText] = useState('');
  const [concernBusy, setConcernBusy] = useState<string | null>(null);
  const [concernError, setConcernError] = useState<string | null>(null);
  const [concernFeedback, setConcernFeedback] = useState<string | null>(null);

  // Section 3: Safety & Care Alerts state
  const [showAlertForm, setShowAlertForm] = useState(false);
  const [alertCategory, setAlertCategory] = useState<string>('fever');
  const [alertSeverity, setAlertSeverity] = useState<'low' | 'medium' | 'high' | 'critical'>('high');
  const [alertPriority, setAlertPriority] = useState<'low' | 'normal' | 'high' | 'urgent'>('normal');
  const [alertDesc, setAlertDesc] = useState('');
  const [confirmCreateAlert, setConfirmCreateAlert] = useState(false);
  const [resolvingAlertId, setResolvingAlertId] = useState<string | null>(null);
  const [alertResolutionText, setAlertResolutionText] = useState('');
  const [alertBusy, setAlertBusy] = useState<string | null>(null);
  const [alertError, setAlertError] = useState<string | null>(null);
  const [alertFeedback, setAlertFeedback] = useState<string | null>(null);

  const visibleReviews = useMemo(() => {
    const raw = reviews ?? [];
    if (!isParent) return raw;
    return raw
      .filter((r) => r.status === 'published')
      .map((r) => ({ ...r, admin_notes: undefined }));
  }, [reviews, isParent]);

  const handleCreateReview = async () => {
    if (!reviewObs.trim()) {
      setReviewError('Enter clinical observations before saving the review.');
      return;
    }
    if (!periodStart || !periodEnd || periodEnd < periodStart) {
      setReviewError('End date must be on or after start date (YYYY-MM-DD).');
      return;
    }
    setReviewBusy('create');
    setReviewError(null);
    setReviewFeedback(null);
    try {
      await data.reviews.create({
        child_id: childId,
        review_type: reviewType,
        period_start: `${periodStart}T00:00:00Z`,
        period_end: `${periodEnd}T23:59:59Z`,
        text_observations: reviewObs.trim(),
        ...(reviewAdminNotes.trim() ? { admin_notes: reviewAdminNotes.trim() } : {}),
        status: reviewStatus,
      });
      setReviewObs('');
      setReviewAdminNotes('');
      setShowReviewForm(false);
      await onReload();
      setReviewFeedback(
        reviewStatus === 'published'
          ? 'Observation review published to family and care team.'
          : 'Draft observation review saved.'
      );
    } catch (e) {
      setReviewError(asMessage(e));
    } finally {
      setReviewBusy(null);
    }
  };

  const handleSaveReviewEdit = async (review: ClinicalReview) => {
    const rid = recordId(review);
    if (!editObs.trim()) {
      setReviewError('Observations text cannot be empty.');
      return;
    }
    setReviewBusy(rid);
    setReviewError(null);
    setReviewFeedback(null);
    try {
      await data.reviews.update(rid, {
        text_observations: editObs.trim(),
        admin_notes: editAdminNotes.trim() || null,
        expected_version: review.version ?? 1,
      });
      setEditingReviewId(null);
      await onReload();
      setReviewFeedback('Observation review updated.');
    } catch (e) {
      setReviewError(asMessage(e));
    } finally {
      setReviewBusy(null);
    }
  };

  const handleUpdateReviewStatus = async (
    review: ClinicalReview,
    nextStatus: 'published' | 'archived'
  ) => {
    const rid = recordId(review);
    setConfirmPublishReview(null);
    setReviewBusy(rid);
    setReviewError(null);
    setReviewFeedback(null);
    try {
      await data.reviews.update(rid, {
        status: nextStatus,
        expected_version: review.version ?? 1,
      });
      await onReload();
      setReviewFeedback(
        nextStatus === 'published'
          ? 'Review published and shared with caregivers.'
          : 'Review archived.'
      );
    } catch (e) {
      setReviewError(asMessage(e));
    } finally {
      setReviewBusy(null);
    }
  };

  const handleCreateConcern = async () => {
    if (!concernDesc.trim()) {
      setConcernError('Describe the clinical concern before submitting.');
      return;
    }
    setConcernBusy('create');
    setConcernError(null);
    setConcernFeedback(null);
    try {
      await data.concerns.create(childId, concernCategory, concernDesc.trim());
      setConcernDesc('');
      setShowConcernForm(false);
      await onReload();
      setConcernFeedback('Clinical concern logged for review.');
    } catch (e) {
      setConcernError(asMessage(e));
    } finally {
      setConcernBusy(null);
    }
  };

  const handleResolveConcern = async (concernId: string, action: 'resolved' | 'dismissed') => {
    if (!concernResolutionText.trim() && action === 'resolved') {
      setConcernError('Enter a brief clinical resolution note.');
      return;
    }
    setConcernBusy(concernId);
    setConcernError(null);
    setConcernFeedback(null);
    try {
      if (action === 'resolved') {
        await data.concerns.resolve(concernId, concernResolutionText.trim());
      } else {
        await data.concerns.dismiss(concernId, concernResolutionText.trim() || 'Dismissed by clinician');
      }
      setResolvingConcernId(null);
      setConcernResolutionText('');
      await onReload();
      setConcernFeedback(action === 'resolved' ? 'Concern marked resolved.' : 'Concern dismissed.');
    } catch (e) {
      setConcernError(asMessage(e));
    } finally {
      setConcernBusy(null);
    }
  };

  const handleCreateAlert = async () => {
    const validationErr = validateAlertInput({
      type: alertCategory,
      severity: alertSeverity,
      priority: alertPriority,
      description: alertDesc,
    });
    if (validationErr) {
      setConfirmCreateAlert(false);
      setAlertError(validationErr);
      return;
    }
    setConfirmCreateAlert(false);
    setAlertBusy('create');
    setAlertError(null);
    setAlertFeedback(null);
    try {
      await data.alerts.create(
        childId,
        alertCategory.trim() || 'other',
        alertSeverity,
        alertDesc.trim(),
        alertCategory.trim() || 'other',
        alertPriority
      );
      setAlertDesc('');
      setShowAlertForm(false);
      await onReload();
      setAlertFeedback('Safety & care alert submitted to the clinical team.');
    } catch (e) {
      setAlertError(asMessage(e));
    } finally {
      setAlertBusy(null);
    }
  };

  const handleMarkAlertSeen = async (alertId: string) => {
    setAlertBusy(alertId);
    setAlertError(null);
    setAlertFeedback(null);
    try {
      await data.alerts.see(alertId);
      await onReload();
      setAlertFeedback('Alert acknowledged as seen.');
    } catch (e) {
      setAlertError(asMessage(e));
    } finally {
      setAlertBusy(null);
    }
  };

  const handleResolveAlert = async (alertId: string) => {
    if (!alertResolutionText.trim()) {
      setAlertError('Enter a resolution note before resolving the alert.');
      return;
    }
    setAlertBusy(alertId);
    setAlertError(null);
    setAlertFeedback(null);
    try {
      await data.alerts.resolve(alertId, alertResolutionText.trim());
      setResolvingAlertId(null);
      setAlertResolutionText('');
      await onReload();
      setAlertFeedback('Alert resolved.');
    } catch (e) {
      setAlertError(asMessage(e));
    } finally {
      setAlertBusy(null);
    }
  };

  return (
    <LoadState loading={loading} error={error} retry={onRetry}>
      <View style={localStyles.container}>
        {/* 1. CLINICAL OBSERVATIONS & PERIODIC REVIEWS */}
        <View style={localStyles.sectionBlock}>
          <SectionHeader
            title={isParent ? 'Published Observation Notes' : 'Clinical Observations & Reviews'}
            count={visibleReviews.length}
          />
          {reviewFeedback ? (
            <NoticeBanner tone="teal" title="Review Saved" message={reviewFeedback} />
          ) : null}
          <InlineError message={reviewError} />

          {caps.canManageReviews ? (
            <View style={localStyles.toolbar}>
              <Button
                label={showReviewForm ? 'Hide Observation Form' : 'Write Observation Review'}
                variant={showReviewForm ? 'outline' : 'primary'}
                size="small"
                leadingIcon={showReviewForm ? 'chevron-up' : 'reviews'}
                fullWidth={false}
                onPress={() => setShowReviewForm((p) => !p)}
              />
            </View>
          ) : null}

          {showReviewForm && caps.canManageReviews ? (
            <Card variant="information" style={localStyles.formCard}>
              <Text style={localStyles.subLabel}>Review Cadence</Text>
              <View style={localStyles.chipRow}>
                {REVIEW_TYPES.map((rt) => {
                  const active = reviewType === rt;
                  return (
                    <Pressable
                      key={rt}
                      accessibilityRole="button"
                      accessibilityState={{ selected: active }}
                      onPress={() => setReviewType(rt)}
                      style={[localStyles.chip, active && localStyles.chipActive]}
                    >
                      <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                        {rt.charAt(0).toUpperCase() + rt.slice(1)}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>

              <View style={localStyles.twoColRow}>
                <View style={localStyles.halfCol}>
                  <DateField label="Period Start" value={periodStart} onChange={setPeriodStart} required />
                </View>
                <View style={localStyles.halfCol}>
                  <DateField label="Period End" value={periodEnd} onChange={setPeriodEnd} required />
                </View>
              </View>

              <FormField
                label="Clinical Observations Summary"
                placeholder="Document developmental changes, responsiveness, and progress..."
                value={reviewObs}
                onChange={setReviewObs}
                type="multiline"
                required
              />

              <FormField
                label="Internal Admin / Supervision Notes (Hidden from Parents)"
                placeholder="Optional internal clinical coordination remarks..."
                value={reviewAdminNotes}
                onChange={setReviewAdminNotes}
                type="multiline"
              />

              <Text style={localStyles.subLabel}>Save Mode</Text>
              <View style={localStyles.chipRow}>
                {(['draft', 'published'] as const).map((st) => {
                  const active = reviewStatus === st;
                  return (
                    <Pressable
                      key={st}
                      accessibilityRole="button"
                      accessibilityState={{ selected: active }}
                      onPress={() => setReviewStatus(st)}
                      style={[localStyles.chip, active && localStyles.chipActive]}
                    >
                      <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                        {st === 'draft' ? 'Save as Draft (Clinicians)' : 'Publish Immediately'}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>

              <View style={localStyles.formActions}>
                <Button
                  label="Cancel"
                  variant="outline"
                  size="small"
                  fullWidth={false}
                  onPress={() => setShowReviewForm(false)}
                />
                <Button
                  label={reviewBusy === 'create' ? 'Saving…' : 'Save Review'}
                  variant="primary"
                  size="small"
                  leadingIcon="check"
                  fullWidth={false}
                  loading={reviewBusy === 'create'}
                  onPress={() => void handleCreateReview()}
                />
              </View>
            </Card>
          ) : null}

          {visibleReviews.length > 0 ? (
            visibleReviews.map((rev) => {
              const rid = recordId(rev);
              const busy = reviewBusy === rid;
              const isEditing = editingReviewId === rid;

              return (
                <Card key={rid} variant="clinical" style={localStyles.itemCard}>
                  {isEditing ? (
                    <View>
                      <FormField
                        label="Clinical Observations"
                        value={editObs}
                        onChange={setEditObs}
                        type="multiline"
                        required
                      />
                      <FormField
                        label="Internal Admin Notes (Clinicians Only)"
                        value={editAdminNotes}
                        onChange={setEditAdminNotes}
                        type="multiline"
                      />
                      <View style={localStyles.formActions}>
                        <Button
                          label="Cancel"
                          variant="outline"
                          size="small"
                          fullWidth={false}
                          onPress={() => setEditingReviewId(null)}
                        />
                        <Button
                          label={busy ? 'Saving…' : 'Save Changes'}
                          variant="primary"
                          size="small"
                          leadingIcon="check"
                          fullWidth={false}
                          loading={busy}
                          onPress={() => void handleSaveReviewEdit(rev)}
                        />
                      </View>
                    </View>
                  ) : (
                    <>
                      <View style={localStyles.itemHeader}>
                        <View style={localStyles.tagCluster}>
                          <Tag tone="teal" size="compact">
                            {rev.review_type.toUpperCase()}
                          </Tag>
                          <StatusBadge status={rev.status} size="compact" />
                        </View>
                        <Text style={localStyles.periodText}>
                          {rev.period_start.slice(0, 10)} → {rev.period_end.slice(0, 10)}
                        </Text>
                      </View>
                      <Text style={localStyles.bodyText}>{rev.text_observations}</Text>
                      {caps.canViewAdminNotes && rev.admin_notes ? (
                        <View style={localStyles.adminNoteBox}>
                          <Text style={localStyles.adminNoteLabel}>Internal Clinical Note</Text>
                          <Text style={localStyles.adminNoteBody}>{rev.admin_notes}</Text>
                        </View>
                      ) : null}

                      {caps.canManageReviews ? (
                        <View style={localStyles.itemActions}>
                          <Button
                            label="Edit"
                            variant="outline"
                            size="small"
                            leadingIcon="edit"
                            fullWidth={false}
                            disabled={busy}
                            onPress={() => {
                              setEditingReviewId(rid);
                              setEditObs(rev.text_observations);
                              setEditAdminNotes(rev.admin_notes || '');
                            }}
                          />
                          {rev.status === 'draft' ? (
                            <Button
                              label="Publish to Family"
                              variant="primary"
                              size="small"
                              leadingIcon="check-circle"
                              fullWidth={false}
                              loading={busy}
                              onPress={() => setConfirmPublishReview(rev)}
                            />
                          ) : null}
                          {rev.status !== 'archived' ? (
                            <Button
                              label="Archive"
                              variant="ghost"
                              size="small"
                              fullWidth={false}
                              loading={busy}
                              onPress={() => void handleUpdateReviewStatus(rev, 'archived')}
                            />
                          ) : null}
                        </View>
                      ) : null}
                    </>
                  )}
                </Card>
              );
            })
          ) : (
            <EmptyState
              title="No observation reviews yet"
              detail={
                isParent
                  ? 'Periodic progress summaries published by your clinical team appear here.'
                  : 'Document structured monthly or progress observation summaries for this child.'
              }
              icon="reviews"
            />
          )}
        </View>

        {/* 2. CLINICAL CONCERNS */}
        <View style={localStyles.sectionBlock}>
          <SectionHeader
            title="Clinical Concerns"
            count={concerns?.length}
            actionLabel="All Concerns"
            onAction={onOpenConcernsQueue}
          />
          {concernFeedback ? (
            <NoticeBanner tone="teal" title="Concern Updated" message={concernFeedback} />
          ) : null}
          <InlineError message={concernError} />

          {caps.canCreateConcern ? (
            <View style={localStyles.toolbar}>
              <Button
                label={showConcernForm ? 'Hide Concern Form' : 'Raise Clinical Concern'}
                variant="secondary"
                size="small"
                leadingIcon={showConcernForm ? 'chevron-up' : 'info'}
                fullWidth={false}
                onPress={() => setShowConcernForm((p) => !p)}
              />
            </View>
          ) : null}

          {showConcernForm && caps.canCreateConcern ? (
            <Card variant="information" style={localStyles.formCard}>
              <Text style={localStyles.subLabel}>Concern Category</Text>
              <View style={localStyles.chipRow}>
                {CONCERN_CATEGORIES.map((cat) => {
                  const active = concernCategory === cat;
                  return (
                    <Pressable
                      key={cat}
                      accessibilityRole="button"
                      accessibilityState={{ selected: active }}
                      onPress={() => setConcernCategory(cat)}
                      style={[localStyles.chip, active && localStyles.chipActive]}
                    >
                      <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                        {cat.charAt(0).toUpperCase() + cat.slice(1)}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>
              <FormField
                label="Concern Details"
                placeholder="Describe observations, patterns, or questions for the team..."
                value={concernDesc}
                onChange={setConcernDesc}
                type="multiline"
                required
              />
              <View style={localStyles.formActions}>
                <Button
                  label="Cancel"
                  variant="outline"
                  size="small"
                  fullWidth={false}
                  onPress={() => setShowConcernForm(false)}
                />
                <Button
                  label={concernBusy === 'create' ? 'Submitting…' : 'Submit Concern'}
                  variant="primary"
                  size="small"
                  leadingIcon="check"
                  fullWidth={false}
                  loading={concernBusy === 'create'}
                  onPress={() => void handleCreateConcern()}
                />
              </View>
            </Card>
          ) : null}

          {(concerns ?? []).length > 0 ? (
            (concerns ?? []).map((concern) => {
              const cid = recordId(concern);
              const isOpen = concern.status === 'open' || concern.status === 'in_progress';
              const busy = concernBusy === cid;
              const isResolving = resolvingConcernId === cid;

              return (
                <Card key={cid} variant="standard" style={localStyles.itemCard}>
                  <View style={localStyles.itemHeader}>
                    <View style={localStyles.tagCluster}>
                      <Tag tone="blue" size="compact">
                        {concern.category.toUpperCase()}
                      </Tag>
                      <StatusBadge status={concern.status} size="compact" />
                    </View>
                    {concern.created_at ? (
                      <Text style={localStyles.periodText}>{prettyDate(concern.created_at)}</Text>
                    ) : null}
                  </View>

                  <Text style={localStyles.bodyText}>{concern.description}</Text>

                  {concern.resolution ? (
                    <View style={localStyles.resolutionBox}>
                      <Text style={localStyles.resolutionLabel}>Resolution</Text>
                      <Text style={localStyles.resolutionBody}>{concern.resolution}</Text>
                    </View>
                  ) : null}

                  {caps.canResolveConcern && isOpen ? (
                    isResolving ? (
                      <View style={localStyles.resolveForm}>
                        <FormField
                          label="Clinical Resolution Note"
                          placeholder="Action taken or team follow-up..."
                          value={concernResolutionText}
                          onChange={setConcernResolutionText}
                          type="multiline"
                          required
                        />
                        <View style={localStyles.formActions}>
                          <Button
                            label="Cancel"
                            variant="outline"
                            size="small"
                            fullWidth={false}
                            onPress={() => setResolvingConcernId(null)}
                          />
                          <Button
                            label="Dismiss"
                            variant="ghost"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleResolveConcern(cid, 'dismissed')}
                          />
                          <Button
                            label="Mark Resolved"
                            variant="primary"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleResolveConcern(cid, 'resolved')}
                          />
                        </View>
                      </View>
                    ) : (
                      <View style={localStyles.itemActions}>
                        <Button
                          label="Resolve / Update"
                          variant="secondary"
                          size="small"
                          leadingIcon="check"
                          fullWidth={false}
                          onPress={() => {
                            setResolvingConcernId(cid);
                            setConcernResolutionText('');
                          }}
                        />
                      </View>
                    )
                  ) : null}
                </Card>
              );
            })
          ) : (
            <EmptyState
              title="No clinical concerns recorded"
              detail="Observations or questions raised by parents or clinicians appear here."
              icon="info"
            />
          )}
        </View>

        {/* 3. SAFETY & CARE ALERTS */}
        <View style={localStyles.sectionBlock}>
          <SectionHeader title="Safety & Care Alerts" count={alerts?.length} />
          {alertFeedback ? (
            <NoticeBanner tone="teal" title="Alert Updated" message={alertFeedback} />
          ) : null}
          <InlineError message={alertError} />

          {caps.canCreateAlert ? (
            <View style={localStyles.toolbar}>
              <Button
                label={showAlertForm ? 'Hide Alert Form' : 'Raise Safety / Care Alert'}
                variant={showAlertForm ? 'outline' : 'destructive'}
                size="small"
                leadingIcon={showAlertForm ? 'chevron-up' : 'alert-triangle'}
                fullWidth={false}
                onPress={() => setShowAlertForm((p) => !p)}
              />
            </View>
          ) : null}

          {showAlertForm && caps.canCreateAlert ? (
            (() => {
              const selectedMeta = findAlertCategoryMeta(alertCategory);
              const trimmedLen = alertDesc.trim().length;
              const descReady = trimmedLen >= 10;

              return (
                <Card variant="information" style={localStyles.formCard}>
                  <Text style={localStyles.subLabel}>Alert Category</Text>
                  <View style={localStyles.alertGrid}>
                    {ALERT_CATEGORIES.map((cat) => {
                      const active = alertCategory === cat.key;
                      return (
                        <Pressable
                          key={cat.key}
                          accessibilityRole="button"
                          accessibilityState={{ selected: active }}
                          onPress={() => {
                            setAlertCategory(cat.key);
                            setAlertSeverity(cat.defaultSeverity);
                            setAlertError(null);
                          }}
                          style={[localStyles.alertTile, active && localStyles.alertTileActive]}
                        >
                          <View
                            style={[
                              localStyles.alertTileIcon,
                              active && localStyles.alertTileIconActive,
                            ]}
                          >
                            <Icon
                              name={cat.icon}
                              size={16}
                              color={active ? colors.accentDeep : colors.textSecondary}
                            />
                          </View>
                          <Text
                            style={[
                              localStyles.alertTileLabel,
                              active && localStyles.alertTileLabelActive,
                            ]}
                            numberOfLines={2}
                          >
                            {cat.label}
                          </Text>
                        </Pressable>
                      );
                    })}
                  </View>

                  <NoticeBanner
                    tone={
                      selectedMeta.defaultSeverity === 'critical' ||
                      selectedMeta.defaultSeverity === 'high'
                        ? 'warning'
                        : 'info'
                    }
                    title={selectedMeta.label}
                    message={selectedMeta.guidance}
                  />

                  <Text style={localStyles.subLabel}>Severity</Text>
                  <View style={localStyles.chipRow}>
                    {ALERT_SEVERITIES.map((sev) => {
                      const active = alertSeverity === sev.value;
                      return (
                        <Pressable
                          key={sev.value}
                          accessibilityRole="button"
                          accessibilityState={{ selected: active }}
                          onPress={() => setAlertSeverity(sev.value)}
                          style={[localStyles.chip, active && localStyles.chipActive]}
                        >
                          <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                            {sev.label}
                          </Text>
                        </Pressable>
                      );
                    })}
                  </View>

                  <Text style={localStyles.subLabel}>Response Priority</Text>
                  <View style={localStyles.chipRow}>
                    {ALERT_PRIORITIES.map((prio) => {
                      const active = alertPriority === prio.value;
                      return (
                        <Pressable
                          key={prio.value}
                          accessibilityRole="button"
                          accessibilityState={{ selected: active }}
                          onPress={() => setAlertPriority(prio.value)}
                          style={[localStyles.chip, active && localStyles.chipActive]}
                        >
                          <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                            {prio.label}
                          </Text>
                        </Pressable>
                      );
                    })}
                  </View>

                  <FormField
                    label="Alert Description"
                    placeholder="Detail the urgent observation, incident, or immediate safety note..."
                    helperText={
                      descReady
                        ? `${trimmedLen} characters entered.`
                        : `Enter at least 10 characters (${trimmedLen}/10).`
                    }
                    value={alertDesc}
                    onChange={(v) => {
                      setAlertDesc(v);
                      if (alertError) setAlertError(null);
                    }}
                    type="multiline"
                    required
                  />

                  <View style={localStyles.formActions}>
                    <Button
                      label="Cancel"
                      variant="outline"
                      size="small"
                      fullWidth={false}
                      onPress={() => {
                        setShowAlertForm(false);
                        setAlertError(null);
                      }}
                    />
                    <Button
                      label={alertBusy === 'create' ? 'Submitting…' : 'Submit Alert'}
                      variant="destructive"
                      size="small"
                      leadingIcon="alert-triangle"
                      fullWidth={false}
                      disabled={!descReady || alertBusy === 'create'}
                      loading={alertBusy === 'create'}
                      onPress={() => {
                        const err = validateAlertInput({
                          type: alertCategory,
                          severity: alertSeverity,
                          priority: alertPriority,
                          description: alertDesc,
                        });
                        if (err) {
                          setAlertError(err);
                          return;
                        }
                        setAlertError(null);
                        setConfirmCreateAlert(true);
                      }}
                    />
                  </View>
                </Card>
              );
            })()
          ) : null}

          {(alerts ?? []).length > 0 ? (
            (alerts ?? []).map((alert) => {
              const aid = recordId(alert);
              const busy = alertBusy === aid;
              const isOpen = alert.status === 'open' || alert.status === 'seen' || alert.status === 'in_progress';
              const catMeta = findAlertCategoryMeta(alert.type || alert.category || 'other');
              const sevTone =
                alert.severity === 'critical' || alert.severity === 'high'
                  ? 'red'
                  : alert.severity === 'medium'
                    ? 'amber'
                    : 'blue';
              const isResolving = resolvingAlertId === aid;

              return (
                <Card key={aid} variant="standard" style={localStyles.itemCard}>
                  <View style={localStyles.itemHeader}>
                    <View style={localStyles.tagCluster}>
                      <Tag tone={sevTone} size="compact">
                        {`${alert.severity.toUpperCase()} SEVERITY`}
                      </Tag>
                      {alert.priority ? (
                        <Tag tone="neutral" size="compact">
                          {`${alert.priority.toUpperCase()} PRIORITY`}
                        </Tag>
                      ) : null}
                      <StatusBadge status={alert.status} size="compact" />
                    </View>
                    {alert.created_at ? (
                      <Text style={localStyles.periodText}>{prettyDate(alert.created_at)}</Text>
                    ) : null}
                  </View>

                  <View style={localStyles.alertTitleRow}>
                    <Icon name={catMeta.icon} size={15} color={colors.primary} />
                    <Text style={localStyles.alertTypeText}>{catMeta.label}</Text>
                  </View>
                  <Text style={localStyles.bodyText}>{alert.description}</Text>

                  {alert.acknowledged_at ? (
                    <Text style={localStyles.metaLine}>
                      Acknowledged {prettyDate(alert.acknowledged_at)}
                    </Text>
                  ) : null}

                  {alert.resolution_note ? (
                    <View style={localStyles.resolutionBox}>
                      <Text style={localStyles.resolutionLabel}>Resolution Note</Text>
                      <Text style={localStyles.resolutionBody}>{alert.resolution_note}</Text>
                    </View>
                  ) : null}

                  {caps.canResolveAlert && isOpen ? (
                    isResolving ? (
                      <View style={localStyles.resolveForm}>
                        <FormField
                          label="Safety Resolution Note"
                          placeholder="Action taken to close this alert..."
                          value={alertResolutionText}
                          onChange={setAlertResolutionText}
                          type="multiline"
                          required
                        />
                        <View style={localStyles.formActions}>
                          <Button
                            label="Cancel"
                            variant="outline"
                            size="small"
                            fullWidth={false}
                            onPress={() => setResolvingAlertId(null)}
                          />
                          <Button
                            label="Resolve Alert"
                            variant="primary"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleResolveAlert(aid)}
                          />
                        </View>
                      </View>
                    ) : (
                      <View style={localStyles.itemActions}>
                        {alert.status === 'open' ? (
                          <Button
                            label="Mark Seen"
                            variant="secondary"
                            size="small"
                            leadingIcon="eye"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleMarkAlertSeen(aid)}
                          />
                        ) : null}
                        <Button
                          label="Resolve Alert"
                          variant="outline"
                          size="small"
                          leadingIcon="check-circle"
                          fullWidth={false}
                          onPress={() => {
                            setResolvingAlertId(aid);
                            setAlertResolutionText('');
                          }}
                        />
                      </View>
                    )
                  ) : null}
                </Card>
              );
            })
          ) : (
            <EmptyState
              title="No safety or care alerts"
              detail="Urgent clinical safety and care alerts appear here when raised."
              icon="shield"
            />
          )}
        </View>
      </View>

      <ConfirmationDialog
        visible={confirmCreateAlert}
        title="Submit Safety & Care Alert?"
        message="This will immediately notify the child's attending clinical team and centre leadership."
        confirmLabel="Submit Alert"
        destructive={alertSeverity === 'critical' || alertSeverity === 'high'}
        loading={alertBusy === 'create'}
        onConfirm={() => void handleCreateAlert()}
        onCancel={() => setConfirmCreateAlert(false)}
      />

      <ConfirmationDialog
        visible={Boolean(confirmPublishReview)}
        title="Publish Observation Review to Family?"
        message="Publishing makes the observation summary visible to the child's guardian (internal admin notes remain private to clinicians)."
        confirmLabel="Publish Review"
        loading={Boolean(confirmPublishReview && reviewBusy === recordId(confirmPublishReview))}
        onConfirm={() => {
          if (confirmPublishReview) {
            void handleUpdateReviewStatus(confirmPublishReview, 'published');
          }
        }}
        onCancel={() => setConfirmPublishReview(null)}
      />
    </LoadState>
  );
}

const localStyles = StyleSheet.create({
  container: {
    gap: space.xl,
  },
  sectionBlock: {
    gap: space.sm,
  },
  toolbar: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  formCard: {
    marginBottom: space.xs,
  },
  subLabel: {
    ...typographyStyles.label,
    marginBottom: space.xs,
    marginTop: space.xs,
  },
  twoColRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.md,
  },
  halfCol: {
    flex: 1,
    minWidth: 150,
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  chip: {
    paddingHorizontal: space.md,
    paddingVertical: 6,
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  chipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  chipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
  },
  chipTextActive: {
    color: colors.accentDeep,
    fontWeight: typography.weight.semibold,
  },
  formActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.sm,
  },
  itemCard: {
    gap: space.xs,
  },
  itemHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  tagCluster: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  periodText: {
    ...typographyStyles.caption,
  },
  alertGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  alertTile: {
    flexGrow: 1,
    flexBasis: '22%',
    minWidth: 108,
    paddingHorizontal: space.sm,
    paddingVertical: space.sm,
    borderRadius: radius.md,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    alignItems: 'center',
    justifyContent: 'center',
    gap: space.xxs,
  },
  alertTileActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  alertTileIcon: {
    width: 28,
    height: 28,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceMuted,
    alignItems: 'center',
    justifyContent: 'center',
  },
  alertTileIconActive: {
    backgroundColor: colors.surface,
  },
  alertTileLabel: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
    textAlign: 'center',
  },
  alertTileLabelActive: {
    color: colors.accentDeep,
    fontWeight: typography.weight.semibold,
  },
  alertTitleRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    marginTop: space.xxs,
  },
  alertTypeText: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
    textTransform: 'capitalize',
  },
  bodyText: {
    ...typographyStyles.body,
  },
  metaLine: {
    ...typographyStyles.caption,
  },
  adminNoteBox: {
    marginTop: space.xs,
    padding: space.sm,
    borderRadius: radius.sm,
    backgroundColor: colors.infoPale,
    borderWidth: borders.thin,
    borderColor: colors.infoBorder,
  },
  adminNoteLabel: {
    ...typographyStyles.label,
    color: colors.info,
    marginBottom: 2,
  },
  adminNoteBody: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
  },
  resolutionBox: {
    marginTop: space.xs,
    padding: space.sm,
    borderRadius: radius.sm,
    backgroundColor: colors.surfaceMuted,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
  },
  resolutionLabel: {
    ...typographyStyles.label,
    marginBottom: 2,
  },
  resolutionBody: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
  },
  resolveForm: {
    marginTop: space.sm,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  itemActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.sm,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
});
