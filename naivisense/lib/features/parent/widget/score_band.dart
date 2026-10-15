import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';

/// Score-band color for a domain score out of 10, matching the severity
/// scale used elsewhere in the app (see `ChildDetailAppBar`'s severity
/// switch): high score = typical/mint, low score = severe/coral. Shared by
/// [ProgressSection] and the Progress tab so both color scores the same
/// way instead of a fixed color per domain name (the bug the approved
/// redesign calls out — e.g. Communication always rendering reassuring
/// mint regardless of actual score).
///
/// `moderateAmber` isn't a shared AppColors token (the app has no "orange"
/// tier today) so it lives here, scoped to Parent UI, rather than touching
/// the app-wide AppColors used by every other role's screens.
const moderateAmber = Color(0xFFE07C3A);

Color scoreBandColor(int? score) {
  if(score==null)return AppColors.textSecondary;
  if (score >= 8) return AppColors.mintGreen;
  if (score >= 6) return AppColors.warmYellow;
  if (score >= 4) return moderateAmber;
  return AppColors.softCoral;
}

String scoreBandLabel(int score) {
  if (score >= 8) return 'Typical';
  if (score >= 6) return 'Mild';
  if (score >= 4) return 'Moderate';
  return 'Severe';
}
