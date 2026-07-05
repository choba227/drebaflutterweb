import 'package:flutter/foundation.dart' show debugPrint;

import '../providers/session_provider.dart';
import 'firebase_auth_service.dart';
import 'session_service.dart';

/// Déconnexion centralisée : sessions locales puis Firebase.
class SessionLogoutService {
  SessionLogoutService._();

  /// Efface les sessions client/chauffeur puis déconnecte Firebase (Google inclus).
  static Future<void> logout() async {
    await SessionService.clearClientSession();
    await SessionService.clearDriverSession();
    try {
      await FirebaseAuthService().signOut();
    } catch (e) {
      debugPrint('SessionLogoutService.logout signOut: $e');
    }
    notifySessionChanged();
  }
}
