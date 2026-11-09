import 'package:naivisense/core/utils/appointment_time.dart';
import 'package:naivisense/features/sessions/appointment_calendar.dart';
import 'package:flutter/material.dart';
import '../../../center_head/screens/verification_queue_screen.dart';
import '../../../../shared/widgets/brand_logo.dart';
import '../../../../data/services/error_handler_service.dart';
import '../../../../shared/widgets/state_widgets.dart' as sw;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/therapist/screens/therapist_profile_screen.dart';

/// Soonest session that hasn't ended yet (in progress or upcoming), across
/// all of a therapist's loaded sessions — computed client-side the same
/// way Parent Home's `NextUpSummary` is (no aggregate provider exists for
/// this either). Null when nothing qualifies, in which case the header's
/// "Next session" card is omitted, matching Parent's `nextUp == null`
/// behavior.
class NextSessionSummary {
  final String childName;
  final String sessionLabel;
  final DateTime scheduledAt;
  final DateTime? displayAt;
  final String? timezone;

  const NextSessionSummary({
    required this.childName,
    required this.sessionLabel,
    required this.scheduledAt,
    this.displayAt,
    this.timezone,
  });
}

/// Therapist Home's gradient hero header — restyled to match
/// `ParentHomeHeader`'s shape exactly (see that file): a plain "Hi
/// {name}" greeting, a separate translucent "Next session" card below it
/// instead of folding the count into the greeting text, and icon-button
/// actions (Profile, Logout) top-right instead of the old tap-the-name
/// affordance. Stat pills move out of this header entirely — see
/// `TherapistStatsSection`, matching how Parent keeps its stats in a
/// separate section below the header rather than inside it.
class TherapistHomeHeader extends ConsumerWidget {
  final AsyncValue<List<ChildModel>> children;
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<int> notesOwed;
  final AsyncValue<List<VerificationItem>> pending;
  final VoidCallback? onRefresh;

  const TherapistHomeHeader({
    super.key,
    required this.children,
    required this.sessions,
    required this.notesOwed,
    required this.pending,
    this.onRefresh,
  });

  NextSessionSummary? _nextSession(
    List<SessionModel> allSessions,
    List<ChildModel> childList,
  ) {
    final now = DateTime.now();
    final candidates =
        allSessions
            .where((s) => s.status == 'scheduled' && s.endAt.isAfter(now))
            .toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    if (candidates.isEmpty) return null;

    final soonest = candidates.first;
    final childName = childList
        .firstWhere(
          (c) => c.id == soonest.childId,
          orElse: () => ChildModel(
            id: '',
            name: 'a child',
            ageYears: 0,
            diagnosis: const [],
            severity: 'mild',
            centerId: '',
            therapists: const [],
            parentId: '',
          ),
        )
        .name;

    return NextSessionSummary(
      childName: childName,
      sessionLabel: soonest.typeLabel,
      scheduledAt: soonest.scheduledAt,
      displayAt: soonest.centerScheduledAt,
      timezone: soonest.centerTimezone,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);
    final user = ref.watch(authProvider).valueOrNull?.user;

    final allSessions = sessions.valueOrNull ?? const <SessionModel>[];
    final childList = children.valueOrNull ?? const <ChildModel>[];
    final notesOwedCount = notesOwed.isLoading || notesOwed.hasError
        ? 0
        : notesOwed.valueOrNull ?? 0;
    final nextSession = _nextSession(allSessions, childList);

    final greeting = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (r.isDesktop) ...[
          const BrandLogo(size: 40),
          const SizedBox(height: 12),
        ],
        Text(
          AppDateUtils.formatFullDate(DateTime.now()),
          style: TextStyle(
            color: Colors.white70,
            fontSize: r.sp(13, tablet: 14, desktop: 15),
            fontWeight: FontWeight.w500,
          ),
        ),
        r.gapH(5),
        Text(
          'Hi ${user?.name.split(' ').first ?? 'Therapist'}',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: r.sp(28, tablet: 32, desktop: 36),
          ),
        ),
      ],
    );

    final nextSessionCard = nextSession == null
        ? null
        : Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: r.w(16),
              vertical: r.h(14),
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .16),
              borderRadius: r.borderRadius(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Next session',
                  style: TextStyle(color: Colors.white70, fontSize: r.sp(12.5)),
                ),
                r.gapH(4),
                Text(
                  '${nextSession.childName} · ${nextSession.sessionLabel}',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: r.sp(15),
                  ),
                ),
                r.gapH(3),
                Text(
                  '${appointmentDate(nextSession.displayAt ?? nextSession.scheduledAt)} · '
                  '${appointmentTime(nextSession.displayAt ?? nextSession.scheduledAt)} · ${nextSession.timezone ?? 'local time'}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .9),
                    fontSize: r.sp(13),
                  ),
                ),
              ],
            ),
          );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Appointments',
          icon: const Icon(Icons.calendar_month_outlined, color: Colors.white),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const AppointmentCalendar(),
            ),
          ),
        ),
        if (onRefresh != null)
          IconButton(
            tooltip: 'Refresh care data',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh, color: Colors.white),
          ),
        _HeaderIconButton(
          icon: Icons.person_outline,
          tooltip: 'My Profile',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TherapistProfileScreen()),
          ),
          r: r,
        ),
        r.gapW(8),
        _HeaderIconButton(
          icon: Icons.logout,
          tooltip: 'Logout',
          onTap: () => ref.read(authProvider.notifier).logout(),
          r: r,
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(
            r.w(20, tablet: 24, desktop: 28),
            r.h(16, tablet: 18, desktop: 20),
            r.w(20, tablet: 24, desktop: 28),
            r.h(20, tablet: 24, desktop: 28),
          ),
          decoration: BoxDecoration(
            gradient: AppColors.therapistGradient,
            borderRadius: r.borderRadius(18, tablet: 20, desktop: 24),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryBlue.withValues(alpha: .12),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          // Desktop: greeting / next-session / actions sit side by side,
          // matching ParentHomeHeader's desktop arrangement exactly.
          // Mobile/tablet keep the stacked layout.
          child: r.isDesktop && MediaQuery.textScalerOf(context).scale(1) <= 1.3
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: greeting),
                    r.gapW(20),
                    if (nextSessionCard != null)
                      Expanded(child: nextSessionCard)
                    else
                      const Spacer(),
                    r.gapW(8),
                    actions,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (MediaQuery.sizeOf(context).width < 480 ||
                        MediaQuery.textScalerOf(context).scale(1) > 1.3) ...[
                      Align(alignment: Alignment.centerRight, child: actions),
                      const SizedBox(height: 12),
                      greeting,
                    ] else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: greeting),
                          actions,
                        ],
                      ),
                    if (nextSessionCard != null) ...[
                      r.gapH(18),
                      nextSessionCard,
                    ],
                  ],
                ),
        ),

        if (notesOwedCount > 0) ...[
          r.gapH(12, tablet: 14, desktop: 16),
          _NotesOwedBanner(count: notesOwedCount, r: r),
        ],
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Responsive r;

  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        fixedSize: const Size(48, 48),
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: .12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      icon: Icon(icon, size: 22),
    );
  }
}

