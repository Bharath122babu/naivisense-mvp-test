import '../../features/sessions/appointment_calendar.dart';
import '../../features/center_head/widgets/google_calendar_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/session_recovery_screen.dart';
import '../../features/auth/screens/join_centre_screen.dart';
import '../../features/auth/screens/password_recovery_screen.dart';
import '../../features/auth/screens/account_password_screen.dart';
import '../../features/auth/screens/centre_status_screen.dart';
import '../../features/platform_admin/screens/platform_admin_screen.dart';
import '../../features/center_head/screens/centre_profile_screen.dart';
import 'account_access.dart';
import '../../data/repositories/children_repository.dart';
import '../../features/therapist/screens/therapist_home_screen.dart';
import '../../features/parent/screens/parent_home_screen.dart';
import '../../features/parent/screens/child_detail_screen.dart';
import '../../features/parent/screens/raise_alert_screen.dart';
import '../../features/parent/screens/chatbot_screen.dart';
import '../../features/center_head/screens/center_head_home_screen.dart';
import '../../features/center_head/screens/enrollment_wizard_screen.dart';
import '../../features/center_head/screens/therapist_enrollment_wizard_screen.dart';
import '../../features/center_head/screens/admin_child_report_screen.dart';
import '../../features/center_head/screens/parent_enrollment_screen.dart';
import '../../features/lead_therapist/screens/lead_therapist_home_screen.dart';
import '../../features/dietician/screens/dietician_home_screen.dart';
import '../../features/dietician/screens/dietician_child_profile_screen.dart';
import '../../features/clinical_psychologist/screens/clinical_psychologist_home_screen.dart';
import '../../features/center_head/screens/payments_screen.dart';
import '../../features/center_head/screens/settings_screen.dart';
import '../../data/models/child.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshSignal = ValueNotifier<int>(0);
  ref.listen(authProvider, (_, next) {
    refreshSignal.value++;
  });
  ref.onDispose(refreshSignal.dispose);

  final router = GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshSignal,
    redirect: (context, state) {
      final authState = ref.read(authProvider);
      final status = authState.valueOrNull?.status;
      final onAuthPage =
          state.matchedLocation == '/join-centre' ||
          state.matchedLocation == '/accept-invite' ||
          state.matchedLocation == '/login' ||
          state.matchedLocation == '/forgot-password' ||
          state.matchedLocation == '/reset-password' ||
          state.matchedLocation == '/verify-email';

      if (status == AuthStatus.unavailable ||
          status == AuthStatus.signOutPending ||
          status == AuthStatus.unknown ||
          status == null) {
        // The application shell shows the recovery gate while retaining the
        // original deep link (including one-time invitation/reset tokens).
        return null;
      }
      if (status == AuthStatus.unauthenticated && !onAuthPage) return '/login';
      if (status == AuthStatus.authenticated) {
        if (state.matchedLocation == '/accept-invite' ||
            state.matchedLocation == '/reset-password' ||
            state.matchedLocation == '/verify-email' ||
            state.matchedLocation == '/forgot-password')
          return null;
        final user = authState.valueOrNull?.user;
        if (user != null) {
          final gate = accountAccessRedirect(user, state.matchedLocation);
          if (gate != null) return gate;
          if (user.mustChangePassword ||
              (user.role != 'platform_admin' && user.centreStatus != 'active'))
            return null;
          if (state.matchedLocation == '/change-password' ||
              (state.matchedLocation == '/centre-profile' &&
                  user.role == 'center_head'))
            return null;
        }
        final role = authState.valueOrNull?.user?.role ?? '';
        final home = switch (role) {
          'platform_admin' => '/platform-admin',
          'therapist' => '/therapist',
          'parent' => '/parent',
          'center_head' => '/center-head',
          'lead_therapist' => '/lead-therapist',
          'dietician' => '/dietician',
          'clinical_psychologist' => '/clinical-psychologist',
          _ => '/login',
        };

        if (onAuthPage || state.matchedLocation == '/session-recovery')
          return home;
        // Keep users inside the route tree for their authenticated role. The
        // backend already enforces RBAC; this prevents avoidable 403 screens
        // caused by stale/deep links from another role.
        if (home != '/login' &&
            state.matchedLocation != home &&
            !state.matchedLocation.startsWith('$home/')) {
          return home;
        }
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/session-recovery',
        builder: (ctx, _) => const SessionRecoveryScreen(),
      ),
      GoRoute(
        path: '/accept-invite',
        builder: (ctx, state) => AccountPasswordScreen(
          acceptingInvite: true,
          invitationToken: state.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: '/change-password',
        builder: (ctx, _) => const AccountPasswordScreen(),
      ),
      GoRoute(
        path: '/centre-status',
        builder: (ctx, _) => const CentreStatusScreen(),
      ),
      GoRoute(
        path: '/centre-profile',
        builder: (ctx, _) => const CentreProfileScreen(),
      ),
      GoRoute(
        path: '/platform-admin',
        builder: (ctx, _) => const PlatformAdminScreen(),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (ctx, state) => PasswordRecoveryScreen(
          verification: true,
          token: state.uri.queryParameters['token'],
        ),
      ),
      GoRoute(path: '/login', builder: (ctx, _) => const LoginScreen()),
      GoRoute(path: '/register', redirect: (ctx, _) => '/login'),
      GoRoute(
        path: '/join-centre',
        builder: (ctx, _) => const JoinCentreScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (ctx, _) => const PasswordRecoveryScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (ctx, state) =>
            PasswordRecoveryScreen(token: state.uri.queryParameters['token']),
      ),
      GoRoute(
        path: '/therapist',
        builder: (ctx, _) => const TherapistHomeScreen(),
      ),
      GoRoute(
        path: '/parent',
        builder: (ctx, _) => const ParentHomeScreen(),
        routes: [
          GoRoute(
            path: 'child/:childId',
            builder: (ctx, state) => _RouteChild(
              id: state.pathParameters['childId']!,
              extra: state.extra,
              builder: (child) => ChildDetailScreen(
                child: child,
                initialTab: state.uri.queryParameters['tab'] == 'plan' ? 2 : 0,
              ),
            ),
            routes: [
              GoRoute(
                path: 'alert',
                builder: (ctx, state) => _RouteChild(
                  id: state.pathParameters['childId']!,
                  extra: state.extra,
                  builder: (child) => RaiseAlertScreen(child: child),
                ),
              ),
            ],
          ),
          GoRoute(path: 'chatbot', builder: (ctx, _) => const ChatbotScreen()),
        ],
      ),
      GoRoute(
        path: '/lead-therapist',
        builder: (ctx, _) => const LeadTherapistHomeScreen(),
      ),
      GoRoute(
        path: '/dietician',
        builder: (ctx, _) => const DieticianHomeScreen(),
        routes: [
          GoRoute(
            path: 'child/:childId',
            builder: (ctx, state) => DieticianChildProfileScreen(
              childId: state.pathParameters['childId']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/clinical-psychologist',
        builder: (ctx, _) => const ClinicalPsychologistHomeScreen(),
      ),
      GoRoute(
        path: '/center-head',
        builder: (ctx, _) => const CenterHeadHomeScreen(),
        routes: [
          GoRoute(
            path: 'calendar',
            builder: (ctx, state) => GoogleCalendarScreen(
              outcome: state.uri.queryParameters['google'],
            ),
          ),
          GoRoute(
            path: 'appointments',
            builder: (ctx, state) => const AppointmentCalendar(),
          ),
          GoRoute(
            path: 'enroll',
            builder: (ctx, _) => const EnrollmentWizardScreen(),
          ),
          GoRoute(
            path: 'enroll-therapist',
            builder: (ctx, _) => const TherapistEnrollmentWizardScreen(),
          ),
          GoRoute(
            path: 'enroll-parent',
            builder: (ctx, _) => const ParentEnrollmentScreen(),
          ),
          GoRoute(
            path: 'payments',
            builder: (ctx, _) => const PaymentsScreen(),
          ),
          GoRoute(
            path: 'settings',
            builder: (ctx, _) => const SettingsScreen(),
          ),
          GoRoute(
            path: 'child/:childId',
            builder: (ctx, state) => _RouteChild(
              id: state.pathParameters['childId']!,
              extra: state.extra,
              builder: (child) => AdminChildReportScreen(child: child),
            ),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('This page could not be found.'),
            TextButton(
              onPressed: () => context.go('/login'),
              child: const Text('Return to app'),
            ),
          ],
        ),
      ),
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Route extras are an optimization for in-app navigation. A web refresh or
/// opened link has no extra, so load the child by ID instead of casting null.
class _RouteChild extends ConsumerWidget {
  const _RouteChild({
    required this.id,
    required this.extra,
    required this.builder,
  });

  final String id;
  final Object? extra;
  final Widget Function(ChildModel) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(authProvider).valueOrNull?.status !=
        AuthStatus.authenticated) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final supplied = extra;
    if (supplied is ChildModel && supplied.id == id) {
      return builder(supplied);
    }

    return ref
        .watch(childByIdProvider(id))
        .when(
          data: builder,
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (error, stack) => Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load this child.'),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => ref.invalidate(childByIdProvider(id)),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        );
  }
}
