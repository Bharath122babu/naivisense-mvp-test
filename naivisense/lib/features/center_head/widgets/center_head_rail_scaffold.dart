import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/center_head/screens/reference_jobs_screen.dart';
import 'package:naivisense/features/center_head/widgets/center_head_sidebar_rail.dart';
import 'package:naivisense/features/center_head/widgets/gradient_header.dart';
import 'package:naivisense/features/center_head/widgets/center_head_management_tabs.dart';
import 'package:naivisense/features/center_head/widgets/quick_actions_section.dart';
import 'package:naivisense/features/center_head/widgets/recent_activity_section.dart';
import 'package:naivisense/features/sessions/session_hub.dart';

/// Tablet/desktop layout for Center Head dashboard using a collapsible navigation rail.
class CenterHeadRailScaffold extends StatelessWidget {
  final Responsive r;
  final String userName;
  final VoidCallback onCalendar;
  final VoidCallback onPayments;
  final VoidCallback onVerificationQueue;
  final VoidCallback onNotifications;
  final VoidCallback onSettings;
  final VoidCallback onProfile;
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final AsyncValue<List<ChildModel>> children;
  final AsyncValue<List<TherapistOverview>> therapists;
  final AsyncValue<List<UserModel>> parents;
  final AsyncValue<Map<String, dynamic>> paymentsSummary;
  final AsyncValue<List<VerificationItem>> pendingVerifications;

  const CenterHeadRailScaffold({
    super.key,
    required this.r,
    required this.userName,
    required this.onCalendar,
    required this.onPayments,
    required this.onVerificationQueue,
    required this.onNotifications,
    required this.onSettings,
    required this.onProfile,
    required this.onLogout,
    required this.onRefresh,
    required this.children,
    required this.therapists,
    required this.parents,
    required this.paymentsSummary,
    required this.pendingVerifications,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              left: CenterHeadSidebarRail.collapsedWidth,
              top: 0,
              right: 0,
              bottom: 0,
              child: RefreshIndicator(
                onRefresh: onRefresh,
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: r.horizontalPadding,
                        vertical: r.verticalPadding,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: r.isDesktop ? 1200 : r.maxWidth,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SessionHubButton(),
                                OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const ReferenceJobsScreen(),
                                    ),
                                  ),
                                  icon: const Icon(Icons.menu_book_outlined),
                                  label: const Text('AI reference guidance'),
                                ),
                                GradientHeader(
                                  name: userName,
                                  children: children,
                                  therapists: therapists,
                                  parents: parents,
                                  paymentsSummary: paymentsSummary,
                                  pendingVerifications: pendingVerifications,
                                ),

                                r.gapH(24, tablet: 28, desktop: 32),

                                r.isDesktop
                                    ? Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            flex: 2,
                                            child: QuickActionsSection(
                                              onEnrollTherapist: () => context.push(
                                                '/center-head/enroll-therapist',
                                              ),
                                              onRegisterParent: () =>
                                                  context.push(
                                                    '/center-head/enroll-parent',
                                                  ),
                                              onEnrollChild: () => context.push(
                                                '/center-head/enroll',
                                              ),
                                            ),
                                          ),
                                          r.gapW(28),
                                          const Expanded(
                                            flex: 1,
                                            child: RecentActivitySection(),
                                          ),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          QuickActionsSection(
                                            onEnrollTherapist: () => context.push(
                                              '/center-head/enroll-therapist',
                                            ),
                                            onRegisterParent: () =>
                                                context.push(
                                                  '/center-head/enroll-parent',
                                                ),
                                            onEnrollChild: () => context.push(
                                              '/center-head/enroll',
                                            ),
                                          ),
                                          r.gapH(28),
                                          const RecentActivitySection(),
                                        ],
                                      ),

                                r.gapH(24, tablet: 28, desktop: 32),

                                CenterHeadManagementTabs(
                                  therapists: therapists,
                                  parents: parents,
                                  children: children,
                                ),

                                r.gapH(24, tablet: 28, desktop: 32),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: CenterHeadSidebarRail(
                userName: userName,
                onCalendar: onCalendar,
                onPayments: onPayments,
                onVerificationQueue: onVerificationQueue,
                onNotifications: onNotifications,
                onSettings: onSettings,
                onProfile: onProfile,
                onLogout: onLogout,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
