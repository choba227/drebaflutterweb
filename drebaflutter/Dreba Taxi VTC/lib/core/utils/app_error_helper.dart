import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../services/error_reporting_service.dart';

/// Messages d'erreur utilisateur centralisés (réseau, serveur, paiement).
/// Messages explicites, sans afficher "Exception: …", avec option support / réessayer.
class AppErrorHelper {
  AppErrorHelper._();

  /// Message générique : texte lisible, un seul bouton Réessayer ou Support.
  static void showError(
    BuildContext context, {
    required String message,
    VoidCallback? onRetry,
    bool showContactSupport = true,
  }) {
    if (!context.mounted) return;
    final hasRetry = onRetry != null;

    // Feedback automatique des malfonctionnements visibles par l'utilisateur.
    try {
      final route = GoRouterState.of(context).uri.toString();
      ErrorReportingService.reportFeatureIssue(
        feature: route.isEmpty ? 'unknown_route' : route,
        message: message,
        severity: hasRetry ? 'medium' : 'high',
        source: 'ui_error_snackbar',
      );
    } catch (_) {}

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(showContactSupport && !hasRetry
            ? '$message Contactez le support si le problème persiste.'
            : message),
        backgroundColor: AppTheme.errorRed,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: hasRetry ? 'Réessayer' : (showContactSupport ? 'Support' : 'OK'),
          textColor: Colors.white,
          onPressed: () {
            if (hasRetry) {
              onRetry();
            } else if (showContactSupport && context.mounted) {
              context.push('/contact');
            }
          },
        ),
      ),
    );
  }

  /// À utiliser dans les catch : transforme Exception en message utilisateur.
  static String userMessageFromException(Object e, [String fallback = 'Une erreur est survenue.']) {
    final str = e.toString()
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .replaceFirst(RegExp(r'^Error:\s*'), '')
        .trim();
    if (str.isEmpty) return fallback;
    if (str == 'Exception' || str == 'Error') return fallback;
    if (str.length > 120) return '${str.substring(0, 117)}...';
    return str;
  }

  static void showNetworkError(BuildContext context, {VoidCallback? onRetry}) {
    if (!context.mounted) return;
    showError(
      context,
      message: 'Pas de connexion. Vérifiez votre réseau et réessayez.',
      onRetry: onRetry,
      showContactSupport: true,
    );
  }

  static void showServerError(BuildContext context, [String? detail]) {
    if (!context.mounted) return;
    showError(
      context,
      message: detail != null && detail.isNotEmpty
          ? 'Erreur serveur : $detail'
          : 'Erreur serveur. Réessayez plus tard.',
      showContactSupport: true,
    );
  }

  static void showPaymentError(BuildContext context, [String? message]) {
    if (!context.mounted) return;
    showError(
      context,
      message: message ?? 'Erreur de paiement. Réessayez ou contactez le support.',
      showContactSupport: true,
    );
  }
}
