import '../models/client_model.dart';
import '../models/driver_model.dart';

/// Vérifie si les profils sont complets pour ne plus demander de complétion.
/// Client : nom complet (prénom + nom) + numéro (email prérempli si Google).
/// Chauffeur : nom complet + numéro + permis + plaque.
class ProfileCompletionHelper {
  ProfileCompletionHelper._();

  /// Client : nom complet (prénom + nom obligatoires) + numéro 8 chiffres.
  /// Le numéro est obligatoire : l'utilisateur doit le remplir (y compris pour Google/email).
  static bool isClientProfileComplete(Client? c) {
    if (c == null) return false;
    final fn = (c.firstName).trim();
    final ln = (c.lastName).trim();
    if (fn.isEmpty || ln.isEmpty) return false;
    final digits = c.phone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return false;
    final phone8 = digits.length >= 8 ? digits.substring(digits.length - 8) : digits;
    return phone8.length == 8 && phone8 != '00000000';
  }

  /// Chauffeur : nom complet + numéro (8 chiffres) + permis + plaque.
  static bool isDriverProfileComplete(Driver? d) {
    if (d == null) return false;
    final phone = (d.phone).trim().replaceAll(RegExp(r'\D'), '');
    final phoneOk = phone.length >= 8 && phone != '00000000';
    final nameOk =
        (d.firstName).trim().isNotEmpty && (d.lastName).trim().isNotEmpty;
    final licenseOk = (d.license ?? '').trim().isNotEmpty;
    final plateOk = (d.plate ?? '').trim().isNotEmpty;
    return phoneOk && nameOk && licenseOk && plateOk;
  }
}
