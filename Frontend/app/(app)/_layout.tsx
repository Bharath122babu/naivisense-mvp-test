import React from 'react';
import { Redirect, Stack, usePathname } from 'expo-router';
import { ActivityIndicator, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { Shell } from '../../src/components/Shell';
import { canRoleAccessPath, normalizeAppPath } from '../../src/navigation/config';
import { colors } from '../../src/theme/tokens';

export default function AppLayout() {
  const { state } = useAuth();
  const pathname = usePathname();

  if (state.status === 'boot') {
    return (
      <View style={{ flex: 1, justifyContent: 'center', backgroundColor: colors.background }}>
        <ActivityIndicator color={colors.primary} />
      </View>
    );
  }
  if (state.status === 'unauthenticated') return <Redirect href="/(auth)/login" />;
  if (state.status !== 'authenticated') return <Redirect href="/(auth)/session-recovery" />;
  if (state.user?.must_change_password) return <Redirect href="/(auth)/change-password" />;
  if (
    state.user?.role !== 'platform_admin' &&
    state.user?.centreStatus &&
    state.user.centreStatus !== 'active'
  ) {
    return <Redirect href="/(auth)/centre-status" />;
  }

  const normalized = normalizeAppPath(pathname);
  if (normalized !== '/' && !canRoleAccessPath(state.user?.role, normalized)) {
    return <Redirect href="/(app)" />;
  }

  return (
    <Shell key={`${state.user?._id ?? state.user?.id}:${state.user?.center_id ?? ''}:${state.user?.role}`}>
      <Stack screenOptions={{ headerShown: false, contentStyle: { backgroundColor: colors.background } }} />
    </Shell>
  );
}
