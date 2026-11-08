import '../../sessions/session_hub.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/alert.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/review.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/video_item.dart';
import 'package:naivisense/features/parent/screens/session_detail_screen.dart';
import 'package:naivisense/features/parent/widget/empty_hint.dart';
import 'package:naivisense/features/parent/widget/improvement_videos_section.dart';
import 'package:naivisense/features/parent/widget/published_reviews_section.dart';
import 'package:naivisense/features/parent/widget/section_header.dart';
import 'package:naivisense/shared/widgets/app_card.dart';

/// Bounded recent-session preview with an explicit paged full-history route.
class ChildDetailHistoryTab extends StatelessWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<List<AlertModel>> alerts;
  final AsyncValue<List<VideoItemModel>> videos;
  final AsyncValue<List<ReviewModel>> reviews;

  const ChildDetailHistoryTab({
    super.key,
    required this.child,
    required this.sessions,
    required this.alerts,
    required this.videos,
    required this.reviews,
  });

  String get childId => child.id;

  /// Resolves a session's therapist name against the child's already-loaded
  /// therapist assignments — no new API call, matching by therapist id
  /// since a child can have more than one assigned therapist.
  String? _therapistNameFor(String therapistId) {
    for (final t in child.therapists) {
      if (t.therapistId == therapistId) return t.therapistName;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final pastSessions =
        sessions.valueOrNull
            ?.where(
              (s) =>
                  s.scheduledAt.isBefore(DateTime.now()) ||
                  s.status == 'cancelled',
            )
            .toList()
          ?..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));

    final allAlerts = [...alerts.valueOrNull ?? const <AlertModel>[]]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final pastSessionsBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Recent past sessions', icon: Icons.history),

        TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SessionHub(childId: childId, initialTab: 3),
            ),
          ),
          child: const Text('Browse all sessions'),
        ),
        r.gapH(16),

        if (sessions.isLoading)
          const Center(child: CircularProgressIndicator())
        else if (sessions.hasError)
          const EmptyHint(
            message:
                'Unable to load session history. Use Refresh child records to retry.',
            icon: Icons.error_outline,
          )
        else if (pastSessions == null || pastSessions.isEmpty)
          const EmptyHint(message: 'No past sessions yet')
        else
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < pastSessions.length; i++) ...[
                  if (i > 0) Divider(height: r.h(24)),
                  _PastSessionRow(
                    session: pastSessions[i],
                    therapistName: _therapistNameFor(
                      pastSessions[i].therapistId,
                    ),
                    r: r,
                  ),
                ],
              ],
            ),
          ),
      ],
    );

    final alertsBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Your alerts',
          icon: Icons.notifications_outlined,
        ),

        r.gapH(16),

        if (alerts.isLoading)
          const Center(child: CircularProgressIndicator())
        else if (alerts.hasError)
          const EmptyHint(
            message:
                'Unable to load alerts. Use Refresh child records to retry.',
            icon: Icons.error_outline,
          )
        else if (allAlerts.isEmpty)
          const EmptyHint(message: 'No alerts raised yet')
        else
          Column(
            children: [
              for (final alert in allAlerts)
                Padding(
                  padding: EdgeInsets.only(bottom: r.h(10)),
                  child: _AlertHistoryRow(alert: alert),
                ),
            ],
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Mobile keeps the already-approved single stacked column; tablet/
        // desktop split into two columns (sessions | alerts) per the
        // approved design's Child Detail dashboard — same widgets, same
        // data, same pattern already used by the Today tab's split.
        if (r.isMobile) ...[
          pastSessionsBlock,
          r.gapH(24),
          alertsBlock,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: pastSessionsBlock),
              r.gapW(24, tablet: 28, desktop: 32),
              Expanded(flex: 2, child: alertsBlock),
            ],
          ),

        r.gapH(24),

        PublishedReviewsSection(reviews: reviews),

        r.gapH(24),

        ImprovementVideosSection(childId: childId, videos: videos),
      ],
    );
  }
}

class _PastSessionRow extends StatelessWidget {
  final SessionModel session;
  final String? therapistName;
  final Responsive r;

  const _PastSessionRow({
    required this.session,
    required this.therapistName,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: r.borderRadius(10),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SessionDetailScreen(
              session: session,
              therapistName: therapistName,
            ),
          ),
        );
      },
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: r.h(4)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${AppDateUtils.formatDate(session.scheduledAt)} · ${session.typeLabel}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: r.sp(13.5, tablet: 14, desktop: 15),
                    ),
                  ),

                  r.gapH(4),

                  Text(
                    'Tap to view full session details',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                    ),
                  ),
                ],
              ),
            ),

            r.gapW(10),

            Text(session.status.replaceAll('_', ' ')),

            r.gapW(4),

            Icon(
              Icons.chevron_right,
              color: AppColors.textSecondary,
              size: r.icon(20),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertHistoryRow extends StatelessWidget {
  final AlertModel alert;

  const _AlertHistoryRow({required this.alert});

  (Color, IconData, String) get _statusVisuals => switch (alert.status) {
    'resolved' => (AppColors.mintGreen, Icons.check_circle, 'Resolved'),
    'seen' => (AppColors.warmYellow, Icons.visibility, 'Seen'),
    _ => (AppColors.softCoral, Icons.priority_high, 'Open'),
  };

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final (color, icon, statusLabel) = _statusVisuals;

    return Container(
      padding: r.allPadding(12, tablet: 13, desktop: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: r.borderRadius(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: r.w(18),
            height: r.w(18),
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Icon(icon, color: Colors.white, size: r.icon(12)),
          ),

          r.gapW(11),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.typeLabel,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: color,
                    fontSize: r.sp(13),
                  ),
                ),
                r.gapH(2),
                Text(
                  '${AppDateUtils.formatDate(alert.createdAt)} · $statusLabel'
                  '${alert.resolutionNote != null ? ' — ${alert.resolutionNote}' : ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: r.sp(11.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
