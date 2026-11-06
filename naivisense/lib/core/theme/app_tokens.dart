import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Standard spacing scale based on an 8pt / 4pt clinical layout grid.
abstract final class AppSpacing {
  /// 2.0px - Micro spacing for fine alignment
  static const double xxxs = 2.0;

  /// 4.0px - Tightest gap (e.g. icon-to-badge, item internal padding)
  static const double xxs = 4.0;

  /// 8.0px - Compact spacing between related inline elements
  static const double xs = 8.0;

  /// 12.0px - Spacing between adjacent form controls or card items
  static const double sm = 12.0;

  /// 16.0px - Standard mobile gutter and default card internal padding
  static const double md = 16.0;

  /// 20.0px - Section internal spacing
  static const double lg = 20.0;

  /// 24.0px - Distinct section gaps and tablet horizontal padding
  static const double xl = 24.0;

  /// 32.0px - Major group separation
  static const double xxl = 32.0;

  /// 40.0px - Hero and header top/bottom gutters
  static const double xxxl = 40.0;
}

/// Standardized border radius tokens for clinical UI surfaces.
abstract final class AppRadius {
  /// 4.0px - Micro radius (checkboxes, progress bars)
  static const double xs = 4.0;

  /// 8.0px - Small radius (chips, status pills, tags, dropdown menus)
  static const double sm = 8.0;

  /// 12.0px - Medium radius (buttons, text inputs, search bars, modals)
  static const double md = 12.0;

  /// 16.0px - Large radius (standard content cards, clinical cards)
  static const double lg = 16.0;

  /// 20.0px - Extra-large radius (sheet headers, hero containers)
  static const double xl = 20.0;

  /// 999.0px - Fully rounded (circular avatars, circular action buttons)
  static const double full = 999.0;

  static const BorderRadius borderXs = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius borderSm = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius borderMd = BorderRadius.all(Radius.circular(md));
  static const BorderRadius borderLg = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius borderXl = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius borderFull = BorderRadius.all(Radius.circular(full));
}

/// Standard icon sizing tokens ensuring touch accessibility.
abstract final class AppIconSize {
  /// 16.0px - Inline indicator or trailing chevron
  static const double sm = 16.0;

  /// 20.0px - Standard button icon or list tile leading icon
  static const double md = 20.0;

  /// 24.0px - AppBar action icons, primary feature icons
  static const double lg = 24.0;

  /// 32.0px - Section hero icons
  static const double xl = 32.0;

  /// 40.0px - Empty and error state illustration icons
  static const double xxl = 40.0;
}

/// Subtle, restrained clinical shadows. Avoids excessive elevation.
abstract final class AppShadows {
  /// Barely perceptible elevation for flat cards on #F8FAFC
  static const List<BoxShadow> subtle = [
    BoxShadow(
      color: Color(0x080F172A),
      blurRadius: 4,
      offset: Offset(0, 1),
    ),
  ];

  /// Standard card shadow
  static const List<BoxShadow> card = [
    BoxShadow(
      color: Color(0x0C0F172A),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  /// Elevated surfaces (dialogs, dropdown menus, toast alerts)
  static const List<BoxShadow> elevated = [
    BoxShadow(
      color: Color(0x140F172A),
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
  ];
}

/// Consistent border definitions
abstract final class AppBorders {
  static const BorderSide subtle = BorderSide(
    color: AppColors.divider,
    width: 1.0,
  );

  static const BorderSide control = BorderSide(
    color: AppColors.controlBorder,
    width: 1.0,
  );

  static const BorderSide focused = BorderSide(
    color: AppColors.primaryBlue,
    width: 2.0,
  );

  static const BorderSide error = BorderSide(
    color: AppColors.error,
    width: 1.5,
  );
}

/// Motion and transition durations aligned with Phase 10 guidelines.
abstract final class AppDuration {
  /// 150ms - Fast micro-interactions (hover, press, icon flips)
  static const Duration fast = Duration(milliseconds: 150);

  /// 220ms - Standard UI transitions (sheets, tab shifts, accordion toggle)
  static const Duration standard = Duration(milliseconds: 220);

  /// 300ms - Page transitions and modal presentations
  static const Duration deliberate = Duration(milliseconds: 300);
}
