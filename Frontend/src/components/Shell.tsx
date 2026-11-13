import React, {
  memo,
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { usePathname, useRouter, type Href } from 'expo-router';
import {
  Animated,
  Easing,
  Image,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
  useWindowDimensions,
} from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useAuth } from '../auth/AuthProvider';
import { data } from '../data/repositories';
import { roleTitle, type Role } from '../data/domain';
import { socketService } from '../services/SocketService';
import { ConnectionStatusBanner } from './ConnectionStatusBanner';
import {
  getSidebarGroupsForRole,
  isPrimaryNavPathForRole,
  isRouteActive,
  normalizeAppPath,
  resolveActiveNavHref,
  resolveRouteHeaderMeta,
  ROLE_PRIMARY_NAV,
  type NavLink,
} from '../navigation/config';
import { safeBack } from '../navigation/back';
import { useReducedMotion } from '../theme/ThemeProvider';
import {
  borders,
  colors,
  componentDimensions,
  layout,
  motion,
  radius,
  shadow,
  space,
  typography,
  typographyStyles,
} from '../theme/tokens';
import { Icon } from './Icons';
import { Avatar, ConfirmationDialog } from './Ui';
import { countUnreadNotifications } from './notifications/notificationSpecs';
import {
  ShellLayoutContext,
  type ShellHeaderOverride,
  type ShellLayoutValue,
} from './ShellContext';

export type { NavLink };
export const roleNav: Record<Role, NavLink[]> = ROLE_PRIMARY_NAV;

const BRAND_LOGO = require('../../assets/brand/naivisense-logo.png');

const SIDEBAR_EXPANDED_WIDTH = 248;
const SIDEBAR_COMPACT_WIDTH = 76;
const DESKTOP_DEFAULT_EXPANDED_WIDTH = 1024;

interface HeaderEntry {
  id: string;
  override: ShellHeaderOverride;
}

class HeaderOverrideStore {
  private current: HeaderEntry | null = null;
  private listeners = new Set<() => void>();

  getSnapshot = (): HeaderEntry | null => this.current;

  subscribe = (listener: () => void): (() => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };

  register = (id: string, override: ShellHeaderOverride): void => {
    const prev = this.current;
    if (
      prev &&
      prev.id === id &&
      prev.override.title === override.title &&
      prev.override.subtitle === override.subtitle &&
      prev.override.eyebrow === override.eyebrow &&
      Boolean(prev.override.onBack) === Boolean(override.onBack) &&
      prev.override.rightAction === override.rightAction
    ) {
      return;
    }
    this.current = { id, override };
    this.listeners.forEach((fn) => fn());
  };

  clear = (id: string): void => {
    if (this.current?.id === id) {
      this.current = null;
      this.listeners.forEach((fn) => fn());
    }
  };
}

function useHeaderOverride(store: HeaderOverrideStore): ShellHeaderOverride | null {
  const [entry, setEntry] = useState<HeaderEntry | null>(() => store.getSnapshot());
  useEffect(() => {
    setEntry(store.getSnapshot());
    return store.subscribe(() => setEntry(store.getSnapshot()));
  }, [store]);
  return entry?.override ?? null;
}

