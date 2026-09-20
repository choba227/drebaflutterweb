/// Phase de saisie d'adresse : présentation uniquement.
/// La logique métier (locks, GPS, pricing) reste dans [ReservationUberFlowPage].
enum AddressCapturePhase { pickup, destination }

/// Textes de l'étape adresse scindée (prise en charge puis destination).
abstract final class AddressCaptureCopy {
  static String title(AddressCapturePhase phase) {
    return phase == AddressCapturePhase.pickup
        ? 'Où vous prendre ?'
        : 'Où allez-vous ?';
  }

  static String subtitle(AddressCapturePhase phase) {
    return phase == AddressCapturePhase.pickup
        ? 'Confirmez votre point de prise en charge, ou dites-le simplement.'
        : 'Recherchez une adresse ou dites-la simplement.';
  }

  static String fieldHint(AddressCapturePhase phase) {
    return phase == AddressCapturePhase.pickup
        ? 'Écrivez ou dites votre adresse de départ'
        : 'Écrivez ou dites une adresse';
  }

  static String continueLabel(AddressCapturePhase phase) {
    return phase == AddressCapturePhase.pickup
        ? 'Choisir ma destination'
        : "Voir l'estimation";
  }

  static String collapsedPlaceholder(AddressCapturePhase phase) {
    return title(phase);
  }

  static String suggestionsTitle() => 'Suggestions rapides';

  static String listeningHint() => 'Parlez maintenant…';

  static String pickupSummary(String address) {
    final clean = address.trim();
    if (clean.isEmpty) return 'Prise en charge confirmée';
    return 'Prise en charge · $clean';
  }
}
