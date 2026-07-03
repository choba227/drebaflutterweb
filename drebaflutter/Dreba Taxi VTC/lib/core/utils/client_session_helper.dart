import '../models/client_model.dart';

/// Helpers pour la session client (téléphone réel vs compte OAuth sans numéro).
class ClientSessionHelper {
  ClientSessionHelper._();

  /// E.164 à stocker en session, ou null si le client n'a pas encore de numéro.
  static String? phoneE164ForSession(Client client) {
    if (client.phone == '00000000') return null;
    final digits = client.phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) return null;
    return '+227$digits';
  }
}
