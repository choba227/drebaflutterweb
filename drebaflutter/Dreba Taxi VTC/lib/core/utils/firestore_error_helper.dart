import 'package:cloud_firestore/cloud_firestore.dart';

/// Messages utilisateur pour les erreurs Firestore (web et mobile).
class FirestoreErrorHelper {
  FirestoreErrorHelper._();

  static String userFriendlyMessage(Object error) {
    if (error is FirebaseException) {
      return _fromFirebaseException(error);
    }

    final raw = error.toString();
    final lowerRaw = raw.toLowerCase();
    if (lowerRaw.contains('converted future') ||
        lowerRaw.contains('err_name_not_resolved') ||
        lowerRaw.contains('name_not_resolved') ||
        lowerRaw.contains('dart exception thrown from converted future') ||
        lowerRaw.contains("use the properties 'error'")) {
      return 'Connexion au serveur impossible. Vérifiez votre internet et réessayez.';
    }
    if (raw.contains('minified:') ||
        raw.contains('invalid-argument') ||
        raw.contains('Could not convert') ||
        raw.contains('Unsupported field value')) {
      return 'Impossible d\'enregistrer la réservation. Réessayez dans quelques instants.';
    }

    final cleaned = raw
        .replaceAll('Exception: ', '')
        .replaceAll('FirebaseException: ', '')
        .trim();
    if (cleaned.isEmpty) {
      return 'Impossible d\'enregistrer la réservation. Réessayez.';
    }

    final lower = cleaned.toLowerCase();
    if (lower.contains('unavailable') ||
        lower.contains('network') ||
        lower.contains('timeout') ||
        lower.contains('failed host lookup')) {
      return 'Connexion au serveur impossible. Vérifiez votre internet et réessayez.';
    }
    if (lower.contains('permission-denied') || lower.contains('permission denied')) {
      return 'Accès refusé. Reconnectez-vous puis réessayez.';
    }
    if (lower.contains('firebase') ||
        lower.contains('platformexception') ||
        lower.contains('assertion') ||
        cleaned.length > 120) {
      return 'Impossible d\'enregistrer la réservation. Réessayez dans quelques instants.';
    }

    return cleaned;
  }

  static String _fromFirebaseException(FirebaseException e) {
    switch (e.code) {
      case 'unavailable':
      case 'deadline-exceeded':
      case 'aborted':
      case 'cancelled':
        return 'Connexion au serveur impossible. Vérifiez votre internet et réessayez.';
      case 'permission-denied':
        return 'Accès refusé. Reconnectez-vous puis réessayez.';
      case 'failed-precondition':
        return 'Opération temporairement indisponible. Réessayez.';
      case 'already-exists':
        return 'Une réservation similaire existe déjà.';
      default:
        final msg = (e.message ?? '').trim();
        if (msg.isNotEmpty && msg.length <= 120 && !msg.toLowerCase().contains('firebase')) {
          return msg;
        }
        return 'Impossible d\'enregistrer la réservation. Réessayez.';
    }
  }

  static bool isTransient(FirebaseException e) {
    const transient = {
      'unavailable',
      'deadline-exceeded',
      'aborted',
      'internal',
      'cancelled',
    };
    return transient.contains(e.code);
  }
}
