import 'package:flutter/material.dart';

/// Clinical Color Palette aligned with the NaiviSense Landing Page standard.
/// Supports both Warm Clinical Ivory (#FAF8F4) and Deep Slate Navy (#080F1E).
class AppColors {
  AppColors._();

  // Core Light Mode Canvas (Landing Page standard)
  static const Color ivoryCanvas = Color(0xFFFAF8F4);
  static const Color elevatedSurface = Color(0xFFFFFFFF);
  static const Color elevatedCardAlt = Color(0xFFF3EFEA);
  static const Color primaryInk = Color(0xFF201D19);
  static const Color mutedClinicalSlate = Color(0xFF63605C);
  static const Color borderSubtle = Color(0x12000000);
  static const Color cardBorder = Color(0xFFE5E1D8);

  // Semantic Domain Accents
  // Emerald (Registration & Baselines)
  static const Color emerald = Color(0xFF085041);
  static const Color emeraldLight = Color(0xFF5DCAA5);
  static const Color emeraldSubtle = Color(0x14085041);

  // Indigo (AI Clinical Intelligence & EHR)
  static const Color indigo = Color(0xFF3C3489);
  static const Color indigoLight = Color(0xFFAFA9EC);
  static const Color indigoSubtle = Color(0x143C3489);

  // Ocean Blue (Session Documentation & Notes)
  static const Color oceanBlue = Color(0xFF0C447C);
  static const Color oceanBlueLight = Color(0xFF85B7EB);
  static const Color oceanBlueSubtle = Color(0x140C447C);

  // Warm Amber ("Sangat Layer" Caregiver Home Environment)
  static const Color warmAmber = Color(0xFF633806);
  static const Color warmAmberLight = Color(0xFFEF9F27);
  static const Color warmAmberSubtle = Color(0x14633806);

  // Core Canvas Aliases (Backward-compatible with existing clinical views)
  static const Color background = ivoryCanvas;
  static const Color surface = elevatedSurface;
  static const Color card = elevatedSurface;
  static const Color textPrimary = primaryInk;
  static const Color textSecondary = mutedClinicalSlate;
  static const Color divider = borderSubtle;
  static const Color controlBorder = cardBorder;

  // Domain Mappings
  static const Color primaryBlue = oceanBlue;
  static const Color mintGreen = emerald;
  static const Color warmYellow = warmAmberLight;
  static const Color softCoral = Color(0xFFCD4545);

  static const Color success = emerald;
  static const Color warning = warmAmberLight;
  static const Color error = softCoral;
  static const Color destructive = softCoral;

  // Subtle tonal variants for status badges and cards
  static const Color primarySubtle = oceanBlueSubtle;
  static const Color primaryBorder = oceanBlueLight;
  static const Color mintSubtle = emeraldSubtle;
  static const Color mintBorder = emeraldLight;
  static const Color surfaceSubtle = elevatedCardAlt;
  static const Color warningSubtle = warmAmberSubtle;
  static const Color errorSubtle = Color(0x14CD4545);

  // Dark Mode Palette
  static const Color darkCanvas = Color(0xFF080F1E);
  static const Color darkSurface = Color(0xFF0F172A);
  static const Color darkCard = Color(0x0FFFFFFF);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkBorder = Color(0x14FFFFFF);

  static const LinearGradient therapistGradient = LinearGradient(
    colors: [indigo, oceanBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient parentGradient = LinearGradient(
    colors: [emerald, oceanBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient centerHeadGradient = LinearGradient(
    colors: [indigo, Color(0xFF2B2566)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
