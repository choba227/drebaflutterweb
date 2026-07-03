import 'package:cloud_firestore/cloud_firestore.dart';

/// Résultat d'une vérification d'inscription chauffeur (Firestore).
class DriverFieldVerificationResult {
  final bool isValid;
  final String message;
  final String? conflictDriverId;

  const DriverFieldVerificationResult({
    required this.isValid,
    required this.message,
    this.conflictDriverId,
  });
}

/// Vérifications réelles contre Firestore (unicité téléphone, permis, plaque).
class DriverRegistrationVerificationService {
  final FirebaseFirestore _firestore;

  DriverRegistrationVerificationService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  String normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 11 && digits.startsWith('227')) {
      return digits.substring(3);
    }
    if (digits.length > 8) {
      return digits.substring(digits.length - 8);
    }
    return digits;
  }

  String normalizeLicense(String license) =>
      license.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');

  String normalizePlate(String plate) =>
      plate.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<DriverFieldVerificationResult> verifyPhone(String phone) async {
    final normalized = normalizePhone(phone);
    if (normalized.length != 8) {
      return const DriverFieldVerificationResult(
        isValid: false,
        message: 'Le numéro doit contenir 8 chiffres.',
      );
    }

    try {
      final clientDoc =
          await _firestore.collection('clients').doc(normalized).get();
      if (clientDoc.exists) {
        return const DriverFieldVerificationResult(
          isValid: false,
          message:
              'Ce numéro est déjà utilisé comme compte client. Un numéro ne peut servir qu\'à un seul type de compte.',
        );
      }

      final drivers = await _firestore
          .collection('drivers')
          .where('phone', isEqualTo: normalized)
          .limit(1)
          .get();
      if (drivers.docs.isNotEmpty) {
        return DriverFieldVerificationResult(
          isValid: false,
          message:
              'Ce numéro est déjà inscrit comme chauffeur. Connectez-vous avec votre mot de passe.',
          conflictDriverId: drivers.docs.first.id,
        );
      }

      return const DriverFieldVerificationResult(
        isValid: true,
        message: 'Numéro disponible pour une inscription chauffeur.',
      );
    } catch (e) {
      return DriverFieldVerificationResult(
        isValid: false,
        message: 'Vérification impossible. Vérifiez votre connexion.',
      );
    }
  }

  Future<DriverFieldVerificationResult> verifyLicense(String license) async {
    final normalized = normalizeLicense(license);
    if (normalized.length < 6) {
      return const DriverFieldVerificationResult(
        isValid: false,
        message: 'Minimum 6 caractères pour le permis.',
      );
    }

    try {
      final snap = await _firestore
          .collection('drivers')
          .where('license', isEqualTo: normalized)
          .limit(3)
          .get();
      if (snap.docs.isNotEmpty) {
        return DriverFieldVerificationResult(
          isValid: false,
          message: 'Ce numéro de permis est déjà enregistré sur la plateforme.',
          conflictDriverId: snap.docs.first.id,
        );
      }
      return const DriverFieldVerificationResult(
        isValid: true,
        message: 'Numéro de permis disponible.',
      );
    } catch (e) {
      return DriverFieldVerificationResult(
        isValid: false,
        message: 'Vérification du permis impossible. Réessayez.',
      );
    }
  }

  Future<DriverFieldVerificationResult> verifyPlate(String plate) async {
    final normalized = normalizePlate(plate);
    if (normalized.length < 5) {
      return const DriverFieldVerificationResult(
        isValid: false,
        message: 'Plaque trop courte (minimum 5 caractères).',
      );
    }

    try {
      final snap = await _firestore
          .collection('drivers')
          .where('plate', isEqualTo: normalized)
          .limit(3)
          .get();
      if (snap.docs.isNotEmpty) {
        return DriverFieldVerificationResult(
          isValid: false,
          message: 'Cette plaque est déjà associée à un chauffeur.',
          conflictDriverId: snap.docs.first.id,
        );
      }
      return const DriverFieldVerificationResult(
        isValid: true,
        message: 'Plaque d\'immatriculation disponible.',
      );
    } catch (e) {
      return DriverFieldVerificationResult(
        isValid: false,
        message: 'Vérification de la plaque impossible. Réessayez.',
      );
    }
  }

  bool verifyIdentityNames(String firstName, String lastName) {
    return firstName.trim().length >= 2 && lastName.trim().length >= 2;
  }
}
