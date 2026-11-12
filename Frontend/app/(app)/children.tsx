import React, { useMemo, useState } from 'react';
import { RefreshControl, StyleSheet, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { ChildCard } from '../../src/components/DomainCard';
import { Action, Empty, Heading, LoadState, Screen, SearchField, SectionHeading, Tag } from '../../src/components/Ui';
import { data } from '../../src/data/repositories';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { color, space } from '../../src/theme/tokens';

export default function Children() {
  const router = useRouter();
  const { state } = useAuth();
  const list = useRemote(() => data.children.list(), [recordId(state.user)]);
  const [search, setSearch] = useState('');

  const visible = useMemo(
    () =>
      (list.data ?? []).filter((item) =>
        item.name.toLocaleLowerCase().includes(search.trim().toLocaleLowerCase())
      ),
    [list.data, search]
  );

  const isEnroller = ['center_head', 'platform_admin'].includes(state.user?.role ?? '');

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={list.loading}
          onRefresh={() => void list.reload()}
          tintColor={color.teal}
          colors={[color.teal]}
        />
      }
    >
      <Heading
        eyebrow="Care Directory"
        title="Children in Care"
        description="Authorized child records, clinical diagnoses, and assigned therapy plans."
        badge={
          list.data ? (
            <Tag tone="teal" size="compact">
              {list.data.length} Total
            </Tag>
          ) : undefined
        }
      />

      {isEnroller ? (
        <View style={{ marginBottom: space.md }}>
          <Action
            label="Enroll new child"
            icon="plus"
            onPress={() => router.push('/(app)/child/new')}
          />
        </View>
      ) : null}

      <SearchField
        value={search}
        onChange={setSearch}
        placeholder="Search children by name…"
      />

      <SectionHeading count={visible.length}>
        {search ? 'Search Results' : 'Enrolled Children'}
      </SectionHeading>

      <LoadState loading={list.loading} error={list.error} retry={() => void list.reload()}>
        {visible.length ? (
          visible.map((child) => (
            <ChildCard
              key={child._id}
              child={child}
              onPress={() =>
                router.push({ pathname: '/(app)/child/[id]', params: { id: child._id } })
              }
            />
          ))
        ) : (
          <Empty
            title={search ? 'No matching children found' : 'No children enrolled yet'}
            detail={
              search
                ? `No child matches "${search}". Try searching by first or last name.`
                : 'Enrolled children assigned to your care context will appear here.'
            }
            icon="users"
            actionLabel={search ? 'Clear search filter' : undefined}
            onAction={search ? () => setSearch('') : undefined}
          />
        )}
      </LoadState>
    </Screen>
  );
}
