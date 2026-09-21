import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Marque l'étape 3 (mot de passe + photo) à afficher après l'OTP inscription,
/// sans modifier [ClientOtpVerificationPage].
///
/// Associé au numéro (8 chiffres) pour ne pas intercepter une autre session.
///
/// Le code PIN bootstrap n'est jamais affiché : il sert uniquement à
/// registerClient / loginClient pendant l'OTP, puis est remplacé à l'étape 3.
class ClientRegisterPendingService {
  ClientRegisterPendingService._();

  static const _phoneKey = 'dreba_pending_client_register_finalize_phone';
  static const _bootstrapPinKey =
      'dreba_pending_client_register_bootstrap_pin';

  static const int _bootstrapPinLength = 16;
  static const String _bootstrapAlphabet =
      'abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static String _normalizePhone8(String? raw) {
    final digits = (raw ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) return '';
    return digits.substring(digits.length - 8);
  }

  /// Secret temporaire conforme aux règles du mot de passe local.
  static String generateBootstrapPin() {
    Random random;
    try {
      random = Random.secure();
    } catch (_) {
      random = Random();
    }
    final buffer = StringBuffer();
    for (var i = 0; i < _bootstrapPinLength; i++) {
      buffer.write(
        _bootstrapAlphabet[random.nextInt(_bootstrapAlphabet.length)],
      );
    }
    return buffer.toString();
  }

  /// Réutilise le secret déjà lié à ce numéro, sinon en crée un nouveau.
  static Future<String> ensureBootstrapPin(String phone) async {
    final phone8 = _normalizePhone8(phone);
    final generated = generateBootstrapPin();
    if (phone8.isEmpty) return generated;

    final prefs = await SharedPreferences.getInstance();
    final pending = _normalizePhone8(prefs.getString(_phoneKey));
    final existing = prefs.getString(_bootstrapPinKey) ?? '';
    if (pending == phone8 && existing.length >= _bootstrapPinLength) {
      return existing;
    }

    await prefs.setString(_phoneKey, phone8);
    await prefs.setString(_bootstrapPinKey, generated);
    return generated;
  }

  /// Enregistre le numéro dont l'inscription vient d'envoyer l'OTP.
  static Future<void> markPending(String phone) async {
    final phone8 = _normalizePhone8(phone);
    if (phone8.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_phoneKey, phone8);
  }

  static Future<String?> peekPendingPhone8() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_phoneKey);
    final phone8 = _normalizePhone8(v);
    return phone8.isEmpty ? null : phone8;
  }

  /// true si la session client correspond à l'inscription en cours.
  static Future<bool> isPendingFor({
    String? sessionPhoneE164,
    String? clientId,
  }) async {
    final pending = await peekPendingPhone8();
    if (pending == null) return false;
    final session8 = _normalizePhone8(sessionPhoneE164);
    if (session8 == pending) return true;
    final id8 = _normalizePhone8(clientId);
    return id8 == pending;
  }

  static Future<void> clearPending() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_phoneKey);
    await prefs.remove(_bootstrapPinKey);
  }
}