/** Smooth, restrained bottom-tab item honoring OS reduced-motion preferences */
const MobileTabItem = memo(function MobileTabItem({
  link,
  selected,
  compactPhone,
  onPress,
}: {
  link: NavLink;
  selected: boolean;
  compactPhone: boolean;
  onPress: () => void;
}) {
  const prefersReducedMotion = useReducedMotion();
  const scale = useRef(new Animated.Value(1)).current;
  const indicatorScaleX = useRef(new Animated.Value(selected ? 1 : 0)).current;
  const prevSelectedRef = useRef(selected);

  useEffect(() => {
    const becameSelected = !prevSelectedRef.current && selected;
    prevSelectedRef.current = selected;

    if (prefersReducedMotion) {
      scale.stopAnimation();
      indicatorScaleX.stopAnimation();
      scale.setValue(1);
      indicatorScaleX.setValue(selected ? 1 : 0);
      return;
    }

    const halfNav = Math.round(motion.nav.duration / 2);
    const scaleSequence = becameSelected
      ? Animated.sequence([
          Animated.timing(scale, {
            toValue: motion.nav.tabPulseScale,
            duration: halfNav,
            easing: Easing.out(Easing.cubic),
            useNativeDriver: true,
          }),
          Animated.timing(scale, {
            toValue: 1,
            duration: halfNav,
            easing: Easing.out(Easing.cubic),
            useNativeDriver: true,
          }),
        ])
      : Animated.timing(scale, {
          toValue: 1,
          duration: motion.duration.fast,
          easing: Easing.out(Easing.cubic),
          useNativeDriver: true,
        });

    const anim = Animated.parallel([
      scaleSequence,
      Animated.timing(indicatorScaleX, {
        toValue: selected ? 1 : 0,
        duration: motion.nav.duration,
        easing: Easing.out(Easing.cubic),
        useNativeDriver: true,
      }),
    ]);

    anim.start();
    return () => {
      anim.stop();
    };
  }, [selected, prefersReducedMotion, scale, indicatorScaleX]);

  return (
    <Pressable
      onPress={onPress}
      accessibilityRole="tab"
      accessibilityState={{ selected }}
      accessibilityLabel={link.label}
      style={({ pressed }) => [
        styles.tabItem,
        compactPhone && styles.tabItemCompact,
        pressed && !prefersReducedMotion && styles.tabItemPressed,
      ]}
    >
      {/* Subtle top indicator hairline */}
      <Animated.View
        pointerEvents="none"
        style={[
          styles.tabActiveIndicatorBar,
          {
            opacity: selected ? 1 : 0,
            transform: [{ scaleX: indicatorScaleX }],
          },
        ]}
      />
      <Animated.View
        style={[
          styles.tabIconWrapper,
          selected && styles.tabIconWrapperActive,
          { transform: [{ scale }] },
        ]}
      >
        <Icon
          name={link.icon}
          size={compactPhone ? 18 : componentDimensions.iconSize.md}
          color={selected ? colors.primary : colors.textSecondary}
          strokeWidth={selected ? 2.2 : 1.9}
        />
      </Animated.View>
      <Text
        numberOfLines={1}
        adjustsFontSizeToFit
        minimumFontScale={0.82}
        style={[
          styles.tabLabel,
          compactPhone && styles.tabLabelCompact,
          selected && styles.tabLabelActive,
        ]}
      >
        {link.label}
      </Text>
    </Pressable>
  );
});

const NotificationBellButton = memo(function NotificationBellButton({
  unreadCount,
  active,
  onPress,
}: {
  unreadCount: number;
  active: boolean;
  onPress: () => void;
}) {
  const prefersReducedMotion = useReducedMotion();
  const label =
    unreadCount > 0 ? `Notifications, ${unreadCount} unread` : 'Notifications';
  const badgeText = unreadCount > 99 ? '99+' : String(unreadCount);

  return (
    <Pressable
      onPress={onPress}
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityState={{ selected: active }}
      style={({ pressed }) => [
        styles.headerActionBtn,
        active && styles.headerActionBtnActive,
        pressed && !prefersReducedMotion && styles.pressedFade,
      ]}
    >
      <Icon
        name="bell"
        size={componentDimensions.iconSize.md}
        color={active ? colors.accent : colors.primary}
        strokeWidth={active ? 2.2 : 1.9}
      />
      {unreadCount > 0 ? (
        <View pointerEvents="none" style={styles.bellBadge}>
          <Text style={styles.bellBadgeText}>{badgeText}</Text>
        </View>
      ) : null}
    </Pressable>
  );
});

