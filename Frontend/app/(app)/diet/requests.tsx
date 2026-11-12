import React, { useMemo, useState } from 'react';
import { Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import { createDietRequestPayload, transitionDietRequest } from '../../../src/api/dietRequests';
import { data } from '../../../src/data/repositories';
import { prettyDate, recordId, type Child, type DietRequestItem, type User } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import { isValidObjectId } from '../../../src/components/child/helpers';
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
  SelectField,
  Tag,
} from '../../../src/components/Ui';
import {
  DietPlanStatus,
  NutritionSectionHeader,
  filterDietRequests,
  resolveDietRequestCapabilities,
  type DietRequestFilter,
} from '../../../src/components/nutrition';
import { borders, colors, radius, space, typography, typographyStyles } from '../../../src/theme/tokens';
import { useSafeBack } from '../../../src/navigation/back';

const QUEUE_FILTERS: readonly { key: DietRequestFilter; label: string }[] = [
  { key: 'all', label: 'All Referrals' },
  { key: 'active', label: 'Active Queue' },
  { key: 'completed', label: 'Completed' },
];

export default function DietQueue() {
  const { childId } = useLocalSearchParams<{ childId?: string }>();
  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();
  const role = state.user?.role;
  const queueCaps = resolveDietRequestCapabilities(role);
  const canView = queueCaps.canViewQueue;
  const canCreate = queueCaps.canCreate;
  const canAssign = queueCaps.canAssignDietician;

  const initialChild = typeof childId === 'string' && isValidObjectId(childId) ? childId : '';
  const [formChild, setFormChild] = useState(initialChild);
  const [reason, setReason] = useState('');
  const [notes, setNotes] = useState('');
  const [filter, setFilter] = useState<DietRequestFilter>('all');
  const [searchQuery, setSearchQuery] = useState('');
  const [busy, setBusy] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);
  const [confirmSubmitOpen, setConfirmSubmitOpen] = useState(false);

  const requests = useRemote<DietRequestItem[]>(
    () => (canView ? (data.utility.dietRequests() as unknown as Promise<DietRequestItem[]>) : Promise.resolve([])),
    [state.user?._id, role]
  );

  const children = useRemote<Child[]>(
    () => (canView ? data.children.list() : Promise.resolve([])),
    [canView, state.user?._id]
  );

  const dieticians = useRemote<User[]>(
    () => (canAssign ? data.users.staff('dietician') : Promise.resolve([])),
    [canAssign, state.user?._id]
  );

  const childMap = useMemo(() => {
    const map = new Map<string, Child>();
    for (const c of children.data ?? []) {
      map.set(recordId(c), c);
    }
    return map;
  }, [children.data]);

  const childNames = useMemo(() => {
    const map = new Map<string, string>();
    for (const c of children.data ?? []) {
      map.set(recordId(c), c.name);
    }
    return map;
  }, [children.data]);

  const dieticianOptions = useMemo(
    () =>
      (dieticians.data ?? []).map((u) => ({
        value: recordId(u),
        label: u.name,
        description: u.email || u.phone || 'Clinical Dietician',
      })),
    [dieticians.data]
  );

  const dieticianNames = useMemo(() => {
    const map = new Map<string, string>();
    for (const u of dieticians.data ?? []) {
      map.set(recordId(u), u.name);
    }
    return map;
  }, [dieticians.data]);

  const childOptions = useMemo(
    () =>
      (children.data ?? []).map((c) => {
        const dt = c.nutrition_profile?.diet_type;
        return {
          value: recordId(c),
          label: c.name,
          description: typeof dt === 'string' && dt.trim() ? dt.trim() : 'Active Child Profile',
        };
      }),
    [children.data]
  );

  const visibleRequests = useMemo(
    () => filterDietRequests(requests.data ?? [], filter, searchQuery, childNames),
    [requests.data, filter, searchQuery, childNames]
  );

  if (!canView) {
    return (
      <Screen>
        <PageHeader title="Nutrition Requests" onBack={goBack} />
        <EmptyState
          title="Access Restricted"
          detail="You do not have clinical permission to access the nutrition consultation queue."
          icon="shield"
        />
      </Screen>
    );
  }

  async function create() {
    if (busy) return;
    setConfirmSubmitOpen(false);
    let payload: ReturnType<typeof createDietRequestPayload>;
    try {
      payload = createDietRequestPayload({ childId: formChild, reason, notes });
    } catch (e) {
      setError(asMessage(e));
      return;
    }
    setBusy('create');
    setError(null);
    setFeedback(null);
    try {
      await api.post('/diet-requests', payload);
      setReason('');
      setNotes('');
      setFeedback('Diet plan referral registered and added to the clinical queue.');
      await requests.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy('');
    }
  }

  async function advance(item: DietRequestItem, next: 'accepted' | 'in_progress') {
    const reqId = recordId(item);
    if (busy || !reqId) return;
    let action: ReturnType<typeof transitionDietRequest>;
    try {
      action = transitionDietRequest(reqId, item.status, next);
    } catch (e) {
      setError(asMessage(e));
      return;
    }
    setBusy(reqId);
    setError(null);
    setFeedback(null);
    try {
      await api.patch(action.path, action.body);
      setFeedback(
        next === 'accepted'
          ? 'Referral accepted for nutrition evaluation.'
          : 'Referral moved to In Progress.'
      );
      await requests.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy('');
    }
  }

  async function assignDietician(reqId: string, dieticianId: string) {
    if (!canAssign || busy) return;
    setBusy(reqId);
    setError(null);
    setFeedback(null);
    try {
      await data.dietRequests.update(reqId, { assigned_dietician_id: dieticianId });
      setFeedback('Assigned clinical dietician updated.');
      await requests.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy('');
    }
  }

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={requests.loading}
          onRefresh={() => void requests.reload()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        eyebrow="Clinical Nutrition Coordination"
        title="Nutrition Requests"
        subtitle="Dietician Consultation Queue"
        onBack={goBack}
      />

      {canCreate ? (
        <Card variant="clinical">
          <NutritionSectionHeader
            title="New Nutrition Evaluation Referral"
            icon="diet"
          />
          {childOptions.length > 0 ? (
            <SelectField
              label="Child"
              value={formChild || null}
              options={childOptions}
              placeholder="Select authorized child…"
              onSelect={setFormChild}
              required
            />
          ) : null}
          <FormField
            label="Clinical Reason & Symptoms"
            value={reason}
            onChange={setReason}
            type="multiline"
            placeholder="e.g. Selective eating, sensory food refusal, gastrointestinal discomfort..."
            required
          />
          <FormField
            label="Additional Dietary Observations (Optional)"
            value={notes}
            onChange={setNotes}
            type="multiline"
            placeholder="Family mealtime routines, known texture preferences..."
          />
          <Button
            label="Submit Request to Dietician"
            variant="primary"
            leadingIcon="check"
            loading={busy === 'create'}
            disabled={!formChild || !reason.trim() || Boolean(busy)}
            onPress={() => setConfirmSubmitOpen(true)}
          />
        </Card>
      ) : null}

      {feedback ? <NoticeBanner tone="teal" title="Queue Updated" message={feedback} /> : null}
      <InlineError message={error} />

      <Card variant="standard" padding="compact">
        <View style={localStyles.filterRow}>
          {QUEUE_FILTERS.map((item) => {
            const active = filter === item.key;
            return (
              <Pressable
                key={item.key}
                accessibilityRole="button"
                accessibilityState={{ selected: active }}
                onPress={() => setFilter(item.key)}
                style={[localStyles.filterChip, active && localStyles.filterChipActive]}
              >
                <Text style={[localStyles.filterText, active && localStyles.filterTextActive]}>
                  {item.label}
                </Text>
              </Pressable>
            );
          })}
        </View>
        <FormField
          label="Filter Referrals"
          placeholder="Search by child name, clinical reason, or notes…"
          value={searchQuery}
          onChange={setSearchQuery}
        />
      </Card>

      <NutritionSectionHeader
        title="Centre Consultation Queue"
        count={visibleRequests.length}
        icon="diet"
      />

      <LoadState loading={requests.loading} error={requests.error} retry={() => void requests.reload()}>
        {visibleRequests.length > 0 ? (
          <View style={localStyles.listStack}>
            {visibleRequests.map((row) => {
              const key = recordId(row);
              const status = String(row.status || 'requested').toLowerCase();
              const itemCaps = resolveDietRequestCapabilities(role, status);
              const childRecord = childMap.get(row.child_id);
              const childLabel = childRecord?.name || 'Assigned Child';
              const rawAllergies = childRecord?.nutrition_profile?.allergies;
              const allergies = Array.isArray(rawAllergies)
                ? rawAllergies.map(String).filter(Boolean)
                : [];
              const assignedName = row.assigned_dietician_id
                ? dieticianNames.get(row.assigned_dietician_id) || 'Assigned dietician'
                : 'Unassigned';

              return (
                <Card key={key || String(row.child_id)} variant="standard">
                  <View style={localStyles.requestHeader}>
                    <View style={localStyles.titleCol}>
                      <Text style={localStyles.childName}>{childLabel}</Text>
                      <Text style={localStyles.requestTitle}>
                        {row.reason || 'Diet plan requested'}
                      </Text>
                      <Text style={localStyles.metaText}>
                        Assigned: {assignedName}
                        {row.created_at ? ` · ${prettyDate(row.created_at)}` : ''}
                      </Text>
                    </View>
                    <DietPlanStatus status={status} />
                  </View>

                  {allergies.length > 0 ? (
                    <View style={localStyles.allergyRow}>
                      <Tag tone="amber" size="compact" icon="alert-triangle">
                        {`Allergies: ${allergies.join(', ')}`}
                      </Tag>
                    </View>
                  ) : null}

                  {row.notes ? <Text style={localStyles.notesText}>{row.notes}</Text> : null}

                  {canAssign && dieticianOptions.length > 0 ? (
                    <View style={localStyles.assignBox}>
                      <SelectField
                        label="Assign Clinical Dietician"
                        value={row.assigned_dietician_id ?? null}
                        options={dieticianOptions}
                        placeholder="Select dietician…"
                        disabled={Boolean(busy)}
                        onSelect={(val) => void assignDietician(key, val)}
                      />
                    </View>
                  ) : null}

                  <View style={localStyles.actionsRow}>
                    {itemCaps.canAdvanceToAccepted ? (
                      <Button
                        label="Accept Referral"
                        variant="secondary"
                        size="small"
                        fullWidth={false}
                        loading={busy === key}
                        disabled={Boolean(busy)}
                        onPress={() => void advance(row, 'accepted')}
                      />
                    ) : null}

                    {itemCaps.canAdvanceToInProgress ? (
                      <Button
                        label="Start Nutrition Plan"
                        variant="secondary"
                        size="small"
                        fullWidth={false}
                        loading={busy === key}
                        disabled={Boolean(busy)}
                        onPress={() => void advance(row, 'in_progress')}
                      />
                    ) : null}

                    {itemCaps.canAuthorPlanForRequest ? (
                      <Button
                        label="Author Diet Plan"
                        variant="primary"
                        size="small"
                        leadingIcon="diet"
                        fullWidth={false}
                        disabled={!isValidObjectId(row.child_id)}
                        onPress={() =>
                          router.push({
                            pathname: '/(app)/diet/new',
                            params: { childId: row.child_id, requestId: key },
                          })
                        }
                      />
                    ) : null}

                    {isValidObjectId(row.child_id) ? (
                      <Button
                        label="Open Child Profile"
                        variant="outline"
                        size="small"
                        fullWidth={false}
                        onPress={() =>
                          router.push({
                            pathname: '/(app)/child/[id]',
                            params: { id: row.child_id, tab: 'diet' },
                          })
                        }
                      />
                    ) : null}
                  </View>
                </Card>
              );
            })}
          </View>
        ) : (
          <EmptyState
            title="No Matching Requests"
            detail="No nutrition referrals match the selected status or search filter."
            icon="diet"
          />
        )}
      </LoadState>

      <ConfirmationDialog
        visible={confirmSubmitOpen}
        title="Submit Nutrition Request?"
        message="Send this formal nutrition referral to the centre dietician team?"
        confirmLabel="Submit Referral"
        loading={busy === 'create'}
        onConfirm={() => void create()}
        onCancel={() => setConfirmSubmitOpen(false)}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  filterRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  filterChip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surfaceMuted,
  },
  filterChipActive: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  filterText: {
    ...typographyStyles.caption,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  filterTextActive: {
    color: colors.primaryForeground,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  listStack: {
    gap: space.sm,
  },
  requestHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  titleCol: {
    flex: 1,
    minWidth: 0,
    gap: 2,
  },
  childName: {
    ...typographyStyles.label,
    color: colors.accentDeep,
  },
  requestTitle: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  metaText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  allergyRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    marginTop: space.xs,
  },
  notesText: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
    marginTop: space.xs,
  },
  assignBox: {
    marginTop: space.sm,
  },
  actionsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.md,
  },
});
