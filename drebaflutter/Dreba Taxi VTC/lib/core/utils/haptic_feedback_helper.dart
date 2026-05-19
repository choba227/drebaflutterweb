import 'package:flutter/services.dart';

/// Haptic feedback pour micro-interactions.
/// Utiliser sur les actions principales (boutons, validation, etc.)
class HapticFeedbackHelper {
  /// Léger tap — boutons secondaires, switches
  static void light() {
    HapticFeedback.lightImpact();
  }

  /// Impact medium — boutons CTA, validation
  static void medium() {
    HapticFeedback.mediumImpact();
  }

  /// Impact fort — actions importantes (confirmation, terminer course)
  static void heavy() {
    HapticFeedback.heavyImpact();
  }

  /// Sélection — choix dans une liste, onglets
  static void selection() {
    HapticFeedback.selectionClick();
  }

  /// Succès — recharge validée, course terminée
  static void success() {
    HapticFeedback.mediumImpact();
  }

  /// Erreur — action refusée
  static void error() {
    HapticFeedback.heavyImpact();
  }
}
