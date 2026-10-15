import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/theme/app_colors.dart';

/// Restyled to match `TherapistHomeHeader`/`ParentHomeHeader`'s own
/// greeting shape (date line + personalized "Hi {FirstName}" + tagline)
/// instead of a generic "Center Dashboard" title — same
/// `AppDateUtils.formatFullDate` call those two headers already use, not a
/// new date pattern. Identity (name/logout/etc.) stays exactly where it
/// already is — the screen's own AppBar/drawer — this header adds
/// context, it doesn't duplicate navigation.
///
/// The date/greeting/tagline card is identical at every breakpoint —
/// mobile no longer swaps it for a shorter greeting + boxed
/// Payments/Verifications-pending stat cards; those actionable counts are
/// already one tap away via the mobile drawer/management tabs, and this
/// card now reads the same everywhere instead of looking unfinished on
/// small screens. `children`/`therapists`/`parents`/`paymentsSummary`/
/// `pendingVerifications` are kept as constructor params only because
/// `CenterHeadHomeScreen` still passes them; none are read here anymore
/// (approved design: just the date/greeting/tagline card, no stat row at
/// any breakpoint).
class GradientHeader extends StatelessWidget {
  final String name;
  final AsyncValue<List<ChildModel>> children;
  final AsyncValue<List<TherapistOverview>> therapists;
  final AsyncValue<List<UserModel>> parents;
  final AsyncValue<Map<String, dynamic>> paymentsSummary;
  final AsyncValue<List<VerificationItem>> pendingVerifications;

  const GradientHeader({
    super.key,
    required this.name,
    required this.children,
    required this.therapists,
    required this.parents,
    required this.paymentsSummary,
    required this.pendingVerifications,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final firstName = name.trim().isEmpty
        ? 'there'
        : name.trim().split(' ').first;

    final dateLine = Text(
      AppDateUtils.formatFullDate(DateTime.now()),
      style: TextStyle(
        color: Colors.white70,
        fontWeight: FontWeight.w500,
        fontSize: r.sp(13, tablet: 14, desktop: 15),
      ),
    );

    final greeting = Text(
      'Hi $firstName',
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        color: Colors.white,
        fontWeight: FontWeight.bold,
        fontSize: r.sp(24, tablet: 28, desktop: 32),
      ),
    );

    final tagline = Text(
      "Here's what's happening at your centre today.",
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Colors.white70,
        fontSize: r.sp(14, tablet: 15, desktop: 16),
      ),
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(r.w(20, tablet: 24, desktop: 28)),
      decoration: BoxDecoration(
        gradient: AppColors.centerHeadGradient,
        borderRadius: BorderRadius.circular(
          r.radius(16, tablet: 18, desktop: 20),
        ),
      ),
      // Same date/greeting/tagline column at every breakpoint — no stat
      // row here at any width (approved design).
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          dateLine,
          r.gapH(5),
          greeting,
          r.gapH(4, tablet: 6, desktop: 8),
          tagline,
        ],
      ),
    );
  }
}
