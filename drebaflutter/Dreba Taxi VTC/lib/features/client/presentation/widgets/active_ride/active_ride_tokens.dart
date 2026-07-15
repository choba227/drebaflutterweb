import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';

/// Tokens UI dédiés à l'écran « Course en cours » (client).
/// Alignés sur la maquette premium, avec repli sur [AppTheme] quand pertinent.
class ActiveRideTokens {
  ActiveRideTokens._();

  /// Jaune Dreba (maquette)
  static const Color drebaYellow = Color(0xFFF4C400);

  /// Rouge annuler / SOS
  static const Color dangerRed = Color(0xFFE53935);

  /// Fond page / sheet
  static const Color scaffoldBg = Color(0xFFFAFAFA);

  /// Texte principal
  static const Color textPrimary = Color(0xFF212121);

  /// Texte secondaire
  static const Color textSecondary = Color(0xFF757575);

  /// Séparateurs / contours
  static const Color line = Color(0xFFEEEEEE);

  /// Fond chips / boutons secondaires
  static const Color chipBg = Color(0xFFF5F5F5);

  /// Sécurité — fond très clair
  static const Color safetyBg = Color(0xFFE8F5E9);

  /// Sécurité — icône / accent
  static const Color safetyGreen = Color(0xFF43A047);

  /// Timeline restante
  static const Color timelineTrack = Color(0xFFE0E0E0);

  /// Itinéraire carte
  static const Color routeLine = Color(0xFF212121);

  static const double sheetRadius = 32;
  static const double cardRadius = 22;
  static const double softRadius = 18;
  static const double fabSize = 48;
  static const double dragWidth = 60;
  static const double dragHeight = 6;

  static const Duration animDuration = Duration(milliseconds: 300);
  static const Curve animCurve = Curves.easeInOut;

  static List<BoxShadow> softShadow({bool upward = false}) => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.08),
          blurRadius: 20,
          offset: Offset(0, upward ? -4 : 4),
          spreadRadius: -2,
        ),
      ];

  /// Jaune brand projet (pour dark / cohérence globale)
  static Color brandYellow(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? AppTheme.darkAccentYellow : drebaYellow;
  }
}
