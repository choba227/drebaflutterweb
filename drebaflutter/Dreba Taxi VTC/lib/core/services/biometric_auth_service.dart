import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Credentials stockées pour connexion biométrique.
class StoredCredentials {
  final String phone;
  final String pin;
  const StoredCredentials({required this.phone, required this.pin});
}

/// Service d'authentification biométrique (empreinte / Face ID).
/// Permet une connexion rapide comme Uber, applications bancaires, etc.
class BiometricAuthService {
  static final LocalAuthentication _auth = LocalAuthentication();
  static const _driverStorageKey = 'dreba_biometric_driver';
  static const _clientStorageKey = 'dreba_biometric_client';

  // --- Méthodes statiques (pour AuthLockPage) ---

  static Future<bool> canCheckBiometrics() async {
    if (kIsWeb) return false;
    try {
      return await _auth.canCheckBiometrics;
    } catch (e) {
      debugPrint('BiometricAuthService canCheckBiometrics: $e');
      return false;
    }
  }

  static Future<List<BiometricType>> getAvailableBiometrics() async {
    if (kIsWeb) return [];
    try {
      return await _auth.getAvailableBiometrics();
    } catch (e) {
      debugPrint('BiometricAuthService getAvailableBiometrics: $e');
      return [];
    }
  }

  static Future<bool> isBiometricAvailable() async {
    if (kIsWeb) return false;
    try {
      // isDeviceSupported = appareil capable (biométrie OU PIN/pattern).
      final supported = await _auth.isDeviceSupported();
      if (!supported) return false;
      final types = await getAvailableBiometrics();
      // Sur certains appareils, types peut être vide mais PIN/pattern reste possible.
      return types.isNotEmpty || supported;
    } catch (e) {
      debugPrint('BiometricAuthService isBiometricAvailable: $e');
      return false;
    }
  }

  static Future<String> getBiometricTypeLabel() async {
    final types = await getAvailableBiometrics();
    if (types.contains(BiometricType.face)) return 'Face ID';
    if (types.contains(BiometricType.fingerprint)) return 'Empreinte digitale';
    if (types.contains(BiometricType.iris)) return 'Iris';
    return 'Biométrie';
  }

  static Future<bool> authenticate({required String reason}) async {
    if (kIsWeb) return false;
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return false;
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        sensitiveTransaction: false,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      debugPrint('BiometricAuthService authenticate: $e');
      return false;
    }
  }

  // --- Méthodes instance (pour driver_login / client_login) ---

  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  Future<bool> isAvailable() => isBiometricAvailable();

  Future<bool> hasStoredDriverCredentials() async {
    final v = await _storage.read(key: _driverStorageKey);
    return v != null && v.isNotEmpty;
  }

  Future<bool> hasStoredClientCredentials() async {
    final v = await _storage.read(key: _clientStorageKey);
    return v != null && v.isNotEmpty;
  }

  Future<StoredCredentials?> authenticateAndGetDriverCredentials() async {
    final ok = await authenticate(reason: 'Connexion Taxi DREBA');
    if (!ok) return null;
    final json = await _storage.read(key: _driverStorageKey);
    if (json == null) return null;
    try {
      final parts = json.split('|');
      if (parts.length >= 2) return StoredCredentials(phone: parts[0], pin: parts[1]);
    } catch (_) {}
    return null;
  }

  Future<StoredCredentials?> authenticateAndGetClientCredentials() async {
    final ok = await authenticate(reason: 'Connexion Taxi DREBA');
    if (!ok) return null;
    final json = await _storage.read(key: _clientStorageKey);
    if (json == null) return null;
    try {
      final parts = json.split('|');
      if (parts.length >= 2) return StoredCredentials(phone: parts[0], pin: parts[1]);
    } catch (_) {}
    return null;
  }

  Future<void> saveDriverCredentials({required String phone, required String pin}) async {
    await _storage.write(key: _driverStorageKey, value: '$phone|$pin');
  }

  Future<void> saveClientCredentials({required String phone, required String pin}) async {
    await _storage.write(key: _clientStorageKey, value: '$phone|$pin');
  }

  Future<void> clearDriverCredentials() async => _storage.delete(key: _driverStorageKey);
  Future<void> clearClientCredentials() async => _storage.delete(key: _clientStorageKey);

  /// Met à jour le mot de passe stocké si la biométrie est déjà configurée.
  Future<void> refreshClientPasswordIfStored({
    required String phone,
    required String password,
  }) async {
    if (!await hasStoredClientCredentials()) return;
    await saveClientCredentials(phone: phone, pin: password);
  }

  Future<void> refreshDriverPasswordIfStored({
    required String phone,
    required String password,
  }) async {
    if (!await hasStoredDriverCredentials()) return;
    await saveDriverCredentials(phone: phone, pin: password);
  }
}