const TopHeaderBar = memo(function TopHeaderBar({
  store,
  role,
  pathname,
  isTablet,
  width,
  unreadCount,
  userName,
  userPhotoUrl,
  sidebarCompact,
  onToggleSidebar,
}: {
  store: HeaderOverrideStore;
  role: Role;
  pathname: string;
  isTablet: boolean;
  width: number;
  unreadCount: number;
  userName: string;
  userPhotoUrl?: string;
  sidebarCompact: boolean;
  onToggleSidebar: () => void;
}) {
  const router = useRouter();
  const prefersReducedMotion = useReducedMotion();
  const override = useHeaderOverride(store);
  const meta = useMemo(() => resolveRouteHeaderMeta(role, pathname), [role, pathname]);

  const title = override?.title?.trim() ? override.title : meta.title;
  const subtitle = override?.subtitle?.trim() ? override.subtitle : meta.subtitle;
  const isHomeRoute = normalizeAppPath(pathname) === '/';
  const isPrimaryMobileTab = isPrimaryNavPathForRole(role, pathname);
  const isNotificationsActive = isRouteActive('/(app)/notifications', pathname);
  const isProfileActive = isRouteActive('/(app)/profile', pathname);

  const showBackButton = isTablet
    ? Boolean(override?.onBack || meta.showBackOnDesktop)
    : Boolean(override?.onBack || !isPrimaryMobileTab);

  const handleBack = useCallback(() => {
    if (override?.onBack) {
      override.onBack();
      return;
    }
    safeBack(router, pathname, role, meta.fallbackBackHref);
  }, [override, router, pathname, role, meta.fallbackBackHref]);

  const navigateTo = useCallback(
    (href: string) => {
      if (isRouteActive(href, pathname)) return;
      router.push(href as Href);
    },
    [pathname, router]
  );

  const isCompactPhone = !isTablet && width < 360;
  const showDesktopIdentityLabel = isTablet && width >= 920;

  return (
    <SafeAreaView edges={['top']} style={styles.topHeaderSafe}>
      <View
        style={[
          styles.topHeaderBar,
          isCompactPhone && styles.topHeaderBarCompact,
          isTablet && styles.topHeaderBarTablet,
        ]}
      >
        {/* Left Navigation Control / Brand Mark + Contextual Title */}
        <View style={styles.topHeaderLeft}>
          {isTablet ? (
            <Pressable
              onPress={onToggleSidebar}
              accessibilityRole="button"
              accessibilityLabel={sidebarCompact ? 'Expand navigation sidebar' : 'Collapse navigation sidebar'}
              style={({ pressed }) => [
                styles.headerActionBtn,
                pressed && !prefersReducedMotion && styles.pressedFade,
              ]}
            >
              <Icon
                name="panel-left"
                size={componentDimensions.iconSize.md}
                color={colors.textSecondary}
              />
            </Pressable>
          ) : null}

          {showBackButton ? (
            <Pressable
              onPress={handleBack}
              accessibilityRole="button"
              accessibilityLabel="Go back"
              style={({ pressed }) => [
                styles.headerBackBtn,
                pressed && !prefersReducedMotion && styles.pressedFade,
              ]}
            >
              <Icon
                name="arrow-left"
                size={componentDimensions.iconSize.md}
                color={colors.textPrimary}
              />
            </Pressable>
          ) : !isTablet ? (
            <View style={styles.mobileBrandMarkWrap}>
              <Image
                source={BRAND_LOGO}
                style={styles.mobileBrandMark}
                resizeMode="contain"
                accessibilityLabel="NaiviSense"
              />
            </View>
          ) : null}

          <View style={styles.topHeaderTitleBlock}>
            <Text
              accessibilityRole="header"
              numberOfLines={1}
              ellipsizeMode="tail"
              style={[
                styles.topHeaderTitle,
                isHomeRoute && !isTablet && styles.topHeaderTitleBrand,
              ]}
            >
              {title}
            </Text>
            {subtitle ? (
              <Text
                numberOfLines={1}
                ellipsizeMode="tail"
                style={styles.topHeaderSubtitle}
              >
                {subtitle}
              </Text>
            ) : null}
          </View>
        </View>

        {/* Right Actions: Optional Screen Action + Notifications + Profile */}
        <View style={styles.topHeaderRight}>
          {override?.rightAction ? (
            <View style={styles.headerCustomAction}>{override.rightAction}</View>
          ) : null}

          <NotificationBellButton
            unreadCount={unreadCount}
            active={isNotificationsActive}
            onPress={() => navigateTo('/(app)/notifications')}
          />

          <Pressable
            onPress={() => navigateTo('/(app)/profile')}
            accessibilityRole="button"
            accessibilityLabel="Open account profile"
            accessibilityState={{ selected: isProfileActive }}
            style={({ pressed }) => [
              showDesktopIdentityLabel ? styles.desktopUserChip : styles.headerAvatarBtn,
              isProfileActive && styles.headerAvatarBtnActive,
              pressed && !prefersReducedMotion && styles.pressedFade,
            ]}
          >
            <Avatar
              name={userName}
              imageUrl={userPhotoUrl}
              role={role}
              size="sm"
            />
            {showDesktopIdentityLabel ? (
              <View style={styles.desktopUserChipText}>
                <Text numberOfLines={1} style={styles.desktopUserName}>
                  {userName}
                </Text>
                <Text numberOfLines={1} style={styles.desktopUserRole}>
                  {roleTitle(role)}
                </Text>
              </View>
            ) : null}
          </Pressable>
        </View>
      </View>
    </SafeAreaView>
  );
});

