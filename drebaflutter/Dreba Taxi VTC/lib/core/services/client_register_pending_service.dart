import 'package:shared_preferences/shared_preferences.dart';

/// Marque l'étape 3 (photo de profil) à afficher après l'OTP inscription,
/// sans modifier [ClientOtpVerificationPage].
///
/// Associé au numéro (8 chiffres) pour ne pas intercepter une autre session.
class ClientRegisterPendingService {
  ClientRegisterPendingService._();

  static const _phoneKey = 'dreba_pending_client_register_finalize_phone';

  static String _normalizePhone8(String? raw) {
    final digits = (raw ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) return '';
    return digits.substring(digits.length - 8);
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
  }
}
