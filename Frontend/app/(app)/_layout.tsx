import React from 'react';
import { Redirect, Stack } from 'expo-router';
import { ActivityIndicator, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { Shell } from '../../src/components/Shell';
import { color } from '../../src/theme/tokens';
export default function AppLayout() {
  const { state } = useAuth();
  if (state.status === 'boot') return <View style={{ flex: 1, justifyContent: 'center' }}><ActivityIndicator color={color.primary}/></View>;
  if (state.status !== 'authenticated') return <Redirect href="/" />;
  if (state.user?.must_change_password) return <Redirect href="/(auth)/change-password" />;
  if (state.user?.role !== 'platform_admin' && state.user?.centreStatus && state.user.centreStatus !== 'active') {
    return <Redirect href="/(auth)/centre-status" />;
  }
  return <Shell key={`${state.user?._id ?? state.user?.id}:${state.user?.center_id ?? ''}:${state.user?.role}`}><Stack screenOptions={{ headerShown: false, contentStyle: { backgroundColor: color.bg } }} /></Shell>;
}
