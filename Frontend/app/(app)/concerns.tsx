import React, { useState } from 'react';
import { Alert, Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import type { Concern, Child } from '../../src/data/domain';
import { prettyDate, recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { asMessage } from '../../src/api/client';
import {
  Action,
  AppHeader,
  Empty,
  InlineError,
  Input,
  LoadState,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  type Tone,
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { color, round, space, typography } from '../../src/theme/tokens';
import { useSafeBack } from '../../src/navigation/back';

const CATEGORIES = [
  { key: 'tantrum', label: 'Tantrum', tone: 'red' as Tone },
  { key: 'behavior', label: 'Behavior', tone: 'amber' as Tone },
  { key: 'health', label: 'Health', tone: 'red' as Tone },
  { key: 'regression', label: 'Regression', tone: 'amber' as Tone },
  { key: 'activity', label: 'Activity', tone: 'teal' as Tone },
  { key: 'other', label: 'Other', tone: 'neutral' as Tone },
];

export default function ConcernsScreen() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const user = state.user!;
  const role = user.role;
  const params = useLocalSearchParams<{ childId?: string }>();
  const initialChildId = typeof params.childId === 'string' ? params.childId : undefined;

  const [activeTab, setActiveTab] = useState<'open' | 'resolved' | 'all'>('open');
  const [selectedChildId, setSelectedChildId] = useState<string | undefined>(initialChildId);
  const [showRaiseModal, setShowRaiseModal] = useState(false);

  // New Concern Form State
  const [newCategory, setNewCategory] = useState('behavior');
  const [newDescription, setNewDescription] = useState('');
  const [newChildId, setNewChildId] = useState(initialChildId || '');
  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);

  // Resolution State
  const [resolvingId, setResolvingId] = useState<string | null>(null);
  const [resolutionText, setResolutionText] = useState('');
  const [submittingResolution, setSubmittingResolution] = useState(false);
  const [actionError, setActionError] = useState<string | null>(null);

  const children = useRemote<Child[]>(() => data.children.list(), []);
  const concerns = useRemote<Concern[]>(
    () => data.concerns.list(selectedChildId, activeTab === 'all' ? undefined : activeTab),
    [selectedChildId, activeTab]
  );

  const canReview = role === 'lead_therapist' || role === 'center_head' || role === 'therapist';
  const canCreate = role === 'parent' || role === 'therapist' || role === 'lead_therapist' || role === 'clinical_psychologist';

  const childMap = React.useMemo(() => {
    const map = new Map<string, string>();
    for (const c of children.data ?? []) {
      map.set(recordId(c), c.name);
    }
    return map;
  }, [children.data]);

  const handleResolve = async (concernId: string, status: 'resolved' | 'dismissed') => {
    if (!resolutionText.trim() && status === 'resolved') {
      setActionError('Please provide clinical guidance or a resolution note.');
      return;
    }
    setActionError(null);
    setSubmittingResolution(true);
    try {
      if (status === 'resolved') {
        await data.concerns.resolve(concernId, resolutionText.trim());
      } else {
        await data.concerns.dismiss(concernId, resolutionText.trim() || 'Dismissed by supervisory clinician');
      }
      setResolvingId(null);
      setResolutionText('');
      await concerns.reload();
      Alert.alert(
        status === 'resolved' ? 'Concern Resolved' : 'Concern Dismissed',
        'Clinical resolution record has been saved and shared with the care team.'
      );
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setSubmittingResolution(false);
    }
  };

  const handleCreate = async () => {
    if (!newChildId) {
      setCreateError('Please select a child for this concern.');
      return;
    }
    if (!newDescription.trim()) {
      setCreateError('Please enter details of the clinical concern.');
      return;
    }
    setCreateError(null);
    setCreating(true);
    try {
      await data.concerns.create(newChildId, newCategory, newDescription.trim());
      setNewDescription('');
      setShowRaiseModal(false);
      await concerns.reload();
      Alert.alert('Concern Submitted', 'Your concern has been queued for supervisory review.');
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
          tintColor={color.primary}
        />
      }
    >
      <AppHeader
        title="Clinical Concern Management"
        subtitle="Review, supervise, and resolve caregiver and therapy concerns."
        onBack={goBack}
      />

      {/* Action Header */}
      <View style={localStyles.topBar}>
        <View style={localStyles.filterRow}>
          {(['open', 'resolved', 'all'] as const).map((tab) => {
            const active = activeTab === tab;
            return (
              <Pressable
                key={tab}
                onPress={() => setActiveTab(tab)}
                style={[localStyles.tabChip, active && localStyles.tabChipActive]}
              >
                <Text style={[localStyles.tabChipText, active && localStyles.tabChipTextActive]}>
                  {tab === 'open' ? 'Open Concerns' : tab === 'resolved' ? 'Resolved' : 'All Concerns'}
                </Text>
              </Pressable>
            );
          })}
        </View>

        {canCreate ? (
          <Action
            label={showRaiseModal ? 'Cancel' : 'Report Concern'}
            icon={showRaiseModal ? 'refresh' : 'plus'}
            secondary={!showRaiseModal}
            compact
            onPress={() => setShowRaiseModal(!showRaiseModal)}
          />
        ) : null}
      </View>

      {/* Raise Concern Form */}
      {showRaiseModal ? (
        <Panel style={localStyles.raisePanel}>
          <SectionHeading>Report New Clinical Concern</SectionHeading>
          <Text style={localStyles.formHint}>
            Concerns notify the lead therapist and attending clinical team immediately.
          </Text>

          {/* Child Selection */}
          <Text style={localStyles.inputLabel}>Select Child</Text>
          <View style={localStyles.childPillRow}>
            {(children.data ?? []).map((c) => {
              const cid = recordId(c);
              const selected = newChildId === cid;
              return (
                <Pressable
                  key={cid}
                  onPress={() => setNewChildId(cid)}
                  style={[localStyles.childPill, selected && localStyles.childPillSelected]}
                >
                  <Text style={[localStyles.childPillText, selected && localStyles.childPillTextSelected]}>
                    {c.name}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {/* Category Selection */}
          <Text style={[localStyles.inputLabel, { marginTop: space.sm }]}>Category</Text>
          <View style={localStyles.categoryPillRow}>
            {CATEGORIES.map((cat) => {
              const selected = newCategory === cat.key;
              return (
                <Pressable
                  key={cat.key}
                  onPress={() => setNewCategory(cat.key)}
                  style={[localStyles.catPill, selected && localStyles.catPillSelected]}
                >
                  <Text style={[localStyles.catPillText, selected && localStyles.catPillTextSelected]}>
                    {cat.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          <Input
            label="Description of Concern"
            placeholder="Describe what occurred, context, frequency, or triggers..."
            value={newDescription}
            onChange={setNewDescription}
            multiline
          />

          <InlineError message={createError} />

          <Action
            label="Submit Concern"
            busy={creating}
            icon="check"
            onPress={() => void handleCreate()}
          />
        </Panel>
      ) : null}

      {/* Concerns List */}
      <SectionHeading count={concerns.data?.length}>
        {activeTab === 'open' ? 'Open Review Queue' : activeTab === 'resolved' ? 'Resolved Concerns' : 'All Concerns'}
      </SectionHeading>

      <LoadState loading={concerns.loading} error={concerns.error} retry={() => void concerns.reload()}>
        {concerns.data && concerns.data.length > 0 ? (
          concerns.data.map((concern) => {
            const cid = concern.child_id;
            const childName = childMap.get(cid) || 'Assigned Child';
            const isResolving = resolvingId === concern._id;
            const isOpen = concern.status === 'open' || concern.status === 'in_progress';
            const catMeta = CATEGORIES.find((c) => c.key === concern.category) || { label: concern.category, tone: 'neutral' as Tone };

            return (
              <Panel key={concern._id} style={localStyles.concernCard}>
                <View style={localStyles.cardHeader}>
                  <View style={localStyles.childMeta}>
                    <Text style={localStyles.childName}>{childName}</Text>
                    <Text style={localStyles.reportedBy}>
                      Reported by {concern.created_by_role} · {prettyDate(concern.created_at)}
                    </Text>
                  </View>
                  <View style={{ flexDirection: 'row', gap: space.xs }}>
                    <Tag tone={catMeta.tone} size="compact">
                      {catMeta.label}
                    </Tag>
                    <Tag tone={isOpen ? 'amber' : concern.status === 'resolved' ? 'teal' : 'neutral'} size="compact">
                      {concern.status.toUpperCase()}
                    </Tag>
                  </View>
                </View>

                <Text style={localStyles.descriptionText}>{concern.description}</Text>

                {/* Resolution note if already resolved */}
                {concern.resolution ? (
                  <View style={localStyles.resolutionBox}>
                    <Text style={localStyles.resolutionTitle}>Clinical Resolution & Guidance:</Text>
                    <Text style={localStyles.resolutionBody}>{concern.resolution}</Text>
                    {concern.resolved_at ? (
                      <Text style={localStyles.resolutionDate}>
                        Resolved {prettyDate(concern.resolved_at)}
                      </Text>
                    ) : null}
                  </View>
                ) : null}

                {/* Inline Action for Reviewers */}
                {isOpen && canReview ? (
                  <View style={{ marginTop: space.sm }}>
                    {isResolving ? (
                      <View style={localStyles.resolveForm}>
                        <Input
                          label="Clinical Guidance Note"
                          placeholder="Document supervisory guidance or action taken..."
                          value={resolutionText}
                          onChange={setResolutionText}
                          multiline
                        />
                        <InlineError message={actionError} />
                        <View style={localStyles.buttonRow}>
                          <Action
                            label="Cancel"
                            secondary
                            compact
                            onPress={() => {
                              setResolvingId(null);
                              setResolutionText('');
                              setActionError(null);
                            }}
                          />
                          <Action
                            label="Dismiss"
                            secondary
                            compact
                            busy={submittingResolution}
                            onPress={() => void handleResolve(concern._id, 'dismissed')}
                          />
                          <Action
                            label="Resolve"
                            compact
                            busy={submittingResolution}
                            icon="check"
                            onPress={() => void handleResolve(concern._id, 'resolved')}
                          />
                        </View>
                      </View>
                    ) : (
                      <Action
                        label="Review & Resolve"
                        secondary
                        compact
                        icon="edit"
                        onPress={() => {
                          setResolvingId(concern._id);
                          setResolutionText('');
                          setActionError(null);
                        }}
                      />
                    )}
                  </View>
                ) : null}
              </Panel>
            );
          })
        ) : (
          <Empty
            title={activeTab === 'open' ? 'No Open Concerns' : 'No Concerns Found'}
            detail="There are no clinical concerns recorded in this view."
            icon="check-circle"
          />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  topBar: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.sm,
    marginBottom: space.md,
  },
  filterRow: {
    flexDirection: 'row',
    gap: space.xs,
  },
  tabChip: {
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    borderRadius: round.full,
    backgroundColor: color.surfaceMuted,
    borderWidth: 1,
    borderColor: color.border,
  },
  tabChipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primary,
  },
  tabChipText: {
    fontSize: typography.size.small,
    fontWeight: '500',
    color: color.inkSecondary,
  },
  tabChipTextActive: {
    color: color.primary,
    fontWeight: '700',
  },
  raisePanel: {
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
  categoryPillRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.md,
  },
  catPill: {
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    borderRadius: round.full,
    backgroundColor: color.surfaceMuted,
    borderWidth: 1,
    borderColor: color.border,
  },
  catPillSelected: {
    backgroundColor: color.tealPale,
    borderColor: color.teal,
  },
  catPillText: {
    fontSize: typography.size.small,
    color: color.inkSecondary,
  },
  catPillTextSelected: {
    color: color.teal,
    fontWeight: '700',
  },
  concernCard: {
    marginBottom: space.sm,
  },
  cardHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    marginBottom: space.xs,
  },
  childMeta: {
    flex: 1,
    marginRight: space.sm,
  },
  childName: {
    fontSize: typography.size.titleSm,
    fontWeight: '700',
    color: color.ink,
  },
  reportedBy: {
    fontSize: typography.size.tiny,
    color: color.inkMuted,
    marginTop: 2,
  },
  descriptionText: {
    fontSize: typography.size.body,
    color: color.ink,
    lineHeight: 20,
    marginTop: space.xs,
  },
  resolutionBox: {
    marginTop: space.sm,
    padding: space.sm,
    backgroundColor: color.tealPale,
    borderRadius: round.md,
    borderLeftWidth: 3,
    borderLeftColor: color.teal,
  },
  resolutionTitle: {
    fontSize: typography.size.small,
    fontWeight: '700',
    color: color.teal,
  },
  resolutionBody: {
    fontSize: typography.size.small,
    color: color.ink,
    marginTop: 2,
  },
  resolutionDate: {
    fontSize: typography.size.tiny,
    color: color.inkMuted,
    marginTop: space.xs,
  },
  resolveForm: {
    marginTop: space.xs,
    paddingTop: space.xs,
    borderTopWidth: 1,
    borderTopColor: color.border,
  },
  buttonRow: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    gap: space.xs,
    marginTop: space.xs,
  },
});
