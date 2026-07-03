import 'package:shared_preferences/shared_preferences.dart';

/// Session utilisateur (client ou chauffeur).
/// Ne stocke jamais de données sensibles : pas de PIN, pas de token d’authentification.
/// Identifiants : téléphone (E.164), nom, driverId / serviceType. Auth réelle via Firebase.
class SessionService {
  static const _clientPhoneKey = 'dreba_client_phone_e164';
  static const _clientNameKey = 'dreba_client_name';
  static const _clientIdKey = 'dreba_client_id';
  static const _driverIdKey = 'dreba_driver_id';
  static const _driverPhoneKey = 'dreba_driver_phone_e164';
  static const _driverNameKey = 'dreba_driver_name';
  static const _driverServiceTypeKey = 'dreba_driver_service_type';

  /// [clientId] requis pour les comptes email/Google (sans téléphone réel).
  /// [phoneE164] optionnel si [clientId] est fourni (compte OAuth sans numéro).
  static Future<void> setClientSession({
    String? phoneE164,
    String? name,
    String? clientId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (phoneE164 != null && phoneE164.trim().isNotEmpty) {
      await prefs.setString(_clientPhoneKey, phoneE164.trim());
    } else {
      await prefs.remove(_clientPhoneKey);
    }
    if (name != null && name.trim().isNotEmpty) {
      await prefs.setString(_clientNameKey, name.trim());
    }
    if (clientId != null && clientId.trim().isNotEmpty) {
      await prefs.setString(_clientIdKey, clientId.trim());
    } else {
      await prefs.remove(_clientIdKey);
    }
  }

  /// Retourne l'ID client (pour lookup Firestore) ou null si non défini.
  static Future<String?> getClientId() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_clientIdKey);
    return (v == null || v.trim().isEmpty) ? null : v.trim();
  }

  static Future<String?> getClientPhoneE164() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_clientPhoneKey);
    return (v == null || v.trim().isEmpty) ? null : v.trim();
  }

  /// Session client active (téléphone et/ou identifiant Firestore).
  static Future<bool> hasClientSession() async {
    final id = await getClientId();
    if (id != null && id.isNotEmpty) return true;
    final phone = await getClientPhoneE164();
    return phone != null && phone.isNotEmpty;
  }

  static Future<String?> getClientName() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_clientNameKey);
    return (v == null || v.trim().isEmpty) ? null : v.trim();
  }

  static Future<void> clearClientSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_clientPhoneKey);
    await prefs.remove(_clientNameKey);
    await prefs.remove(_clientIdKey);
  }

  static Future<void> setDriverSession({
    required String driverId,
    required String phoneE164,
    String? name,
    String? serviceType,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_driverIdKey, driverId);
    await prefs.setString(_driverPhoneKey, phoneE164);
    if (name != null && name.trim().isNotEmpty) {
      await prefs.setString(_driverNameKey, name.trim());
    }
    if (serviceType != null && serviceType.trim().isNotEmpty) {
      await prefs.setString(_driverServiceTypeKey, serviceType.trim().toLowerCase());
    }
  }

  static Future<String?> getDriverId() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_driverIdKey);
    return (v == null || v.trim().isEmpty) ? null : v.trim();
  }

  static Future<String?> getDriverPhoneE164() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_driverPhoneKey);
    return (v == null || v.trim().isEmpty) ? null : v.trim();
  }

  static Future<String?> getDriverName() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_driverNameKey);
    return (v == null || v.trim().isEmpty) ? null : v.trim();
  }

  static Future<String?> getDriverServiceType() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_driverServiceTypeKey);
    return (v == null || v.trim().isEmpty) ? null : v.trim();
  }

  static Future<void> clearDriverSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_driverIdKey);
    await prefs.remove(_driverPhoneKey);
    await prefs.remove(_driverNameKey);
    await prefs.remove(_driverServiceTypeKey);
  }
}

