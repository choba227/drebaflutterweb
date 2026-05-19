import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service de persistance des préférences utilisateur (paramètres).
/// Sauvegarde : notifications, langue, thème.
class SettingsPreferencesService {
  static const String _keyEmailNotifications = 'dreba_settings_email_notifications';
  static const String _keySmsNotifications = 'dreba_settings_sms_notifications';
  static const String _keyPushNotifications = 'dreba_settings_push_notifications';
  static const String _keyLanguage = 'dreba_settings_language';
  static const String _keyTheme = 'dreba_settings_theme';
  static const String _keyBiometricEnabled = 'dreba_settings_biometric_enabled';

  static const bool _defaultEmailNotifications = true;
  static const bool _defaultSmsNotifications = true;
  static const bool _defaultPushNotifications = true;
  static const String _defaultLanguage = 'fr';
  static const String _defaultTheme = 'light';
  static const bool _defaultBiometricEnabled = false;

  static SharedPreferences? _prefs;
  static Future<SharedPreferences> get _instance async =>
      _prefs ??= await SharedPreferences.getInstance();

  /// Notifications email
  static Future<bool> getEmailNotifications() async {
    final p = await _instance;
    return p.getBool(_keyEmailNotifications) ?? _defaultEmailNotifications;
  }

  static Future<void> setEmailNotifications(bool value) async {
    (await _instance).setBool(_keyEmailNotifications, value);
  }

  /// Notifications SMS
  static Future<bool> getSmsNotifications() async {
    final p = await _instance;
    return p.getBool(_keySmsNotifications) ?? _defaultSmsNotifications;
  }

  static Future<void> setSmsNotifications(bool value) async {
    (await _instance).setBool(_keySmsNotifications, value);
  }

  /// Notifications push
  static Future<bool> getPushNotifications() async {
    final p = await _instance;
    return p.getBool(_keyPushNotifications) ?? _defaultPushNotifications;
  }

  static Future<void> setPushNotifications(bool value) async {
    (await _instance).setBool(_keyPushNotifications, value);
  }

  /// Langue : 'fr' ou 'en'
  static Future<String> getLanguage() async {
    final p = await _instance;
    return p.getString(_keyLanguage) ?? _defaultLanguage;
  }

  static Future<void> setLanguage(String value) async {
    // Langues supportées : fr (par défaut), en, ha (Haoussa), ar (Arabe)
    if (value != 'fr' && value != 'en' && value != 'ha' && value != 'ar') {
      return;
    }
    (await _instance).setString(_keyLanguage, value);
  }

  /// Thème : 'system', 'light', 'dark'
  static Future<String> getTheme() async {
    final p = await _instance;
    return p.getString(_keyTheme) ?? _defaultTheme;
  }

  static Future<void> setTheme(String value) async {
    if (value != 'system' && value != 'light' && value != 'dark') return;
    (await _instance).setString(_keyTheme, value);
  }

  /// Connexion par empreinte / Face ID
  static Future<bool> getBiometricEnabled() async {
    final p = await _instance;
    return p.getBool(_keyBiometricEnabled) ?? _defaultBiometricEnabled;
  }

  static Future<void> setBiometricEnabled(bool value) async {
    (await _instance).setBool(_keyBiometricEnabled, value);
  }

  /// Convertit la chaîne thème en ThemeMode
  static Future<ThemeMode> getThemeMode() async {
    final t = await getTheme();
    switch (t) {
      case 'dark':
        return ThemeMode.dark;
      case 'light':
        return ThemeMode.light;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  /// Charge toutes les préférences
  static Future<SettingsPreferences> loadAll() async {
    return SettingsPreferences(
      emailNotifications: await getEmailNotifications(),
      smsNotifications: await getSmsNotifications(),
      pushNotifications: await getPushNotifications(),
      language: await getLanguage(),
      theme: await getTheme(),
      biometricEnabled: await getBiometricEnabled(),
    );
  }
}

/// Modèle des préférences chargées
class SettingsPreferences {
  final bool emailNotifications;
  final bool smsNotifications;
  final bool pushNotifications;
  final String language;
  final String theme;
  final bool biometricEnabled;

  SettingsPreferences({
    required this.emailNotifications,
    required this.smsNotifications,
    required this.pushNotifications,
    required this.language,
    required this.theme,
    required this.biometricEnabled,
  });
}