export function Shell({ children }: { children: React.ReactNode }) {
  const router = useRouter();
  const pathname = usePathname();
  const { state, logout } = useAuth();
  const { width } = useWindowDimensions();
  const prefersReducedMotion = useReducedMotion();

  const isTablet = width >= layout.tabletBreakpoint;
  const isCompactPhone = !isTablet && width < 360;
  const role: Role = state.user?.role ?? 'parent';
  const userName = state.user?.name || 'User';
  const userPhotoUrl = state.user?.photo_url_signed;

  // Responsive Sidebar Collapse Default (Compact on narrow portrait tablet, Expanded on desktop)
  const defaultCompact = width < DESKTOP_DEFAULT_EXPANDED_WIDTH;
  const [sidebarCompactOverride, setSidebarCompactOverride] = useState<boolean | null>(null);
  const sidebarCompact = sidebarCompactOverride ?? defaultCompact;

  useEffect(() => {
    // Reset manual override cleanly when crossing desktop/portrait tablet threshold
    setSidebarCompactOverride(null);
  }, [defaultCompact]);

  const toggleSidebar = useCallback(() => {
    setSidebarCompactOverride((prev) => !(prev ?? defaultCompact));
  }, [defaultCompact]);

  // Sign-out Confirmation State (Cross-platform Native + Web + Capacitor safe)
  const [signOutDialogOpen, setSignOutDialogOpen] = useState(false);
  const [signingOut, setSigningOut] = useState(false);
  const mountedRef = useRef(true);

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
    };
  }, []);

  const confirmSignOut = useCallback(async () => {
    setSigningOut(true);
    try {
      await logout();
      if (mountedRef.current) setSignOutDialogOpen(false);
    } catch {
      // AuthProvider transitions to signOutPending and redirects to SessionRecovery
    } finally {
      if (mountedRef.current) setSigningOut(false);
    }
  }, [logout]);

  // Unread Notifications Count synced reliably with backend & SocketService
  const [unreadCount, setUnreadCount] = useState(0);
  const fetchUnreadCount = useCallback(async () => {
    if (!state.user?._id && !state.user?.id) return;
    try {
      const notices = await data.utility.notifications();
      if (Array.isArray(notices)) {
        setUnreadCount(countUnreadNotifications(notices));
      }
    } catch {
      // Non-blocking badge sync: keep last known count on transient offline errors
    }
  }, [state.user?._id, state.user?.id]);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      if (!state.user?._id && !state.user?.id) {
        if (!cancelled) setUnreadCount(0);
        return;
      }
      try {
        const notices = await data.utility.notifications();
        if (!cancelled && Array.isArray(notices)) {
          setUnreadCount(countUnreadNotifications(notices));
        }
      } catch {
        // Non-blocking badge sync
      }
    })();

    return () => {
      cancelled = true;
    };
  }, [state.user?._id, state.user?.id, pathname]);

  useEffect(() => {
    const unsubReconnect = socketService.on('connectionRestored', () => {
      void fetchUnreadCount();
    });
    const unsubNotice = socketService.on('notification', () => {
      void fetchUnreadCount();
    });
    return () => {
      unsubReconnect();
      unsubNotice();
    };
  }, [fetchUnreadCount]);

  // Isolated store so PageHeader elevation never triggers full-shell re-render loops
  const headerStore = useMemo(() => new HeaderOverrideStore(), []);

  const layoutContextValue = useMemo<ShellLayoutValue>(
    () => ({
      insideShell: true,
      hasTopHeader: true,
      hasBottomNav: !isTablet,
      isTablet,
      registerHeaderOverride: headerStore.register,
      clearHeaderOverride: headerStore.clear,
    }),
    [isTablet, headerStore]
  );

  // Role Navigation Models
  const primaryTabs = ROLE_PRIMARY_NAV[role] || ROLE_PRIMARY_NAV.parent;
  const primaryHrefs = useMemo(() => primaryTabs.map((t) => t.href), [primaryTabs]);
  const activeMobileHref = useMemo(
    () => resolveActiveNavHref(role, pathname, primaryHrefs),
    [role, pathname, primaryHrefs]
  );

  const sidebarGroups = useMemo(() => getSidebarGroupsForRole(role), [role]);
  const sidebarHrefs = useMemo(
    () => sidebarGroups.flatMap((g) => g.items.map((item) => item.href)),
    [sidebarGroups]
  );
  const activeSidebarHref = useMemo(
    () => resolveActiveNavHref(role, pathname, sidebarHrefs),
    [role, pathname, sidebarHrefs]
  );

  const handleNavPress = useCallback(
    (href: string) => {
      if (isRouteActive(href, pathname)) return;
      router.replace(href as Href);
    },
    [pathname, router]
  );

  const signOutModal = (
    <ConfirmationDialog
      visible={signOutDialogOpen}
      title="Sign out of NaiviSense?"
      message="Your active session token will be securely revoked on this device. You can sign back in at any time."
      confirmLabel="Sign Out"
      cancelLabel="Stay Signed In"
      destructive
      loading={signingOut}
      onConfirm={() => void confirmSignOut()}
      onCancel={() => {
        if (!signingOut) setSignOutDialogOpen(false);
      }}
    />
  );

  // Tablet & Desktop Shell (Adaptive Sidebar + Workspace Header + Content)
  if (isTablet) {
    return (
      <ShellLayoutContext.Provider value={layoutContextValue}>
        <View style={styles.tabletRoot}>
          <SafeAreaView
            edges={['top', 'bottom', 'left']}
            style={[
              styles.sidebar,
              sidebarCompact ? styles.sidebarCompact : styles.sidebarExpanded,
            ]}
          >
            {/* Brand Header */}
            <Pressable
              onPress={() => handleNavPress('/(app)')}
              accessibilityRole="button"
              accessibilityLabel="NaiviSense Home"
              style={[
                styles.sidebarBrand,
                sidebarCompact && styles.sidebarBrandCompact,
              ]}
            >
              <View style={styles.sidebarLogoFrame}>
                <Image
                  source={BRAND_LOGO}
                  style={styles.sidebarLogoImage}
                  resizeMode="contain"
                  accessibilityLabel="NaiviSense logo"
                />
              </View>
              {!sidebarCompact ? (
                <View style={styles.sidebarBrandTextCol}>
                  <Text numberOfLines={1} style={styles.sidebarBrandTitle}>
                    NaiviSense
                  </Text>
                  <Text numberOfLines={1} style={styles.sidebarBrandSubtitle}>
                    Clinical Care
                  </Text>
                </View>
              ) : null}
            </Pressable>

            {/* Structured Grouped Sidebar Links */}
            <ScrollView
              showsVerticalScrollIndicator={false}
              contentContainerStyle={[
                styles.sidebarScrollContent,
                sidebarCompact && styles.sidebarScrollContentCompact,
              ]}
            >
              {sidebarGroups.map((group, groupIdx) => (
                <View
                  key={group.id}
                  style={[
                    styles.sidebarGroup,
                    groupIdx > 0 && sidebarCompact && styles.sidebarGroupDividerCompact,
                  ]}
                >
                  {!sidebarCompact ? (
                    <Text style={styles.sidebarGroupTitle}>{group.title}</Text>
                  ) : null}

                  <View style={styles.sidebarGroupList}>
                    {group.items.map((item) => {
                      const selected = activeSidebarHref === item.href;
                      const isNotificationsRow = item.href === '/(app)/notifications';
                      return (
                        <Pressable
                          key={item.href}
                          onPress={() => handleNavPress(item.href)}
                          accessibilityRole="button"
                          accessibilityState={{ selected }}
                          accessibilityLabel={
                            isNotificationsRow && unreadCount > 0
                              ? `${item.label}, ${unreadCount} unread`
                              : item.label
                          }
                          style={({ pressed }) => [
                            styles.sidebarLink,
                            sidebarCompact && styles.sidebarLinkCompact,
                            selected && styles.sidebarLinkActive,
                            pressed && !prefersReducedMotion && styles.pressedFade,
                          ]}
                        >
                          {selected ? (
                            <View
                              pointerEvents="none"
                              style={styles.sidebarLinkIndicator}
                            />
                          ) : null}

                          <View style={styles.sidebarIconWrap}>
                            <Icon
                              name={item.icon}
                              size={componentDimensions.iconSize.md}
                              color={selected ? colors.primary : colors.textSecondary}
                              strokeWidth={selected ? 2.2 : 1.9}
                            />
                            {sidebarCompact && isNotificationsRow && unreadCount > 0 ? (
                              <View pointerEvents="none" style={styles.sidebarCompactDot} />
                            ) : null}
                          </View>

                          {!sidebarCompact ? (
                            <>
                              <Text
                                numberOfLines={1}
                                style={[
                                  styles.sidebarLinkLabel,
                                  selected && styles.sidebarLinkLabelActive,
                                ]}
                              >
                                {item.label}
                              </Text>
                              {isNotificationsRow && unreadCount > 0 ? (
                                <View style={styles.sidebarUnreadPill}>
                                  <Text style={styles.sidebarUnreadPillText}>
                                    {unreadCount > 99 ? '99+' : unreadCount}
                                  </Text>
                                </View>
                              ) : null}
                            </>
                          ) : null}
                        </Pressable>
                      );
                    })}
                  </View>
                </View>
              ))}
            </ScrollView>

            {/* Footer: User Profile & Confirmed Sign Out */}
            <View
              style={[
                styles.sidebarFooter,
                sidebarCompact && styles.sidebarFooterCompact,
              ]}
            >
              <Pressable
                onPress={() => handleNavPress('/(app)/profile')}
                accessibilityRole="button"
                accessibilityLabel={`Profile for ${userName}`}
                accessibilityState={{ selected: isRouteActive('/(app)/profile', pathname) }}
                style={({ pressed }) => [
                  styles.sidebarUserBtn,
                  sidebarCompact && styles.sidebarUserBtnCompact,
                  isRouteActive('/(app)/profile', pathname) && styles.sidebarLinkActive,
                  pressed && !prefersReducedMotion && styles.pressedFade,
                ]}
              >
                <Avatar
                  name={userName}
                  imageUrl={userPhotoUrl}
                  role={role}
                  size="sm"
                />
                {!sidebarCompact ? (
                  <View style={styles.sidebarUserTextCol}>
                    <Text style={styles.sidebarUserName} numberOfLines={1}>
                      {userName}
                    </Text>
                    <Text style={styles.sidebarUserRole} numberOfLines={1}>
                      {roleTitle(role)}
                    </Text>
                  </View>
                ) : null}
              </Pressable>

              <Pressable
                accessibilityRole="button"
                accessibilityLabel="Sign out"
                onPress={() => setSignOutDialogOpen(true)}
                style={({ pressed }) => [
                  styles.sidebarSignOutBtn,
                  sidebarCompact && styles.sidebarSignOutBtnCompact,
                  pressed && !prefersReducedMotion && styles.pressedFade,
                ]}
              >
                <Icon
                  name="logout"
                  size={componentDimensions.iconSize.sm}
                  color={colors.error}
                />
                {!sidebarCompact ? (
                  <Text style={styles.sidebarSignOutText}>Sign out</Text>
                ) : null}
              </Pressable>
            </View>
          </SafeAreaView>

          {/* Main Workspace Area */}
          <View style={styles.tabletMainContent}>
            <TopHeaderBar
              store={headerStore}
              role={role}
              pathname={pathname}
              isTablet
              width={width}
              unreadCount={unreadCount}
              userName={userName}
              userPhotoUrl={userPhotoUrl}
              sidebarCompact={sidebarCompact}
              onToggleSidebar={toggleSidebar}
            />
            <ConnectionStatusBanner />
            <View style={styles.contentViewport}>{children}</View>
          </View>
        </View>
        {signOutModal}
      </ShellLayoutContext.Provider>
    );
  }

  // Mobile Native-Grade Shell (Unified Header + Scroll Viewport + Bottom Navigation)
  return (
    <ShellLayoutContext.Provider value={layoutContextValue}>
      <View style={styles.mobileRoot}>
        <TopHeaderBar
          store={headerStore}
          role={role}
          pathname={pathname}
          isTablet={false}
          width={width}
          unreadCount={unreadCount}
          userName={userName}
          userPhotoUrl={userPhotoUrl}
          sidebarCompact={false}
          onToggleSidebar={toggleSidebar}
        />
        <ConnectionStatusBanner />

        <View style={styles.contentViewport}>{children}</View>

        <SafeAreaView edges={['bottom']} style={styles.bottomNavContainer}>
          <View style={[styles.tabBar, isCompactPhone && styles.tabBarCompact]}>
            {primaryTabs.map((link) => (
              <MobileTabItem
                key={link.href}
                link={link}
                selected={activeMobileHref === link.href}
                compactPhone={isCompactPhone}
                onPress={() => handleNavPress(link.href)}
              />
            ))}
          </View>
        </SafeAreaView>
      </View>
      {signOutModal}
    </ShellLayoutContext.Provider>
  );
}

