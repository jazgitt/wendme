import 'package:flutter/material.dart';

/// Ported from docs/prototype/wendme-prototype.html `:root` CSS variables.
class AppColors {
  AppColors._();

  static const ink = Color(0xFF0F1B2D);
  static const inkSoft = Color(0xFF1C2C46);
  static const signal = Color(0xFF12B981);
  static const signalDeep = Color(0xFF0E9E6E);
  static const signalTint = Color(0xFFE7F7F0);
  static const paper = Color(0xFFF3F5F8);
  static const white = Color(0xFFFFFFFF);
  static const line = Color(0xFFE6EAF0);
  static const slate = Color(0xFF56677E);
  static const slate2 = Color(0xFF8A99AD);
  static const amber = Color(0xFFF2A93B);

  // Previously re-typed as raw hex literals across 6+ screens — promoted
  // here so the palette can't silently drift between them.
  static const successBorder = Color(0xFFCDEEDE);
  static const mutedSlate = Color(0xFF9FB1C6);
  static const warningTint = Color(0xFFFDF1DD);
  static const warningDeep = Color(0xFFA86A12);
  static const neutralTint = Color(0xFFEEF1F6);
  static const neutralLine = Color(0xFFDDE6F1);
}
