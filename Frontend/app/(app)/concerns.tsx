import React, { useMemo, useState } from 'react';
import { Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import type { Concern, Child } from '../../src/data/domain';
import { prettyDate, recordId, roleTitle } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { asMessage } from '../../src/api/client';
import {
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  PageHeader,
  Screen,
  SectionHeader,
  SelectField,
  StatusBadge,
  Tag,
} from '../../src/components/Ui';
import {
  CONCERN_CATEGORIES,
  findConcernCategoryMeta,
  getClinicalWorkflowCapabilities,
} from '../../src/components/clinical/workflowSpecs';
import { borders, colors, radius, space, typography, typographyStyles } from '../../src/theme/tokens';
import { useSafeBack } from '../../src/navigation/back';

export default function ConcernsScreen() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const role = state.user?.role ?? '';
  const caps = getClinicalWorkflowCapabilities(role);
  const params = useLocalSearchParams<{ childId?: string }>();
  const initialChildId =
    typeof params.childId === 'string' && /^[a-f\d]{24}$/i.test(params.childId)
      ? params.childId
      : 'all';

  const [activeTab, setActiveTab] = useState<'open' | 'resolved' | 'all'>('open');
  const [selectedChildId, setSelectedChildId] = useState<string>(initialChildId);
  const [showCreateForm, setShowCreateForm] = useState(false);

  // Create form state
  const [newCategory, setNewCategory] = useState('behavior');
  const [newDescription, setNewDescription] = useState('');
  const [newChildId, setNewChildId] = useState(initialChildId !== 'all' ? initialChildId : '');
  const [confirmCreate, setConfirmCreate] = useState(false);
  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);

  // Resolution state
  const [resolvingId, setResolvingId] = useState<string | null>(null);
  const [resolutionText, setResolutionText] = useState('');
  const [pendingResolve, setPendingResolve] = useState<{
    id: string;
    action: 'resolved' | 'dismissed';
  } | null>(null);
  const [submittingResolution, setSubmittingResolution] = useState(false);
  const [actionError, setActionError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);

  const children = useRemote<Child[]>(() => data.children.list(), [recordId(state.user)]);
  const concerns = useRemote<Concern[]>(
    () =>
      data.concerns.list(
        selectedChildId !== 'all' ? selectedChildId : undefined,
        activeTab === 'all' ? undefined : activeTab
      ),
    [selectedChildId, activeTab, recordId(state.user)]
  );

  const childMap = useMemo(() => {
    const map = new Map<string, string>();
    for (const c of children.data ?? []) {
      map.set(recordId(c), c.name);
    }
    return map;
  }, [children.data]);

  const filterChildOptions = useMemo(
    () => [
      { value: 'all', label: 'All Children' },
      ...(children.data ?? []).map((c) => ({
        value: recordId(c),
        label: c.name,
      })),
    ],
    [children.data]
  );

  const createChildOptions = useMemo(
    () =>
      (children.data ?? []).map((c) => ({
        value: recordId(c),
        label: c.name,
      })),
    [children.data]
  );

  const executeResolve = async (concernId: string, status: 'resolved' | 'dismissed') => {
    setPendingResolve(null);
    if (!resolutionText.trim() && status === 'resolved') {
      setActionError('Enter clinical guidance or a resolution note.');
      return;
    }
    setActionError(null);
    setFeedback(null);
    setSubmittingResolution(true);
    try {
      if (status === 'resolved') {
        await data.concerns.resolve(concernId, resolutionText.trim());
      } else {
        await data.concerns.dismiss(
          concernId,
          resolutionText.trim() || 'Dismissed by clinical supervisor'
        );
      }
      setResolvingId(null);
      setResolutionText('');
      await concerns.reload();
      setFeedback(
        status === 'resolved'
          ? 'Clinical concern marked resolved and recorded.'
          : 'Concern dismissed.'
      );
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setSubmittingResolution(false);
    }
  };

  const executeCreate = async () => {
    setConfirmCreate(false);
    if (!newChildId) {
      setCreateError('Select a child profile for this concern.');
      return;
    }
    if (!newDescription.trim()) {
      setCreateError('Describe the clinical concern before submitting.');
      return;
    }
    setCreateError(null);
    setFeedback(null);
    setCreating(true);
    try {
      await data.concerns.create(newChildId, newCategory, newDescription.trim());
      setNewDescription('');
      setShowCreateForm(false);
      await concerns.reload();
      setFeedback('Clinical concern logged and queued for team review.');
    } catch (e) {
      setCreateError(asMessage(e));
    } finally {
      setCreating(false);
    }
  };

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={concerns.loading}
          onRefresh={() => void concerns.reload()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        eyebrow="Clinical Supervision"
        title="Clinical Concerns"
        subtitle="Track, review, and resolve observations raised by caregivers and clinicians."
        onBack={goBack}
        rightAction={
          caps.canCreateConcern ? (
            <Button
              label={showCreateForm ? 'Close' : 'Report'}
              variant={showCreateForm ? 'outline' : 'primary'}
              size="small"
              leadingIcon={showCreateForm ? 'x' : 'plus'}
              fullWidth={false}
              onPress={() => setShowCreateForm((p) => !p)}
            />
          ) : undefined
        }
      />

      {feedback ? (
        <View style={{ marginBottom: space.md }}>
          <NoticeBanner tone="teal" title="Concerns Updated" message={feedback} />
        </View>
      ) : null}

      {/* Filter Tabs & Child Selector */}
      <View style={localStyles.filterRow}>
        {(
          [
            { id: 'open', label: 'Open Queue' },
            { id: 'resolved', label: 'Resolved' },
            { id: 'all', label: 'All Concerns' },
          ] as const
        ).map((tab) => {
          const active = activeTab === tab.id;
          return (
            <Pressable
              key={tab.id}
              accessibilityRole="button"
              accessibilityState={{ selected: active }}
              onPress={() => setActiveTab(tab.id)}
              style={[localStyles.tabChip, active && localStyles.tabChipActive]}
            >
              <Text style={[localStyles.tabChipText, active && localStyles.tabChipTextActive]}>
                {tab.label}
              </Text>
            </Pressable>
          );
        })}
      </View>

      {filterChildOptions.length > 2 ? (
        <SelectField
          label="Filter by Child"
          value={selectedChildId}
          options={filterChildOptions}
          onSelect={(val) => setSelectedChildId(val)}
          leadingIcon="users"
        />
      ) : null}

      {/* Create Concern Card */}
      {showCreateForm && caps.canCreateConcern ? (
        <Card
          variant="information"
          leadingIcon="info"
          eyebrow="New Concern"
          title="Report Clinical Concern"
          subtitle="Alerts the child's lead clinician and attending team."
          style={{ marginBottom: space.lg }}
        >
          <SelectField
            label="Child Profile"
            value={newChildId}
            options={createChildOptions}
            onSelect={(val) => setNewChildId(val)}
            placeholder="Select child…"
            leadingIcon="users"
            required
          />

          <Text style={localStyles.subLabel}>Concern Category</Text>
          <View style={localStyles.categoryRow}>
            {CONCERN_CATEGORIES.map((cat) => {
              const selected = newCategory === cat.key;
              return (
                <Pressable
                  key={cat.key}
                  accessibilityRole="button"
                  accessibilityState={{ selected }}
                  onPress={() => setNewCategory(cat.key)}
                  style={[localStyles.catChip, selected && localStyles.catChipActive]}
                >
                  <Text style={[localStyles.catChipText, selected && localStyles.catChipTextActive]}>
                    {cat.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          <FormField
            label="Clinical Observation Details"
            placeholder="Describe what happened, frequency, triggers, or questions for the care team..."
            value={newDescription}
            onChange={setNewDescription}
            type="multiline"
            required
          />

          <InlineError message={createError} />

          <View style={localStyles.formActions}>
            <Button
              label="Cancel"
              variant="outline"
              size="small"
              fullWidth={false}
              onPress={() => setShowCreateForm(false)}
            />
            <Button
              label="Submit Concern"
              variant="primary"
              size="small"
              leadingIcon="check"
              fullWidth={false}
              loading={creating}
              onPress={() => {
                if (!newChildId) {
                  setCreateError('Select a child profile for this concern.');
                  return;
                }
                if (!newDescription.trim()) {
                  setCreateError('Describe the clinical concern before submitting.');
                  return;
                }
                setCreateError(null);
                setConfirmCreate(true);
              }}
            />
          </View>
        </Card>
      ) : null}

      <SectionHeader
        title={
          activeTab === 'open'
            ? 'Open Review Queue'
            : activeTab === 'resolved'
              ? 'Resolved Concerns'
              : 'All Recorded Concerns'
        }
        count={concerns.data?.length ?? 0}
      />

      <LoadState
        loading={concerns.loading}
        error={concerns.error}
        retry={() => void concerns.reload()}
      >
        {concerns.data && concerns.data.length > 0 ? (
          concerns.data.map((concern) => {
            const cid = concern.child_id;
            const childName = childMap.get(cid) || 'Assigned Child';
            const isResolving = resolvingId === concern._id;
            const isOpen = concern.status === 'open' || concern.status === 'in_progress';
            const catMeta = findConcernCategoryMeta(concern.category);

            return (
              <Card key={concern._id} variant="standard" style={localStyles.concernCard}>
                <View style={localStyles.cardHeader}>
                  <View style={localStyles.childMeta}>
                    <Text style={localStyles.childName}>{childName}</Text>
                    <Text style={localStyles.reportedBy}>
                      Reported by {roleTitle(concern.created_by_role)}
                      {concern.created_at ? ` · ${prettyDate(concern.created_at)}` : ''}
                    </Text>
                  </View>
                  <View style={localStyles.badgeCluster}>
                    <Tag tone={catMeta.tone} size="compact">
                      {catMeta.label}
                    </Tag>
                    <StatusBadge status={concern.status} size="compact" />
                  </View>
                </View>

                <Text style={localStyles.descriptionText}>{concern.description}</Text>

                {concern.resolution ? (
                  <View style={localStyles.resolutionBox}>
                    <Text style={localStyles.resolutionTitle}>Clinical Resolution & Guidance</Text>
                    <Text style={localStyles.resolutionBody}>{concern.resolution}</Text>
                    {concern.resolved_at ? (
                      <Text style={localStyles.resolutionDate}>
                        Resolved {prettyDate(concern.resolved_at)}
                      </Text>
                    ) : null}
                  </View>
                ) : null}

                {isOpen && caps.canResolveConcern ? (
                  <View style={localStyles.resolveContainer}>
                    {isResolving ? (
                      <View style={localStyles.resolveForm}>
                        <FormField
                          label="Clinical Guidance / Resolution Note"
                          placeholder="Document action taken or guidance shared..."
                          value={resolutionText}
                          onChange={setResolutionText}
                          type="multiline"
                          required
                        />
                        <InlineError message={actionError} />
                        <View style={localStyles.formActions}>
                          <Button
                            label="Cancel"
                            variant="outline"
                            size="small"
                            fullWidth={false}
                            onPress={() => {
                              setResolvingId(null);
                              setResolutionText('');
                              setActionError(null);
                            }}
                          />
                          <Button
                            label="Dismiss"
                            variant="ghost"
                            size="small"
                            fullWidth={false}
                            loading={submittingResolution}
                            onPress={() =>
                              setPendingResolve({ id: concern._id, action: 'dismissed' })
                            }
                          />
                          <Button
                            label="Mark Resolved"
                            variant="primary"
                            size="small"
                            leadingIcon="check"
                            fullWidth={false}
                            loading={submittingResolution}
                            onPress={() => {
                              if (!resolutionText.trim()) {
                                setActionError('Enter a clinical resolution note before resolving.');
                                return;
                              }
                              setActionError(null);
                              setPendingResolve({ id: concern._id, action: 'resolved' });
                            }}
                          />
                        </View>
                      </View>
                    ) : (
                      <View style={localStyles.itemActions}>
                        <Button
                          label="Open Child Profile"
                          variant="outline"
                          size="small"
                          leadingIcon="user"
                          fullWidth={false}
                          onPress={() =>
                            router.push({ pathname: '/(app)/child/[id]', params: { id: cid } })
                          }
                        />
                        <Button
                          label="Review & Resolve"
                          variant="secondary"
                          size="small"
                          leadingIcon="edit"
                          fullWidth={false}
                          onPress={() => {
                            setResolvingId(concern._id);
                            setResolutionText('');
                            setActionError(null);
                          }}
                        />
                      </View>
                    )}
                  </View>
                ) : (
                  <View style={localStyles.itemActions}>
                    <Button
                      label="Open Child Profile"
                      variant="outline"
                      size="small"
                      leadingIcon="user"
                      fullWidth={false}
                      onPress={() =>
                        router.push({ pathname: '/(app)/child/[id]', params: { id: cid } })
                      }
                    />
                  </View>
                )}
              </Card>
            );
          })
        ) : (
          <EmptyState
            title={activeTab === 'open' ? 'No open concerns' : 'No concerns recorded'}
            detail="Observations or questions raised by parents and clinicians appear here."
            icon="check-circle"
          />
        )}
      </LoadState>

      <ConfirmationDialog
        visible={confirmCreate}
        title="Submit Clinical Concern?"
        message={`Log this ${findConcernCategoryMeta(newCategory).label} concern for ${childMap.get(newChildId) || 'the selected child'} and notify the care team?`}
        confirmLabel="Submit Concern"
        loading={creating}
        onCancel={() => setConfirmCreate(false)}
        onConfirm={() => void executeCreate()}
      />

      <ConfirmationDialog
        visible={pendingResolve !== null}
        title={
          pendingResolve?.action === 'dismissed'
            ? 'Dismiss Clinical Concern?'
            : 'Resolve Clinical Concern?'
        }
        message={
          pendingResolve?.action === 'dismissed'
            ? 'Mark this concern as dismissed and record the optional note?'
            : 'Mark this concern as resolved and save your clinical guidance?'
        }
        confirmLabel={pendingResolve?.action === 'dismissed' ? 'Dismiss' : 'Mark Resolved'}
        loading={submittingResolution}
        onCancel={() => setPendingResolve(null)}
        onConfirm={() => {
          if (pendingResolve) {
            void executeResolve(pendingResolve.id, pendingResolve.action);
          }
        }}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  filterRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.md,
  },
  tabChip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs + 2,
    borderRadius: radius.chip,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    minHeight: 38,
    justifyContent: 'center',
  },
  tabChipActive: {
    backgroundColor: colors.primaryPale,
    borderColor: colors.primary,
  },
  tabChipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  tabChipTextActive: {
    color: colors.primary,
    fontWeight: typography.weight.semibold,
  },
  subLabel: {
    ...typographyStyles.label,
    color: colors.textSecondary,
    marginBottom: space.xs,
  },
  categoryRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.md,
  },
  catChip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs + 2,
    borderRadius: radius.chip,
    backgroundColor: colors.surfaceSecondary,
    borderWidth: borders.thin,
    borderColor: colors.border,
    minHeight: 36,
    justifyContent: 'center',
  },
  catChipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  catChipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  catChipTextActive: {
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
  concernCard: {
    marginBottom: space.md,
    gap: space.sm,
  },
  cardHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  childMeta: {
    flex: 1,
    minWidth: 160,
  },
  childName: {
    ...typographyStyles.cardTitle,
  },
  reportedBy: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  badgeCluster: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  descriptionText: {
    ...typographyStyles.body,
  },
  resolutionBox: {
    padding: space.md,
    backgroundColor: colors.surfaceSoftTeal,
    borderRadius: radius.md,
    borderLeftWidth: 3,
    borderLeftColor: colors.accent,
    gap: 4,
  },
  resolutionTitle: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.accentDeep,
  },
  resolutionBody: {
    ...typographyStyles.body,
  },
  resolutionDate: {
    ...typographyStyles.caption,
  },
  resolveContainer: {
    marginTop: space.xs,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  resolveForm: {
    gap: space.xs,
  },
  itemActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.xs,
  },
});
