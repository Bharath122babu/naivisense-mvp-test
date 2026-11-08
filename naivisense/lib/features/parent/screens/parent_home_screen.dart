import '../../care/care_workspace.dart';
import '../../../shared/widgets/child_directory.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';
import 'package:naivisense/features/parent/widget/parent_child_card.dart';
import 'package:naivisense/features/parent/widget/parent_home_header.dart';
import 'package:naivisense/features/parent/widget/parent_stats_section.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/child.dart';
import '../../../features/auth/providers/auth_provider.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../providers/parent_provider.dart';

class ParentHomeScreen extends StatelessWidget {
  const ParentHomeScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const CareWorkspace(home: _ParentOverview(), clinical: false);
}

class _ParentOverview extends ConsumerStatefulWidget {
  const _ParentOverview();
  @override
  ConsumerState<_ParentOverview> createState() => _ParentOverviewState();
}

class _ParentOverviewState extends ConsumerState<_ParentOverview> {
  bool _refreshing = false;
  @override
  Widget build(BuildContext context) {
    ref.watch(parentTodayClockProvider);
    final responsive = Responsive(context);

    final user = ref.watch(authProvider).valueOrNull?.user;
    final children = ref.watch(parentChildrenProvider);
    final childList = children.valueOrNull ?? const <ChildModel>[];

    NextUpSummary? nextUp;
    var tasksLeft = 0;
    var activePlans = 0;
    var openAlerts = 0;
    var plansReady =
        children.hasValue && !children.hasError && !children.isLoading;
    var tasksReady = plansReady;
    var alertsReady = plansReady;

    for (final child in childList) {
      final sessions = ref.watch(parentUpcomingSessionsProvider(child.id));
      final upcoming = sessions.valueOrNull
          ?.where((s) => s.scheduledAt.isAfter(DateTime.now()))
          .toList();
      upcoming?.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

      if (upcoming != null && upcoming.isNotEmpty) {
        final candidate = upcoming.first;
        if (nextUp == null ||
            candidate.scheduledAt.isBefore(nextUp.scheduledAt)) {
          String? therapistName;
          for (final assignment in child.therapists) {
            if (assignment.therapistId == candidate.therapistId) {
              therapistName = assignment.therapistName;
              break;
            }
          }
          nextUp = NextUpSummary(
            childName: child.name.split(' ').first,
            sessionLabel:
                '${candidate.typeLabel} with ${therapistName?.trim().isNotEmpty == true ? therapistName : "your therapist"}',
            scheduledAt: candidate.scheduledAt,
            displayAt: candidate.centerScheduledAt,
            timezone: candidate.centerTimezone,
          );
        }
      }

      final plan = ref.watch(parentActivePlanProvider(child.id));
      plansReady &= plan.hasValue && !plan.hasError && !plan.isLoading;
      final planValue = plan.valueOrNull;
      if (planValue != null) {
        if (planValue.isCurrent) activePlans++;
        final taskLogs = ref.watch(parentTaskLogsProvider(child.id));
        tasksReady &=
            taskLogs.hasValue && !taskLogs.hasError && !taskLogs.isLoading;
        final logs = taskLogs.valueOrNull ?? const [];
        tasksLeft += tasksForToday(
          planValue,
          logs,
        ).where((entry) => !entry.logged).length;
      }

      final alerts = ref.watch(parentAlertsProvider(child.id));
      alertsReady &= alerts.hasValue && !alerts.hasError && !alerts.isLoading;
      openAlerts +=
          alerts.valueOrNull?.where((a) => a.status == 'open').length ?? 0;
    }

    Future<void> doRefresh() async {
      if (_refreshing) return;
      _refreshing = true;
      try {
        ref.invalidate(parentUpcomingSessionsProvider);
        ref.invalidate(parentSessionsProvider);
        ref.invalidate(parentActivePlanProvider);
        ref.invalidate(parentTaskLogsProvider);
        ref.invalidate(parentAlertsProvider);
        ref.invalidate(parentChildrenProvider);
        await Future.wait<void>(
          [
            ref.read(parentChildrenProvider.future).then<void>((_) {}),
            for (final child in childList) ...[
              ref
                  .read(parentUpcomingSessionsProvider(child.id).future)
                  .then<void>((_) {}),
              ref
                  .read(parentActivePlanProvider(child.id).future)
                  .then<void>((_) {}),
              ref
                  .read(parentTaskLogsProvider(child.id).future)
                  .then<void>((_) {}),
              ref
                  .read(parentAlertsProvider(child.id).future)
                  .then<void>((_) {}),
            ],
          ].map((future) => future.catchError((Object _) {})),
        );
      } finally {
        _refreshing = false;
      }
    }

    final contentMaxWidth = responsive.isDesktop
        ? double.infinity
        : responsive.maxWidth;

    final scrollBody = RefreshIndicator(
      onRefresh: doRefresh,

      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,

        slivers: [
          SliverSafeArea(
            bottom: false,
            // Sidebar (desktop only) already provides left-edge safe area
            // and its own vertical padding, so the header's top padding
            // here still applies but the outer SafeArea only needs to
            // guard the notch/status-bar side, same as before.
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: Padding(
                    padding: EdgeInsets.all(responsive.horizontalPadding),
                    child: ParentHomeHeader(
                      parentName: user?.name.split(' ').first ?? 'Parent',
                      nextUp: nextUp,
                      onRefresh: doRefresh,

                      onLogoutTap: () =>
                          ref.read(authProvider.notifier).logout(),
                    ),
                  ),
                ),
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: contentMaxWidth),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: responsive.horizontalPadding,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Your Children",
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: responsive.sp(
                                24,
                                tablet: 28,
                                desktop: 30,
                              ),
                            ),
                      ),

                      responsive.gapH(18),

                      children.when(
                        loading: () => const sw.LoadingWidget(),

                        error: (e, _) => sw.ErrorWidget(
                          message: ErrorHandlerService.handle(e).message,
                          onRetry: doRefresh,
                        ),

                        data: (list) {
                          if (list.isEmpty) {
                            return const sw.EmptyWidget(
                              message: "No children registered yet",
                              icon: Icons.child_care,
                            );
                          }

                          return ChildDirectory(
                            children: list,
                            cardBuilder: (child) =>
                                ParentChildCard(child: child),
                          );
                        },
                      ),

                      responsive.gapH(20),
                      ParentStatsSection(
                        tasksLeft: plansReady && tasksReady ? tasksLeft : null,
                        activePlans: plansReady ? activePlans : null,
                        openAlerts: alertsReady ? openAlerts : null,
                        childCount: children.hasValue && !children.hasError
                            ? childList.length
                            : null,
                      ),

                      responsive.gapH(24),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(child: scrollBody),
    );
  }
}
