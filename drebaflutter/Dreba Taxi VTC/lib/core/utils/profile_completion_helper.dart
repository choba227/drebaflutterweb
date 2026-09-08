import '../models/client_model.dart';
import '../models/driver_model.dart';

/// Vérifie si les profils sont complets — seuls les comptes incomplets passent par la complétion.
/// Client : prénom, nom, numéro valide, mot de passe local (ou compte Firebase email/OAuth).
/// Chauffeur : nom, numéro, permis, plaque, mot de passe local (ou compte Firebase email/OAuth).
class ProfileCompletionHelper {
  ProfileCompletionHelper._();

  static bool hasValidEmail(String? email) {
    final e = (email ?? '').trim();
    return e.contains('@') && e.length >= 5;
  }

  static bool isPlaceholderPhone(String? phone) {
    final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return true;
    final phone8 =
        digits.length >= 8 ? digits.substring(digits.length - 8) : digits;
    return phone8 != '00000000' ? phone8.length != 8 : true;
  }

  /// Chiffres locaux à afficher dans le champ (jamais 00000000).
  static String editableLocalPhone(String? phone) {
    if (isPlaceholderPhone(phone)) return '';
    final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    return digits.length >= 8 ? digits.substring(digits.length - 8) : digits;
  }

  static bool hasValidClientPhone(Client? c) {
    if (c == null) return false;
    return !isPlaceholderPhone(c.phone);
  }

  static bool hasClientPassword(Client? c) {
    if (c == null) return false;
    if (c.pinHash.trim().isNotEmpty) return true;
    // Compte Firebase (email, Google, Apple) — mot de passe téléphone non obligatoire.
    return (c.firebaseUid ?? '').trim().isNotEmpty;
  }

  static bool hasDriverPassword(Driver? d) {
    if (d == null) return false;
    if ((d.pinHash ?? '').trim().isNotEmpty) return true;
    return (d.firebaseUid ?? '').trim().isNotEmpty;
  }

  /// Client : prénom + nom + numéro Niger (email optionnel).
  static bool isClientProfileComplete(Client? c) {
    if (c == null) return false;
    final fn = c.firstName.trim();
    final ln = c.lastName.trim();
    if (fn.isEmpty || ln.isEmpty) return false;
    return hasValidClientPhone(c);
  }

  /// Chauffeur : identité + numéro + permis + plaque.
  static bool isDriverProfileComplete(Driver? d) {
    if (d == null) return false;
    final phone = d.phone.trim().replaceAll(RegExp(r'\D'), '');
    final phoneOk = phone.length >= 8 && phone != '00000000';
    final nameOk =
        d.firstName.trim().isNotEmpty && d.lastName.trim().isNotEmpty;
    final licenseOk = (d.license ?? '').trim().isNotEmpty;
    final plateOk = (d.plate ?? '').trim().isNotEmpty;
    return phoneOk && nameOk && licenseOk && plateOk;
  }

  /// Prêt pour le tableau de bord (profil + authentification).
  static bool isClientAccountReady(Client? c) =>
      isClientProfileComplete(c) && hasClientPassword(c);

  static bool isDriverAccountReady(Driver? d) =>
      isDriverProfileComplete(d) && hasDriverPassword(d);

  static bool needsClientPasswordSetup(Client? c) =>
      isClientProfileComplete(c) && !hasClientPassword(c);

  static bool needsDriverPasswordSetup(Driver? d) =>
      isDriverProfileComplete(d) && !hasDriverPassword(d);

  /// Champs manquants (affichage UX).
  static List<String> missingClientFields(Client? c) {
    if (c == null) return ['profil'];
    final missing = <String>[];
    if (c.firstName.trim().isEmpty) missing.add('prénom');
    if (c.lastName.trim().isEmpty) missing.add('nom');
    if (!hasValidClientPhone(c)) missing.add('numéro');
    if (!hasClientPassword(c)) missing.add('mot de passe');
    return missing;
  }
}
