import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/parent/providers/attendance_provider.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';
import 'package:url_launcher/url_launcher.dart';

class SessionCard extends ConsumerStatefulWidget {
  final ChildModel child;
  final SessionModel session;
  final bool showAttendanceButton;
  final bool showMeetingButton;

  /// Resolved separately by the caller (no new API call — matched against
  /// the child's already-loaded therapist assignments), shown when known.
  final String? therapistName;

  const SessionCard({
    super.key,
    required this.child,
    required this.session,
    this.showAttendanceButton = true,
    this.showMeetingButton = true,
    this.therapistName,
  });

  @override
  ConsumerState<SessionCard> createState() => _SessionCardState();
}

class _SessionCardState extends ConsumerState<SessionCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();

    // Refresh every 30 seconds so attendance button
    // automatically becomes enabled after session ends.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _hasMeeting =>
      widget.session.meetingLink != null &&
      widget.session.meetingLink!.trim().isNotEmpty;

  Future<void> _openMeeting(BuildContext context) async {
    if (!_hasMeeting) return;

    try {
      final uri = Uri.parse(widget.session.meetingLink!);

      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (context.mounted) {
          AppToast.showError(context, 'Unable to open Google Meet');
        }
      }
    } catch (_) {
      if (context.mounted) AppToast.showError(context, 'Invalid meeting link');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final attendanceState = ref.watch(attendanceProvider);

    final session = widget.session;
    final child = widget.child;

    final isLoading = attendanceState.isLoading(session.id);

    return Container(
      // Compact "appointment card" padding — vertical is trimmed harder
      // than horizontal, since the goal is less empty height, not a
      // narrower card.
      padding: r.symmetricPadding(
        horizontal: 14,
        horizontalTablet: 16,
        horizontalDesktop: 18,
        vertical: 10,
        verticalTablet: 11,
        verticalDesktop: 12,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(r.w(8)),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withValues(alpha: .12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.event,
              color: AppColors.primaryBlue,
              size: r.icon(20),
            ),
          ),

          r.gapW(14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        session.typeLabel,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: r.sp(16, tablet: 17, desktop: 18),
                        ),
                      ),
                    ),
                    r.gapW(8),
                    _StatusPill(status: session.status, r: r),
                  ],
                ),

                if (widget.therapistName != null &&
                    widget.therapistName!.trim().isNotEmpty) ...[
                  r.gapH(4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.person_outline,
                        size: r.icon(14),
                        color: AppColors.textSecondary,
                      ),
                      r.gapW(6),
                      // Therapist name is never truncated — a long name
                      // wraps to a second line instead of being clipped.
                      Expanded(
                        child: Text(
                          widget.therapistName!,
                          style: TextStyle(
                            fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                r.gapH(6),

                Wrap(
                  spacing: r.w(8),
                  runSpacing: r.h(6),
                  children: [
                    _InfoChip(
                      icon: Icons.calendar_today_outlined,
                      text: AppDateUtils.formatDate(session.scheduledAt),
                    ),

                    _InfoChip(
                      icon: Icons.access_time_outlined,
                      text: AppDateUtils.formatTime(session.scheduledAt),
                    ),

                    _InfoChip(
                      icon: Icons.timelapse_outlined,
                      text: "${session.durationMin} min",
                    ),

                    _InfoChip(
                      icon: session.mode == 'online'
                          ? Icons.videocam_outlined
                          : Icons.location_on_outlined,
                      text: session.mode == 'online' ? 'Online' : 'Offline',
                    ),

                    if (session.calendarSyncMessage != null)
                      _InfoChip(
                        icon: Icons.sync,
                        text: session.calendarSyncMessage!,
                      ),
                    if (widget.showMeetingButton && _hasMeeting)
                      InkWell(
                        onTap: () => _openMeeting(context),
                        borderRadius: BorderRadius.circular(30),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: r.w(9),
                            vertical: r.h(4),
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(
                              color: Colors.green.withValues(alpha: .30),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const FaIcon(
                                FontAwesomeIcons.google,
                                color: Colors.green,
                                size: 14,
                              ),
                              r.gapW(6),
                              Text(
                                "Google Meet",
                                style: TextStyle(
                                  fontSize: r.sp(12),
                                  fontWeight: FontWeight.w600,
                                  color: Colors.green.shade700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                if (widget.showAttendanceButton &&
                    session.hasPendingAttendance) ...[
                  r.gapH(8),

                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: Size(
                          double.infinity,
                          r.h(40, tablet: 42, desktop: 44),
                        ),
                      ),
                      onPressed: (isLoading || !session.canMarkAttendanceNow)
                          ? null
                          : () async {
                              final ok = await ref
                                  .read(attendanceProvider.notifier)
                                  .markAttendance(
                                    child.id,
                                    session.id,
                                    mode: session.mode,
                                  );

                              if (!context.mounted) return;

                              if (ok) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      "Attendance marked successfully.",
                                    ),
                                  ),
                                );

                                ref.invalidate(
                                  parentUpcomingSessionsProvider(child.id),
                                );

                                ref.invalidate(
                                  parentPendingAttendanceProvider(child.id),
                                );

                                ref.invalidate(
                                  parentSessionsProvider(child.id),
                                );
                              } else {
                                final error = ref
                                    .read(attendanceProvider)
                                    .error;

                                AppToast.showError(
                                  context,
                                  error ?? 'Failed to mark attendance.',
                                );
                              }
                            },
                      icon: isLoading
                          ? SizedBox(
                              width: r.icon(18),
                              height: r.icon(18),
                              child: const CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.how_to_reg),
                      label: Text(
                        isLoading
                            ? "Marking Attendance..."
                            : session.canMarkAttendanceNow
                            ? "Mark Attendance"
                            : "Attendance Not Available",
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String status;
  final Responsive r;

  const _StatusPill({required this.status, required this.r});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'completed' => ('Completed', AppColors.mintGreen),
      'cancelled' => ('Cancelled', AppColors.softCoral),
      _ => ('Scheduled', AppColors.primaryBlue),
    };

    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(9), vertical: r.h(4)),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: r.sp(10.5, tablet: 11, desktop: 11.5),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(9), vertical: r.h(4)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: r.icon(14), color: AppColors.primaryBlue),
          r.gapW(6),
          Text(text, style: TextStyle(fontSize: r.sp(12))),
        ],
      ),
    );
  }
}