const styles = StyleSheet.create({
  mobileRoot: {
    flex: 1,
    backgroundColor: colors.background,
  },
  tabletRoot: {
    flex: 1,
    flexDirection: 'row',
    backgroundColor: colors.background,
  },
  tabletMainContent: {
    flex: 1,
    minWidth: 0,
    backgroundColor: colors.background,
  },
  contentViewport: {
    flex: 1,
    minWidth: 0,
    minHeight: 0,
  },
  pressedFade: {
    opacity: 0.72,
  },

  // Unified Top Header (Mobile + Tablet/Desktop Workspace)
  topHeaderSafe: {
    backgroundColor: colors.surface,
    borderBottomWidth: borders.thin,
    borderBottomColor: colors.border,
  },
  topHeaderBar: {
    minHeight: layout.headerHeight,
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  topHeaderBarCompact: {
    paddingHorizontal: space.sm,
    gap: space.xs,
  },
  topHeaderBarTablet: {
    paddingHorizontal: space.xl,
    minHeight: 60,
  },
  topHeaderLeft: {
    flex: 1,
    minWidth: 0,
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  headerBackBtn: {
    width: layout.minTouchTarget,
    height: layout.minTouchTarget,
    borderRadius: radius.button,
    backgroundColor: colors.surfaceMuted,
    borderWidth: borders.thin,
    borderColor: colors.border,
    justifyContent: 'center',
    alignItems: 'center',
  },
  mobileBrandMarkWrap: {
    width: 34,
    height: 34,
    borderRadius: radius.sm,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    justifyContent: 'center',
    alignItems: 'center',
    padding: 3,
  },
  mobileBrandMark: {
    width: '100%',
    height: '100%',
  },
  topHeaderTitleBlock: {
    flex: 1,
    minWidth: 0,
    justifyContent: 'center',
  },
  topHeaderTitle: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: typography.size.titleSm,
    lineHeight: typography.lineHeight.titleSm,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
    letterSpacing: -0.2,
  },
  topHeaderTitleBrand: {
    fontFamily: typography.fontFamily.bold,
    fontWeight: typography.weight.bold,
    color: colors.primary,
  },
  topHeaderSubtitle: {
    fontFamily: typography.fontFamily.regular,
    fontSize: typography.size.small,
    lineHeight: typography.lineHeight.small,
    color: colors.textSecondary,
  },
  topHeaderRight: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    flexShrink: 0,
  },
  headerCustomAction: {
    flexShrink: 0,
  },
  headerActionBtn: {
    width: layout.minTouchTarget,
    height: layout.minTouchTarget,
    borderRadius: radius.button,
    justifyContent: 'center',
    alignItems: 'center',
    position: 'relative',
  },
  headerActionBtnActive: {
    backgroundColor: colors.surfaceSoftTeal,
  },
  bellBadge: {
    position: 'absolute',
    top: 6,
    right: 6,
    minWidth: 16,
    height: 16,
    borderRadius: radius.full,
    backgroundColor: colors.error,
    borderWidth: borders.medium,
    borderColor: colors.surface,
    paddingHorizontal: 3,
    justifyContent: 'center',
    alignItems: 'center',
  },
  bellBadgeText: {
    fontFamily: typography.fontFamily.bold,
    fontSize: 9,
    lineHeight: 11,
    fontWeight: typography.weight.bold,
    color: colors.errorForeground,
    textAlign: 'center',
  },
  headerAvatarBtn: {
    width: layout.minTouchTarget,
    height: layout.minTouchTarget,
    borderRadius: radius.full,
    justifyContent: 'center',
    alignItems: 'center',
    borderWidth: borders.thin,
    borderColor: 'transparent',
  },
  headerAvatarBtnActive: {
    borderColor: colors.accent,
    backgroundColor: colors.surfaceSoftTeal,
  },
  desktopUserChip: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    minHeight: layout.minTouchTarget,
    paddingLeft: space.xs,
    paddingRight: space.md,
    paddingVertical: space.xs,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceMuted,
    borderWidth: borders.thin,
    borderColor: colors.border,
    maxWidth: 220,
  },
  desktopUserChipText: {
    minWidth: 0,
    flexShrink: 1,
  },
  desktopUserName: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: typography.size.small,
    lineHeight: 16,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  desktopUserRole: {
    fontFamily: typography.fontFamily.regular,
    fontSize: typography.size.tiny,
    lineHeight: 14,
    color: colors.textSecondary,
  },

  // Mobile Bottom Navigation Bar
  bottomNavContainer: {
    backgroundColor: colors.surface,
    borderTopWidth: borders.thin,
    borderTopColor: colors.border,
  },
  tabBar: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-around',
    paddingHorizontal: space.sm,
    paddingTop: space.xxs,
    paddingBottom: space.xs,
    minHeight: 58,
  },
  tabBarCompact: {
    paddingHorizontal: space.xs,
  },
  tabItem: {
    flex: 1,
    minWidth: 0,
    minHeight: 52,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: 2,
    paddingVertical: space.xxs,
    position: 'relative',
  },
  tabItemCompact: {
    paddingHorizontal: 1,
  },
  tabItemPressed: {
    opacity: 0.72,
  },
  tabActiveIndicatorBar: {
    position: 'absolute',
    top: 0,
    width: 24,
    height: 2.5,
    borderRadius: radius.full,
    backgroundColor: colors.accent,
  },
  tabIconWrapper: {
    width: componentDimensions.tabIconWrapper.width,
    height: componentDimensions.tabIconWrapper.height,
    borderRadius: radius.badge,
    alignItems: 'center',
    justifyContent: 'center',
  },
  tabIconWrapperActive: {
    backgroundColor: colors.surfaceSoftTeal,
  },
  tabLabel: {
    fontFamily: typography.fontFamily.medium,
    fontSize: typography.size.tiny,
    lineHeight: 14,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
    marginTop: 3,
    textAlign: 'center',
  },
  tabLabelCompact: {
    letterSpacing: -0.15,
  },
  tabLabelActive: {
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
    color: colors.primary,
  },

  // Tablet & Desktop Sidebar
  sidebar: {
    backgroundColor: colors.surface,
    borderRightWidth: borders.thin,
    borderRightColor: colors.border,
    paddingVertical: space.md,
    justifyContent: 'space-between',
    ...shadow.sm,
  },
  sidebarExpanded: {
    width: SIDEBAR_EXPANDED_WIDTH,
    paddingHorizontal: space.md,
  },
  sidebarCompact: {
    width: SIDEBAR_COMPACT_WIDTH,
    paddingHorizontal: space.sm,
  },
  sidebarBrand: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    paddingHorizontal: space.sm,
    paddingBottom: space.md,
    marginBottom: space.xs,
    borderBottomWidth: borders.thin,
    borderBottomColor: colors.borderSubtle,
    minHeight: 52,
  },
  sidebarBrandCompact: {
    justifyContent: 'center',
    paddingHorizontal: 0,
  },
  sidebarLogoFrame: {
    width: 36,
    height: 36,
    borderRadius: radius.sm,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: 3,
    justifyContent: 'center',
    alignItems: 'center',
    flexShrink: 0,
  },
  sidebarLogoImage: {
    width: '100%',
    height: '100%',
  },
  sidebarBrandTextCol: {
    flex: 1,
    minWidth: 0,
  },
  sidebarBrandTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: colors.primary,
  },
  sidebarBrandSubtitle: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: typography.size.tiny,
    color: colors.accent,
    fontWeight: typography.weight.semibold,
    textTransform: 'uppercase',
    letterSpacing: 0.6,
  },
  sidebarScrollContent: {
    paddingVertical: space.sm,
    gap: space.md,
  },
  sidebarScrollContentCompact: {
    alignItems: 'center',
    gap: space.sm,
  },
  sidebarGroup: {
    gap: space.xs,
    width: '100%',
  },
  sidebarGroupDividerCompact: {
    paddingTop: space.sm,
    borderTopWidth: borders.thin,
    borderTopColor: colors.borderSubtle,
  },
  sidebarGroupTitle: {
    ...typographyStyles.label,
    paddingHorizontal: space.sm,
    marginBottom: 2,
    color: colors.textSubtle,
  },
  sidebarGroupList: {
    gap: 3,
  },
  sidebarLink: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    minHeight: layout.minTouchTarget,
    paddingVertical: space.sm,
    paddingHorizontal: space.md,
    borderRadius: radius.button,
    position: 'relative',
  },
  sidebarLinkCompact: {
    width: layout.minTouchTarget,
    height: layout.minTouchTarget,
    paddingHorizontal: 0,
    justifyContent: 'center',
    alignSelf: 'center',
  },
  sidebarLinkActive: {
    backgroundColor: colors.surfaceSecondary,
  },
  sidebarLinkIndicator: {
    position: 'absolute',
    left: 0,
    top: 9,
    bottom: 9,
    width: 3,
    borderRadius: radius.full,
    backgroundColor: colors.accent,
  },
  sidebarIconWrap: {
    position: 'relative',
    justifyContent: 'center',
    alignItems: 'center',
  },
  sidebarCompactDot: {
    position: 'absolute',
    top: -2,
    right: -3,
    width: 8,
    height: 8,
    borderRadius: radius.full,
    backgroundColor: colors.error,
    borderWidth: borders.thin,
    borderColor: colors.surface,
  },
  sidebarLinkLabel: {
    flex: 1,
    fontFamily: typography.fontFamily.medium,
    fontSize: typography.size.body,
    color: colors.textSecondary,
    fontWeight: typography.weight.medium,
  },
  sidebarLinkLabelActive: {
    fontFamily: typography.fontFamily.semibold,
    color: colors.primary,
    fontWeight: typography.weight.semibold,
  },
  sidebarUnreadPill: {
    minWidth: 20,
    height: 20,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceSoftTeal,
    borderWidth: borders.thin,
    borderColor: colors.accentBorder,
    paddingHorizontal: 6,
    justifyContent: 'center',
    alignItems: 'center',
  },
  sidebarUnreadPillText: {
    fontFamily: typography.fontFamily.bold,
    fontSize: 10,
    color: colors.accent,
    fontWeight: typography.weight.bold,
  },

  // Sidebar Footer
  sidebarFooter: {
    paddingTop: space.sm,
    borderTopWidth: borders.thin,
    borderTopColor: colors.borderSubtle,
    gap: space.xs,
  },
  sidebarFooterCompact: {
    alignItems: 'center',
  },
  sidebarUserBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    minHeight: layout.minTouchTarget,
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    borderRadius: radius.button,
  },
  sidebarUserBtnCompact: {
    width: layout.minTouchTarget,
    height: layout.minTouchTarget,
    paddingHorizontal: 0,
    justifyContent: 'center',
  },
  sidebarUserTextCol: {
    flex: 1,
    minWidth: 0,
  },
  sidebarUserName: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: typography.size.small,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  sidebarUserRole: {
    fontFamily: typography.fontFamily.regular,
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
  },
  sidebarSignOutBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    minHeight: layout.minTouchTarget,
    paddingVertical: space.sm,
    paddingHorizontal: space.md,
    borderRadius: radius.button,
  },
  sidebarSignOutBtnCompact: {
    width: layout.minTouchTarget,
    height: layout.minTouchTarget,
    paddingHorizontal: 0,
    justifyContent: 'center',
  },
  sidebarSignOutText: {
    fontFamily: typography.fontFamily.semibold,
    color: colors.error,
    fontSize: typography.size.small,
    fontWeight: typography.weight.semibold,
  },
});
