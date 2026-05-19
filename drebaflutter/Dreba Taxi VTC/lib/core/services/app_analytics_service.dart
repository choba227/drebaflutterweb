import 'package:firebase_analytics/firebase_analytics.dart';

/// Service central pour les événements analytics (Firebase Analytics).
/// Permet de suivre les parcours clés sans disperser les appels.
class AppAnalyticsService {
  static final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;

  static FirebaseAnalytics get instance => _analytics;

  /// Connexion / inscription
  static Future<void> logSignUp({String? method}) async {
    await _analytics.logSignUp(signUpMethod: method ?? 'phone');
  }

  static Future<void> logLogin({String? method}) async {
    await _analytics.logLogin(loginMethod: method ?? 'phone');
  }

  /// Réservation créée (client)
  static Future<void> logBookingCreated({
    String? paymentMethod,
    double? value,
  }) async {
    await _analytics.logEvent(
      name: 'booking_created',
      parameters: {
        if (paymentMethod != null) 'payment_method': paymentMethod,
        if (value != null) 'value': value.round(),
      },
    );
  }

  /// Recharge portefeuille initiée
  static Future<void> logRechargeStarted({String? role}) async {
    await _analytics.logEvent(
      name: 'recharge_started',
      parameters: {if (role != null) 'role': role},
    );
  }

  /// Course terminée
  static Future<void> logRideCompleted({String? bookingId}) async {
    await _analytics.logEvent(
      name: 'ride_completed',
      parameters: {if (bookingId != null) 'booking_id': bookingId},
    );
  }

  /// Paiement terminé (client ou chauffeur)
  static Future<void> logPaymentCompleted({
    String? role,
    String? method,
    double? value,
  }) async {
    await _analytics.logEvent(
      name: 'payment_completed',
      parameters: {
        if (role != null) 'role': role,
        if (method != null) 'payment_method': method,
        if (value != null) 'value': value.round(),
      },
    );
  }

  /// Abandon / étape (pour mesurer les abandons)
  static Future<void> logScreenView(String screenName, {String? screenClass}) async {
    await _analytics.logScreenView(
      screenName: screenName,
      screenClass: screenClass ?? screenName,
    );
  }

  /// Définir le type d'utilisateur (client/chauffeur) pour les rapports
  static Future<void> setUserRole(String role) async {
    await _analytics.setUserProperty(name: 'user_role', value: role);
  }
}
