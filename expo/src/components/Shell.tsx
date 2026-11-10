import React from 'react';
import { usePathname, useRouter, type Href } from 'expo-router';
import { Pressable, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useAuth } from '../auth/AuthProvider';
import { color } from '../theme/tokens';
import type { Role } from '../data/domain';

export interface NavLink { label: string; href: string; symbol: string }
export const roleNav: Record<Role, NavLink[]> = {
  parent: [
    { label: 'Home', href: '/(app)', symbol: '⌂' }, { label: 'Children', href: '/(app)/children', symbol: '♡' },
    { label: 'Sessions', href: '/(app)/sessions', symbol: '◷' }, { label: 'Chat', href: '/(app)/chat', symbol: '◉' },
    { label: 'More', href: '/(app)/more', symbol: '☷' },
  ],
  therapist: [
    { label: 'Home', href: '/(app)', symbol: '⌂' }, { label: 'Children', href: '/(app)/children', symbol: '♡' },
    { label: 'Sessions', href: '/(app)/sessions', symbol: '◷' }, { label: 'Clinical', href: '/(app)/workspace', symbol: '✦' },
    { label: 'More', href: '/(app)/more', symbol: '☷' },
  ],
  lead_therapist: [
    { label: 'Home', href: '/(app)', symbol: '⌂' }, { label: 'Children', href: '/(app)/children', symbol: '♡' },
    { label: 'Sessions', href: '/(app)/sessions', symbol: '◷' }, { label: 'Reviews', href: '/(app)/reviews', symbol: '☆' },
    { label: 'More', href: '/(app)/more', symbol: '☷' },
  ],
  center_head: [
    { label: 'Home', href: '/(app)', symbol: '⌂' }, { label: 'AI Workspace', href: '/(app)/workspace', symbol: '✦' },
    { label: 'Reviews', href: '/(app)/reviews', symbol: '☆' }, { label: 'More', href: '/(app)/more', symbol: '☷' },
  ],
  dietician: [
    { label: 'Home', href: '/(app)', symbol: '⌂' }, { label: 'Children', href: '/(app)/children', symbol: '♡' },
    { label: 'Diet Plans', href: '/(app)/workspace', symbol: '✦' }, { label: 'More', href: '/(app)/more', symbol: '☷' },
  ],
  clinical_psychologist: [
    { label: 'Home', href: '/(app)', symbol: '⌂' }, { label: 'Children', href: '/(app)/children', symbol: '♡' },
    { label: 'Assessments', href: '/(app)/workspace', symbol: '✦' }, { label: 'More', href: '/(app)/more', symbol: '☷' },
  ],
  platform_admin: [
    { label: 'Home', href: '/(app)', symbol: '⌂' }, { label: 'Centres', href: '/(app)/centres', symbol: '▦' },
    { label: 'More', href: '/(app)/more', symbol: '☷' },
  ],
};
export function Shell({ children }: { children: React.ReactNode }) {
  const router = useRouter();
  const pathname = usePathname();
  const { state } = useAuth();
  const links = roleNav[state.user?.role ?? 'parent'];
  return <View style={{ flex: 1, backgroundColor: color.bg }}>
    <View style={{ flex: 1 }}>{children}</View>
    <SafeAreaView edges={['bottom']} style={{ backgroundColor: '#FFF', borderTopWidth: 1, borderColor: color.divider }}>
      <View style={{ flexDirection: 'row', justifyContent: 'space-around', paddingVertical: 7 }}>
        {links.map(link => {
          const path = link.href.replace('/(app)', '') || '/';
          const selected = pathname === path || (pathname === '/' && path === '/');
          return <Pressable key={link.href} onPress={() => router.replace(link.href as Href)}
            accessibilityRole="tab" accessibilityState={{ selected }} accessibilityLabel={link.label}
            style={{ alignItems: 'center', flex: 1, paddingVertical: 6, borderRadius: 14,
              backgroundColor: selected ? color.primaryPale : '#FFF' }}>
            <Text style={{ color: selected ? color.primary : color.muted, fontSize: 21, height: 25 }}>{link.symbol}</Text>
            <Text numberOfLines={1} style={{ color: selected ? color.primary : color.muted, fontSize: 10, fontWeight: '700' }}>{link.label}</Text>
          </Pressable>;
        })}
      </View>
    </SafeAreaView>
  </View>;
}
