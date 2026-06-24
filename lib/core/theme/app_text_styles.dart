import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Ported from docs/prototype/wendme-prototype.html (Plus Jakarta Sans for
/// prose, JetBrains Mono for numeric/data values).
class AppTextStyles {
  AppTextStyles._();

  static TextStyle get _sans => GoogleFonts.plusJakartaSans();
  static TextStyle get _mono => GoogleFonts.jetBrainsMono();

  static TextStyle h1 = _sans.copyWith(
    fontSize: 27,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.03 * 27,
    height: 1.12,
    color: AppColors.ink,
  );

  static TextStyle h2 = _sans.copyWith(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.02 * 19,
    color: AppColors.ink,
  );

  static TextStyle h3 = _sans.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.01 * 15,
    color: AppColors.ink,
  );

  static TextStyle body = _sans.copyWith(fontSize: 15, color: AppColors.ink);

  static TextStyle muted = _sans.copyWith(
    fontSize: 14.5,
    color: AppColors.slate,
  );

  static TextStyle tiny = _sans.copyWith(fontSize: 12, color: AppColors.slate);

  static TextStyle eyebrow = _mono.copyWith(
    fontSize: 11,
    letterSpacing: 0.16 * 11,
    fontWeight: FontWeight.w700,
    color: AppColors.signalDeep,
  );

  static TextStyle data = _mono.copyWith(
    fontWeight: FontWeight.w500,
    color: AppColors.ink,
  );

  static TextStyle button = _sans.copyWith(
    fontSize: 15.5,
    fontWeight: FontWeight.w700,
  );
}
