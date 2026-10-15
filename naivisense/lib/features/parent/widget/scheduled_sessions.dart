import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/scheduled_session_model.dart';
import 'package:naivisense/features/parent/widget/section_header.dart';
import 'package:naivisense/shared/widgets/app_card.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;

class ScheduledSessions extends StatelessWidget {
  final AsyncValue<List<ScheduledSessionModel>> scheduledSession;

  const ScheduledSessions({super.key, required this.scheduledSession});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: "Scheduled Sessions",
          icon: Icons.calendar_month_outlined,
        ),
        r.gapH(12, tablet: 16, desktop: 20),

        scheduledSession.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: CircularProgressIndicator(),
            ),
          ),

          error: (_, __) => const sw.EmptyWidget(
            message: "Unable to load scheduled sessions",
            icon: Icons.error_outline,
          ),

          data: (sessions) {
            if (sessions.isEmpty) {
              return const sw.EmptyWidget(
                message: "No recurring schedule set",
                icon: Icons.calendar_month_outlined,
              );
            }

            return Column(
              children: List.generate(
                sessions.length,
                (index) => Padding(
                  padding: EdgeInsets.only(
                    bottom: index == sessions.length - 1 ? 0 : r.h(12),
                  ),
                  child: _ScheduleCard(session: sessions[index]),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  final ScheduledSessionModel session;

  const _ScheduleCard({required this.session});

  static const List<String> _weekDays = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];

  String get daysLabel {
    return session.days
        .map((e) => (e >= 0 && e < 7) ? _weekDays[e] : e.toString())
        .join(', ');
  }

  String get timeLabel => '${session.fromTime} - ${session.toTime}';

  String? get modeLabel => switch (session.enrollmentMode) {
    'online' => 'Online',
    'offline' => 'Offline',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return AppCard(
      padding: EdgeInsets.symmetric(
        horizontal: r.w(16, tablet: 18, desktop: 20),
        vertical: r.h(16, tablet: 18, desktop: 20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 4,
            height: r.h(58, tablet: 62, desktop: 64),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue,
              borderRadius: BorderRadius.circular(20),
            ),
          ),

          r.gapW(18),

          // Title above a full-width chip Wrap at every breakpoint (not a
          // title/chips horizontal split on tablet/desktop) — splitting a
          // Row between an Expanded title and a chips Wrap means the Wrap
          // only ever gets a fraction of the card's width, so a
          // realistic-length therapy type plus three chips (time, days,
          // mode) could overflow that fraction even though the same chips
          // fit comfortably at the card's full width. Stacking removes the
          // competition for horizontal space entirely, still "uses the
          // available column width" (the Wrap spans it and wraps its own
          // chips onto more lines only if it genuinely needs to), and mobile
          // was already exactly this shape.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.therapyType,
                  style: TextStyle(
                    fontSize: r.sp(17, tablet: 18, desktop: 18),
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),

                r.gapH(12),

                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ScheduleInfoChip(
                      icon: Icons.schedule_outlined,
                      text: timeLabel,
                    ),
                    _ScheduleInfoChip(
                      icon: Icons.calendar_today_outlined,
                      text: daysLabel,
                    ),
                    if (modeLabel != null)
                      _ScheduleInfoChip(
                        icon: session.enrollmentMode == 'online'
                            ? Icons.videocam_outlined
                            : Icons.location_on_outlined,
                        text: modeLabel!,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleInfoChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _ScheduleInfoChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(12), vertical: r.h(7)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: r.icon(14), color: AppColors.primaryBlue),
          r.gapW(6),
          Text(
            text,
            style: TextStyle(
              fontSize: r.sp(12),
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
