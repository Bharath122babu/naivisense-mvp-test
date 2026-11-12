import React, { useState } from 'react';
import { Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import {
  asEnrollmentEntries,
  filterEnrollmentEntries,
  MANAGED_KINDS,
  type EnrollmentEntry,
  type EnrollmentKind,
} from '../../src/api/enrollmentDirectory';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  ConfirmationDialog,
  Empty,
  Heading,
  InlineError,
  Input,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  Screen,
  SearchField,
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, colors, radius, typography } from '../../src/theme/tokens';
import { Icon } from '../../src/components/Icons';
import { useSafeBack } from '../../src/navigation/back';

const choices: readonly (EnrollmentKind | 'all')[] = ['all', ...MANAGED_KINDS];

async function loadDirectory(deleted: boolean): Promise<EnrollmentEntry[]> {
  const parts = await Promise.all(
    MANAGED_KINDS.map(async (kind) => {
      const url =
        kind === 'child'
          ? deleted
            ? '/children/deleted'
            : '/children'
          : deleted
          ? '/users/deleted'
          : '/users/staff';
      const rows = await api.get<unknown>(url, kind === 'child' ? undefined : { role: kind });
      return asEnrollmentEntries(kind, rows, deleted);
    })
  );
  return parts.flat();
}

export default function EnrollmentManagement() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const [showDeleted, setShowDeleted] = useState(false);
  const [kind, setKind] = useState<EnrollmentKind | 'all'>('all');
  const [query, setQuery] = useState('');
  const [busyId, setBusyId] = useState('');
  const [actionError, setActionError] = useState<string | null>(null);
  const [statusNotice, setStatusNotice] = useState<string | null>(null);
  const [pendingTarget, setPendingTarget] = useState<EnrollmentEntry | null>(null);

  const authorized = state.user?.role === 'center_head';
  const directory = useRemote<EnrollmentEntry[]>(
    () => (authorized ? loadDirectory(showDeleted) : Promise.resolve([])),
    [showDeleted, authorized]
  );
  const visible = filterEnrollmentEntries(directory.data ?? [], kind, query);

  async function changeStatus(item: EnrollmentEntry) {
    if (busyId) return;
    setPendingTarget(null);
    setBusyId(item.id);
    setActionError(null);
    setStatusNotice(null);
    try {
      if (showDeleted) {
        if (item.kind === 'child') await api.post(`/children/${item.id}/restore`, undefined, { idempotent: false });
        else await api.post(`/users/${item.id}/restore`, undefined, { idempotent: false });
      } else {
        if (item.kind === 'child') await api.delete(`/children/${item.id}`);
        else await api.delete(`/users/${item.id}`);
      }
      await directory.reload();
      setStatusNotice(showDeleted ? `${item.name} restored to active status.` : `${item.name} moved to deactivated archive.`);
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setBusyId('');
    }
  }

  function confirmChange(item: EnrollmentEntry) {
    setPendingTarget(item);
  }

  function edit(item: EnrollmentEntry) {
    if (item.kind === 'child') router.push({ pathname: '/(app)/child/new', params: { id: item.id } });
    else router.push({ pathname: '/(app)/members/new', params: { id: item.id, role: item.kind } });
  }

  if (!authorized) {
    return (
      <Screen>
        <AppHeader title="Enrolment Management" onBack={goBack} />
        <Heading title="Access Restricted" />
        <Empty
          title="Centre Head Access Required"
          detail="Managing facility enrolments is restricted to authorized centre administrators."
        />
      </Screen>
    );
  }

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={directory.loading}
          onRefresh={() => void directory.reload()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <AppHeader
        title="Enrolment Directory"
        subtitle="Intake & Roster Management"
        onBack={goBack}
      />

      <Heading
        eyebrow="Centre Operations"
        title="Intake & Enrolment Management"
        description="Search, inspect, edit or manage status for all registered children, parents and staff members."
      />

      {statusNotice ? (
        <View style={{ marginBottom: 10 }}>
          <NoticeBanner tone="teal" title="Directory Updated" message={statusNotice} />
        </View>
      ) : null}

      {/* Creation Shortcuts */}
      <Panel style={localStyles.shortcutsCard}>
        <SectionHeading>Quick Intake Actions</SectionHeading>
        <View style={localStyles.shortcutsGrid}>
          <View style={localStyles.shortcutCell}>
            <Action label="Enrol New Child" onPress={() => router.push('/(app)/child/new')} />
          </View>
          <View style={localStyles.shortcutCell}>
            <Action
              secondary
              label="Enrol Member"
              onPress={() => router.push('/(app)/members/new')}
            />
          </View>
        </View>
        <Action
          secondary
          compact
          label="Review Centre Join Requests"
          onPress={() => router.push('/(app)/join-requests')}
        />
      </Panel>

      {/* Search Input */}
      <SearchField
        value={query}
        onChange={setQuery}
        placeholder="Search by name, contact or role..."
      />

      {/* Role Filter Chips */}
      <View style={localStyles.filterChipsRow}>
        {choices.map((choice) => {
          const isSelected = kind === choice;
          return (
            <Pressable
              key={choice}
              accessibilityRole="radio"
              accessibilityState={{ checked: isSelected }}
              onPress={() => setKind(choice)}
              style={[localStyles.chip, isSelected && localStyles.chipSelected]}
            >
              <Text style={[localStyles.chipText, isSelected && localStyles.chipTextSelected]}>
                {choice === 'all' ? 'All Roles' : choice.replace(/_/g, ' ').toUpperCase()}
              </Text>
            </Pressable>
          );
        })}
      </View>

      {/* Active vs Deleted Toggle */}
      <View style={localStyles.toggleRow}>
        <Action
          compact
          secondary={showDeleted}
          label="Active Enrolments"
          onPress={() => setShowDeleted(false)}
        />
        <Action
          compact
          secondary={!showDeleted}
          label="Archived Records (Deleted)"
          onPress={() => setShowDeleted(true)}
        />
      </View>

      {showDeleted && (
        <View style={{ marginVertical: 8 }}>
          <NoticeBanner
            tone="warning"
            title="30-Day Recovery Period"
            message="Deleted profiles stay here for 30 days and can be restored any time. After 30 days they're permanently deleted automatically."
          />
        </View>
      )}

      <InlineError message={actionError} />

      <SectionHeading count={visible.length}>
        {showDeleted ? 'Archived Records' : 'Active Enrolments'}
      </SectionHeading>

      <LoadState loading={directory.loading} error={directory.error} retry={() => void directory.reload()}>
        {visible.length ? (
          <View style={{ gap: 8 }}>
            {visible.map((item) => (
              <Panel key={item.id} style={localStyles.itemCard}>
                <View style={localStyles.itemHeader}>
                  <View style={{ flex: 1 }}>
                    <Text style={localStyles.itemName}>{item.name}</Text>
                    <Text style={localStyles.itemMeta}>
                      {item.kind.toUpperCase()} · ID: {item.id.slice(-6)}
                    </Text>
                  </View>
                  <Tag tone={item.kind === 'child' ? 'teal' : 'blue'}>
                    {item.kind.replace(/_/g, ' ')}
                  </Tag>
                </View>

                <View style={localStyles.itemActions}>
                  {!showDeleted && (
                    <Action secondary compact label="Edit Record" onPress={() => edit(item)} />
                  )}
                  <Action
                    danger={!showDeleted}
                    secondary={showDeleted}
                    compact
                    busy={busyId === item.id}
                    label={showDeleted ? 'Restore Record' : 'Deactivate'}
                    onPress={() => confirmChange(item)}
                  />
                </View>
              </Panel>
            ))}
          </View>
        ) : (
          <Empty
            title="No Matching Records"
            detail={
              query
                ? 'No enrolment matches your current search filters.'
                : 'No registered records found in this category.'
            }
          />
        )}
      </LoadState>

      <ConfirmationDialog
        visible={pendingTarget !== null}
        title={showDeleted ? 'Restore Record?' : 'Deactivate Record?'}
        message={
          pendingTarget
            ? showDeleted
              ? `Restore ${pendingTarget.name}? Confirm the person or child remains eligible for centre access.`
              : `Deactivate ${pendingTarget.name}? This immediately restricts access to clinical records and scheduled sessions.`
            : ''
        }
        confirmLabel={showDeleted ? 'Restore Record' : 'Deactivate'}
        destructive={!showDeleted}
        loading={busyId !== ''}
        onCancel={() => setPendingTarget(null)}
        onConfirm={() => {
          if (pendingTarget) void changeStatus(pendingTarget);
        }}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  shortcutsCard: {
    padding: 16,
    gap: 10,
    marginBottom: 8,
  },
  shortcutsGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 10,
  },
  shortcutCell: {
    flexGrow: 1,
    minWidth: 136,
  },
  filterChipsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
    marginVertical: 8,
  },
  chip: {
    borderWidth: 1,
    borderColor: color.divider,
    backgroundColor: color.surface,
    borderRadius: radius.md,
    paddingHorizontal: 12,
    paddingVertical: 8,
    minHeight: 40,
    justifyContent: 'center',
    alignItems: 'center',
  },
  chipSelected: {
    borderColor: color.primary,
    backgroundColor: color.primaryPale,
  },
  chipText: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '600',
    color: color.inkSecondary,
  },
  chipTextSelected: {
    color: color.primary,
    fontWeight: '700',
  },
  toggleRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 10,
    marginBottom: 10,
  },
  itemCard: {
    padding: 14,
    gap: 10,
  },
  itemHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: 8,
  },
  itemName: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '700',
    color: color.ink,
  },
  itemMeta: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
    marginTop: 2,
  },
  itemActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
  },
});