class _NotesOwedBanner extends StatelessWidget {
  final int count;
  final Responsive r;

  const _NotesOwedBanner({required this.count, required this.r});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: r.w(14, tablet: 16, desktop: 18),
        vertical: r.h(12, tablet: 13, desktop: 14),
      ),
      decoration: BoxDecoration(
        color: AppColors.warmYellow.withValues(alpha: .18),
        borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: r.w(20),
            height: r.w(20),
            decoration: const BoxDecoration(
              color: AppColors.warmYellow,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '!',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: r.sp(12),
                ),
              ),
            ),
          ),
          r.gapW(11),
          Expanded(
            child: Text(
              count == 1
                  ? '1 past session still needs notes.'
                  : '$count past sessions still need notes.',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: r.sp(12.5, tablet: 13, desktop: 13.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows pending practice logs and opens the existing authorized review queue.
class PendingVerificationSection extends StatelessWidget {
  final AsyncValue<List<VerificationItem>> pending;
  final VoidCallback? onRefresh;

  const PendingVerificationSection({
    super.key,
    required this.pending,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final count = pending.valueOrNull?.length ?? 0;

    if (pending.isLoading) {
      return const LinearProgressIndicator(
        semanticsLabel: 'Loading verification queue',
      );
    }
    if (pending.hasError) {
      return sw.ErrorWidget(
        message: ErrorHandlerService.handle(pending.error!).message,
        onRetry: onRefresh,
      );
    }
    if (count == 0) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Parent task logs to verify',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: r.sp(20, tablet: 22, desktop: 24),
          ),
        ),
        r.gapH(12, tablet: 16, desktop: 20),
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(r.w(15, tablet: 16, desktop: 16)),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: r.borderRadius(16),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(r.w(9)),
                decoration: BoxDecoration(
                  color: AppColors.warmYellow.withValues(alpha: .16),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.fact_check_outlined,
                  color: AppColors.warmYellow,
                  size: r.icon(20),
                ),
              ),
              r.gapW(12),
              Expanded(
                child: Text(
                  count == 1
                      ? '1 parent task log is waiting on your review.'
                      : '$count parent task logs are waiting on your review.',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: r.sp(13.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('Review practice logs'),
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const VerificationQueueScreen(),
              ),
            );
            if (context.mounted) onRefresh?.call();
          },
        ),
      ],
    );
  }
}
