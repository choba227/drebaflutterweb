import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Politique navigation Dreba (GoRouter) :
///
/// | Contexte | Méthode | Exemple |
/// |----------|---------|---------|
/// | Entrée auth depuis choix profil | `push` | welcome-choice → login |
/// | Retour auth | `backFromAuthScreen` | pop ou welcome-choice |
/// | Après login réussi | `go` | → dashboard (pile effacée) |
/// | Modale / sous-écran | `push` / `pop` | recharge, profil, settings |
/// | Funnel course (post-publish) | `go` + bookingId | driver-selection/:id |
/// | Quitter course / attente | `exitTo*Dashboard` | jamais `pop` seul |
/// | Déconnexion | `logout` | → welcome-choice |
/// | Session requise sur écran protégé | `open*Login` | `push` (pas `go`) |
class AppNavigationHelper {
  AppNavigationHelper._();

  static GoRouter _routerOf(BuildContext context) => GoRouter.of(context);

  static void exitToClientDashboard(BuildContext context, {int tab = 0}) {
    final reset = DateTime.now().millisecondsSinceEpoch;
    _routerOf(context).go('/client-dashboard?tab=$tab&reset=$reset');
  }

  static void exitToDriverDashboard(BuildContext context, {int tab = 0}) {
    _routerOf(context).go('/driver-dashboard?tab=$tab');
  }

  static void exitToWelcomeChoice(BuildContext context) {
    _routerOf(context).go('/welcome-choice');
  }

  /// Déconnexion : choix profil (sans repasser par le splash).
  static void logout(BuildContext context) {
    _routerOf(context).go('/welcome-choice');
  }

  /// Ouvre le login client en préservant la pile (retour possible).
  static void openClientLogin(BuildContext context) {
    _routerOf(context).push('/client-login');
  }

  /// Ouvre le login chauffeur en préservant la pile.
  static void openDriverLogin(BuildContext context) {
    _routerOf(context).push('/driver-login');
  }

  /// Retour auth : pop si possible, sinon welcome-choice.
  static void backFromAuthScreen(BuildContext context) {
    final router = _routerOf(context);
    if (router.canPop()) {
      router.pop();
    } else {
      exitToWelcomeChoice(context);
    }
  }

  // — Compatibilité appels existants avec GoRouter explicite —

  static void exitToClientDashboardFrom(GoRouter router, {int tab = 0}) {
    final reset = DateTime.now().millisecondsSinceEpoch;
    router.go('/client-dashboard?tab=$tab&reset=$reset');
  }

  static void exitToDriverDashboardFrom(GoRouter router, {int tab = 0}) {
    router.go('/driver-dashboard?tab=$tab');
  }

  static void backFromAuthScreenRouter(GoRouter router) {
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/welcome-choice');
    }
  }
}
