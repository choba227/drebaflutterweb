import 'package:shared_preferences/shared_preferences.dart';

/// Stocke un code parrain en attente (deep link web/mobile avant inscription).
class ReferralPendingService {
  static const _key = 'dreba_pending_referral_code';

  /// Enregistre un code parrain (normalisé en majuscules).
  static Future<void> savePendingCode(String code) async {
    final trimmed = code.trim().toUpperCase();
    if (trimmed.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, trimmed);
  }

  /// Lit le code en attente sans le supprimer.
  static Future<String?> peekPendingCode() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_key);
    return (v == null || v.trim().isEmpty) ? null : v.trim().toUpperCase();
  }

  /// Lit puis efface le code en attente.
  static Future<String?> consumePendingCode() async {
    final code = await peekPendingCode();
    if (code != null) await clearPendingCode();
    return code;
  }

  static Future<void> clearPendingCode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
