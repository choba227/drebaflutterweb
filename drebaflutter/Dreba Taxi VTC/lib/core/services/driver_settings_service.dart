import 'package:shared_preferences/shared_preferences.dart';

/// Paramètres de réception et prise de commande des courses pour le chauffeur.
/// Persistés localement pour une expérience fluide.
class DriverSettingsService {
  static const _keyRadiusKm = 'dreba_driver_radius_km';
  static const _keyNotificationSounds = 'dreba_driver_notification_sounds';
  static const _keyAutoNavigate = 'dreba_driver_auto_navigate';
  static const _keyVibration = 'dreba_driver_vibration';

  static const double defaultRadiusKm = 10.0;
  static const bool defaultNotificationSounds = true;
  static const bool defaultAutoNavigate = true;
  static const bool defaultVibration = true;

  /// Rayon de réception des demandes (km). Min 2, max 25.
  static Future<double> getRadiusKm() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getDouble(_keyRadiusKm);
    if (v == null) return defaultRadiusKm;
    return v.clamp(2.0, 25.0);
  }

  static Future<void> setRadiusKm(double km) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyRadiusKm, km.clamp(2.0, 25.0));
  }

  /// Sons de notification pour nouvelles demandes.
  static Future<bool> getNotificationSoundsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyNotificationSounds) ?? defaultNotificationSounds;
  }

  static Future<void> setNotificationSoundsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotificationSounds, enabled);
  }

  /// Navigation automatique 3D après acceptation.
  static Future<bool> getAutoNavigateEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyAutoNavigate) ?? defaultAutoNavigate;
  }

  static Future<void> setAutoNavigateEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoNavigate, enabled);
  }

  /// Vibration pour les nouvelles demandes.
  static Future<bool> getVibrationEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyVibration) ?? defaultVibration;
  }

  static Future<void> setVibrationEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyVibration, enabled);
  }

  /// Réinitialiser aux valeurs par défaut.
  static Future<void> resetToDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyRadiusKm);
    await prefs.remove(_keyNotificationSounds);
    await prefs.remove(_keyAutoNavigate);
    await prefs.remove(_keyVibration);
  }
}
