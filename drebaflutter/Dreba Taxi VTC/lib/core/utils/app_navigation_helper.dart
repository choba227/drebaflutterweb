import 'package:go_router/go_router.dart';

/// Navigation cohérente — évite les `pop()` orphelins après un `go()` dans le funnel course.
class AppNavigationHelper {
  AppNavigationHelper._();

  static void exitToClientDashboard(GoRouter router, {int tab = 0}) {
    router.go('/client-dashboard?tab=$tab');
  }

  static void exitToDriverDashboard(GoRouter router, {int tab = 0}) {
    router.go('/driver-dashboard?tab=$tab');
  }

  static void exitToWelcomeChoice(GoRouter router) {
    router.go('/welcome-choice');
  }

  /// Retour auth : pop si possible, sinon welcome-choice.
  static void backFromAuthScreen(GoRouter router) {
    if (router.canPop()) {
      router.pop();
    } else {
      exitToWelcomeChoice(router);
    }
  }
}
