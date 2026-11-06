import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Action colors support readable white labels and text on light surfaces.
  static const Color primaryBlue = Color(0xFF2869B2);
  static const Color mintGreen = Color(0xFF16805D);
  static const Color warmYellow = Color(0xFFFFD56B);
  static const Color softCoral = Color(0xFFB83F45);

  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color card = Color(0xFFF4F6F9);
  static const Color textPrimary = Color(0xFF1F2937);
  static const Color textSecondary = Color(0xFF526176);
  static const Color divider = Color(0xFFE5E7EB);
  static const Color controlBorder = Color(0xFF8792A2);

  static const Color success = mintGreen;
  static const Color warning = Color(0xFF94620A);
  static const Color error = softCoral;
  static const Color destructive = softCoral;

  // Subtle tonal variants for status badges, highlights, and clinical cards
  static const Color primarySubtle = Color(0xFFEEF4FB);
  static const Color primaryBorder = Color(0xFFA5C4E8);
  static const Color mintSubtle = Color(0xFFE8F5E9);
  static const Color mintBorder = Color(0xFF81C784);
  static const Color surfaceSubtle = Color(0xFFF1F5F9);
  static const Color warningSubtle = Color(0xFFFEF3C7);
  static const Color errorSubtle = Color(0xFFFDF2F2);

  static const LinearGradient therapistGradient = LinearGradient(
    colors: [Color(0xFF2D70B9), Color(0xFF245A99)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient parentGradient = LinearGradient(
    colors: [Color(0xFF20815F), Color(0xFF15674C)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient centerHeadGradient = LinearGradient(
    colors: [Color(0xFF9B59B6), Color(0xFF6C3483)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
