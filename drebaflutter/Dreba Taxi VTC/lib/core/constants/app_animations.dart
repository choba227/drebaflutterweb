import 'package:flutter/material.dart';

/// Constantes d'animation (skills zero-latence, regles-or) :
/// transitions 200–400 ms, courbes cohérentes, pas de magic numbers.
class AppAnimations {
  AppAnimations._();

  /// Interactions (boutons, feedback) — 200 ms
  static const Duration interaction = Duration(milliseconds: 200);

  /// Transitions d'écran / modales — 400 ms (dialogs, overlays)
  static const Duration transition = Duration(milliseconds: 400);

  /// Navigation (slide écran) — 300 ms, retour 280 ms (perçu fluide, zéro-latence)
  static const Duration navigationForward = Duration(milliseconds: 300);
  static const Duration navigationBack = Duration(milliseconds: 280);

  /// Modales (fade) — 220 ms, retour 180 ms
  static const Duration modalForward = Duration(milliseconds: 220);
  static const Duration modalBack = Duration(milliseconds: 180);

  /// Pulse carte (cercles clignotants) — 1500 ms
  static const Duration pulse = Duration(milliseconds: 1500);

  /// Tracé médiane route (pickup → destination) — 1800 ms
  static const Duration routeDraw = Duration(milliseconds: 1800);

  /// Courbe par défaut (easeInOut)
  static const Curve defaultCurve = Curves.easeInOut;

  /// Courbe sortie (boutons, overlay)
  static const Curve exitCurve = Curves.easeOut;

  /// Animation des marqueurs chauffeurs sur la carte — interpolation fluide
  static const Duration driverMarkerMove = Duration(milliseconds: 600);
  static const double driverMarkerLerpFactor = 0.15; // 0.12–0.2 = fluide sans lag
}
