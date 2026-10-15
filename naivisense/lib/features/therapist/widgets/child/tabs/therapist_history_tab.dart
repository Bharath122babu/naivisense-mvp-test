import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/review.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/video_item.dart';
import 'package:naivisense/features/therapist/widgets/child/reviews_section.dart';
import 'package:naivisense/features/therapist/widgets/child/session_history_section.dart';
import 'package:naivisense/features/therapist/widgets/child/videos_section.dart';

/// History tab — matches Parent's History tab role (past sessions +
/// supporting record content). `SessionHistorySection` already has its
/// own mobile-accordion / tablet-desktop split-view responsive behavior
/// and is left completely unchanged — not wrapped in an outer 2-column
/// split, which would duplicate work it already does itself.
class TherapistHistoryTab extends StatelessWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<List<ReviewModel>> reviews;
  final AsyncValue<List<VideoItemModel>> videos;

  const TherapistHistoryTab({
    super.key,
    required this.child,
    required this.sessions,
    required this.reviews,
    required this.videos,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SessionHistorySection(child: child, sessions: sessions),
        r.gapH(16),
        ReviewsSection(reviews: reviews),
        r.gapH(16),
        VideosSection(videos: videos),
      ],
    );
  }
}
