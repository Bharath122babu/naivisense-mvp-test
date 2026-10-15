import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/therapist/widgets/child/assessment_section.dart';
import 'package:naivisense/features/therapist/widgets/child/progress_charts.dart';

/// Progress tab — assessment overview (already redesigned this session)
/// plus session-derived trend charts, matching Parent's Progress tab's
/// role (assessment + trend data grouped together) with Therapist's own
/// content underneath, unchanged. Kept single-column at every breakpoint
/// rather than squeezed into Parent's 2-column split — neither section's
/// internal layout was built for a half-width slot.
class TherapistProgressTab extends StatelessWidget {
  final ChildModel child;
  final AsyncValue<dynamic> assessments;
  final AsyncValue<List<SessionModel>> sessions;

  const TherapistProgressTab({
    super.key,
    required this.child,
    required this.assessments,
    required this.sessions,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AssessmentSection(child: child, assessments: assessments),
        r.gapH(16),
        ProgressChartsSection(child: child, sessions: sessions),
      ],
    );
  }
}
