import React from 'react';
import { usePathname, useRouter, type Href } from 'expo-router';
import { Pressable, StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useAuth } from '../auth/AuthProvider';
import { color, round, shadow, space, typography } from '../theme/tokens';
import { Icon, type IconName } from './Icons';
import type { Role } from '../data/domain';
import { roleTitle } from '../data/domain';

export interface NavLink {
  label: string;
  href: string;
  icon: IconName;
}

export const roleNav: Record<Role, NavLink[]> = {
  parent: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Sessions', href: '/(app)/sessions', icon: 'calendar' },
    { label: 'Chat', href: '/(app)/chat', icon: 'chat' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  therapist: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Sessions', href: '/(app)/sessions', icon: 'calendar' },
    { label: 'Clinical', href: '/(app)/workspace', icon: 'activity' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  lead_therapist: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Sessions', href: '/(app)/sessions', icon: 'calendar' },
    { label: 'Reviews', href: '/(app)/reviews', icon: 'reviews' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  center_head: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'AI Workspace', href: '/(app)/workspace', icon: 'workspace' },
    { label: 'Reviews', href: '/(app)/reviews', icon: 'reviews' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  dietician: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Diet Plans', href: '/(app)/workspace', icon: 'diet' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  clinical_psychologist: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Children', href: '/(app)/children', icon: 'users' },
    { label: 'Assessments', href: '/(app)/workspace', icon: 'file-text' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
  platform_admin: [
    { label: 'Home', href: '/(app)', icon: 'home' },
    { label: 'Centres', href: '/(app)/centres', icon: 'centres' },
    { label: 'More', href: '/(app)/more', icon: 'more' },
  ],
};

export function Shell({ children }: { children: React.ReactNode }) {
  const router = useRouter();
  const pathname = usePathname();
  const { state, logout } = useAuth();
  const { width } = useWindowDimensions();
  const isTablet = width >= 768;

  const role = state.user?.role ?? 'parent';
  const links = roleNav[role] || roleNav.parent;

  const isSelected = (href: string) => {
    const routePath = href.replace('/(app)', '') || '/';
    return pathname === routePath || (pathname === '/' && routePath === '/');
  };

  // Tablet & Desktop Sidebar Layout
  if (isTablet) {
    return (
      <View style={styles.tabletRoot}>
        <SafeAreaView edges={['top', 'bottom', 'left']} style={styles.sidebar}>
          {/* Logo & Brand */}
          <View style={styles.sidebarBrand}>
            <View style={styles.sidebarLogoBox}>
              <Icon name="activity" size={20} color={color.inkInverse} />
            </View>
            <View>
              <Text style={styles.sidebarBrandTitle}>NaiviSense</Text>
              <Text style={styles.sidebarBrandSubtitle}>Clinical Portal</Text>
            </View>
          </View>

          {/* Navigation Links */}
          <View style={styles.sidebarLinksContainer}>
            {links.map((link) => {
              const selected = isSelected(link.href);
              return (
                <Pressable
                  key={link.href}
                  onPress={() => router.replace(link.href as Href)}
                  accessibilityRole="tab"
                  accessibilityState={{ selected }}
                  accessibilityLabel={link.label}
                  style={({ pressed }) => [
                    styles.sidebarLink,
                    selected && styles.sidebarLinkActive,
                    pressed && styles.sidebarLinkPressed,
                  ]}
                >
                  <Icon
                    name={link.icon}
                    size={20}
                    color={selected ? color.primary : color.inkSecondary}
                  />
                  <Text
                    style={[
                      styles.sidebarLinkLabel,
                      selected && styles.sidebarLinkLabelActive,
                    ]}
                  >
                    {link.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {/* User Profile & Sign Out Footer */}
          <View style={styles.sidebarFooter}>
            <View style={styles.sidebarUserInfo}>
              <View style={styles.sidebarAvatar}>
                <Text style={styles.sidebarAvatarText}>
                  {(state.user?.name || 'U').slice(0, 1).toUpperCase()}
                </Text>
              </View>
              <View style={{ flex: 1 }}>
                <Text style={styles.sidebarUserName} numberOfLines={1}>
                  {state.user?.name || 'User'}
                </Text>
                <Text style={styles.sidebarUserRole} numberOfLines={1}>
                  {roleTitle(role)}
                </Text>
              </View>
            </View>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Sign out"
              onPress={() => void logout()}
              style={({ pressed }) => [styles.sidebarSignOutBtn, pressed && styles.sidebarLinkPressed]}
            >
              <Icon name="logout" size={16} color={color.danger} />
              <Text style={styles.sidebarSignOutText}>Sign out</Text>
            </Pressable>
          </View>
        </SafeAreaView>

        {/* Main Content Area */}
        <View style={styles.tabletMainContent}>{children}</View>
      </View>
    );
  }

  // Mobile Bottom Navigation Layout
  return (
    <View style={styles.mobileRoot}>
      <View style={{ flex: 1 }}>{children}</View>
      <SafeAreaView edges={['bottom']} style={styles.bottomNavContainer}>
        <View style={styles.tabBar}>
          {links.map((link) => {
            const selected = isSelected(link.href);
            return (
              <Pressable
                key={link.href}
                onPress={() => router.replace(link.href as Href)}
                accessibilityRole="tab"
                accessibilityState={{ selected }}
                accessibilityLabel={link.label}
                style={({ pressed }) => [
                  styles.tabItem,
                  pressed && styles.tabItemPressed,
                ]}
              >
                <View
                  style={[
                    styles.tabIconWrapper,
                    selected && styles.tabIconWrapperActive,
                  ]}
                >
                  <Icon
                    name={link.icon}
                    size={20}
                    color={selected ? color.primary : color.inkMuted}
                  />
                </View>
                <Text
                  numberOfLines={1}
                  style={[
                    styles.tabLabel,
                    selected && styles.tabLabelActive,
                  ]}
                >
                  {link.label}
                </Text>
              </Pressable>
            );
          })}
        </View>
      </SafeAreaView>
    </View>
  );
}

const styles = StyleSheet.create({
  // Mobile Styles
  mobileRoot: {
    flex: 1,
    backgroundColor: color.bg,
  },
  bottomNavContainer: {
    backgroundColor: color.surface,
    borderTopWidth: 1,
    borderColor: color.divider,
    ...shadow.sm,
  },
  tabBar: {
    flexDirection: 'row',
    justifyContent: 'space-around',
    alignItems: 'center',
    paddingTop: 6,
    paddingBottom: 4,
    minHeight: 56,
  },
  tabItem: {
    alignItems: 'center',
    justifyContent: 'center',
    flex: 1,
    minHeight: 48,
    paddingVertical: 2,
  },
  tabItemPressed: {
    opacity: 0.7,
  },
  tabIconWrapper: {
    width: 44,
    height: 28,
    borderRadius: round.full,
    alignItems: 'center',
    justifyContent: 'center',
  },
  tabIconWrapperActive: {
    backgroundColor: color.primaryPale,
  },
  tabLabel: {
    color: color.inkMuted,
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.medium,
    marginTop: 2,
  },
  tabLabelActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },

  // Tablet & Desktop Styles
  tabletRoot: {
    flex: 1,
    flexDirection: 'row',
    backgroundColor: color.bg,
  },
  sidebar: {
    width: 250,
    backgroundColor: color.surface,
    borderRightWidth: 1,
    borderColor: color.divider,
    paddingHorizontal: space.md,
    paddingVertical: space.lg,
    justifyContent: 'space-between',
    ...shadow.sm,
  },
  sidebarBrand: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    paddingHorizontal: space.sm,
    paddingBottom: space.xl,
    borderBottomWidth: 1,
    borderBottomColor: color.divider,
  },
  sidebarLogoBox: {
    width: 36,
    height: 36,
    borderRadius: round.md,
    backgroundColor: color.primary,
    justifyContent: 'center',
    alignItems: 'center',
  },
  sidebarBrandTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  sidebarBrandSubtitle: {
    fontSize: typography.size.tiny,
    color: color.teal,
    fontWeight: typography.weight.semibold,
    textTransform: 'uppercase',
    letterSpacing: 0.6,
  },
  sidebarLinksContainer: {
    flex: 1,
    paddingVertical: space.lg,
    gap: space.xs,
  },
  sidebarLink: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    paddingVertical: 10,
    paddingHorizontal: space.md,
    borderRadius: round.md,
  },
  sidebarLinkActive: {
    backgroundColor: color.primaryPale,
  },
  sidebarLinkPressed: {
    opacity: 0.75,
  },
  sidebarLinkLabel: {
    fontSize: typography.size.callout,
    color: color.inkSecondary,
    fontWeight: typography.weight.medium,
  },
  sidebarLinkLabelActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
  sidebarFooter: {
    paddingTop: space.md,
    borderTopWidth: 1,
    borderTopColor: color.divider,
    gap: space.md,
  },
  sidebarUserInfo: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingHorizontal: space.xs,
  },
  sidebarAvatar: {
    width: 34,
    height: 34,
    borderRadius: round.full,
    backgroundColor: color.primaryPale,
    justifyContent: 'center',
    alignItems: 'center',
  },
  sidebarAvatarText: {
    color: color.primary,
    fontWeight: typography.weight.bold,
    fontSize: typography.size.small,
  },
  sidebarUserName: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  sidebarUserRole: {
    fontSize: typography.size.tiny,
    color: color.inkMuted,
  },
  sidebarSignOutBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: space.sm,
    paddingHorizontal: space.md,
    borderRadius: round.md,
  },
  sidebarSignOutText: {
    color: color.danger,
    fontSize: typography.size.small,
    fontWeight: typography.weight.semibold,
  },
  tabletMainContent: {
    flex: 1,
    backgroundColor: color.bg,
  },
});
