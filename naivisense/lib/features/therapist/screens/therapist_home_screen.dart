import '../../care/care_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/therapist/widgets/build_children_list.dart';
import 'package:naivisense/features/therapist/widgets/build_today_sessions.dart';
import 'package:naivisense/features/therapist/widgets/home/therapist_home_header.dart';
import 'package:naivisense/features/therapist/widgets/home/therapist_stats_section.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/therapist_provider.dart';
import 'create_session_screen.dart';

class TherapistHomeScreen extends StatelessWidget {
  const TherapistHomeScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const CareWorkspace(home: _TherapistOverview(), clinical: true);
}

class _TherapistOverview extends ConsumerStatefulWidget {
  const _TherapistOverview();
  @override
  ConsumerState<_TherapistOverview> createState() => _TherapistOverviewState();
}

class _TherapistOverviewState extends ConsumerState<_TherapistOverview> {
  bool _refreshing = false;
  @override
  Widget build(BuildContext context) {
    final responsive = Responsive(context);

    final children = ref.watch(therapistChildrenProvider);
    final sessions = ref.watch(therapistSessionsProvider);
    final notesOwed = ref.watch(therapistNotesOwedProvider);
    final pending = ref.watch(therapistPendingVerificationsProvider);

    Future<void> doRefresh() async {
      if (_refreshing) return;
      _refreshing = true;
      try {
        ref.invalidate(therapistChildrenProvider);
        ref.invalidate(therapistSessionsProvider);
        ref.invalidate(therapistNotesOwedProvider);
        ref.invalidate(therapistPendingVerificationsProvider);
        await Future.wait<void>(
          [
            ref.read(therapistChildrenProvider.future).then<void>((_) {}),
            ref.read(therapistSessionsProvider.future).then<void>((_) {}),
            ref.read(therapistNotesOwedProvider.future).then<void>((_) {}),
            ref
                .read(therapistPendingVerificationsProvider.future)
                .then<void>((_) {}),
          ].map((future) => future.catchError((Object _) {})),
        );
      } finally {
        _refreshing = false;
      }
    }

    Future<void> openCreateSession() async {
      final created = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const CreateSessionScreen()),
      );
      if (created == true && context.mounted) {
        ref.invalidate(therapistSessionsProvider);
        ref.invalidate(therapistNotesOwedProvider);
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
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: Padding(
                    padding: EdgeInsets.all(responsive.horizontalPadding),
                    child: TherapistHomeHeader(
                      children: children,
                      sessions: sessions,
                      notesOwed: notesOwed,
                      pending: pending,
                      onRefresh: doRefresh,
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
                      ChildrenListSection(
                        children: children,
                        sessions: sessions,
                        onRetry: doRefresh,
                      ),

                      responsive.gapH(16),
                      TherapistStatsSection(
                        children: children,
                        sessions: sessions,
                        notesOwed: notesOwed,
                        pending: pending,
                      ),

                      responsive.gapH(28),

                      TodaySessions(sessions: sessions, children: children),

                      responsive.gapH(12, tablet: 16, desktop: 20),

                      PendingVerificationSection(
                        pending: pending,
                        onRefresh: doRefresh,
                      ),

                      responsive.gapH(12, tablet: 16, desktop: 20),

                      responsive.gapH(32),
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
      floatingActionButton: responsive.isMobile
          ? FloatingActionButton(
              tooltip: 'Schedule new session',
              onPressed: openCreateSession,
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add),
            )
          : FloatingActionButton.extended(
              onPressed: openCreateSession,
              icon: const Icon(Icons.add),
              label: const Text('New Session'),
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
            ),
    );
  }
}
