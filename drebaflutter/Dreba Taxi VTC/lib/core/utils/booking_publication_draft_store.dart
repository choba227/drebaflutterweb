import '../models/booking_model.dart';

/// Conserve le brouillon de réservation entre la confirmation et la publication.
///
/// Sur le web, [GoRouterState.extra] peut être perdu selon la navigation ;
/// ce store évite de renvoyer l'utilisateur au formulaire vide.
class BookingPublicationDraftStore {
  BookingPublicationDraftStore._();

  static Booking? _pending;

  static void set(Booking draft) {
    _pending = draft;
  }

  /// Retourne le brouillon en attente sans le consommer.
  static Booking? peek() => _pending;

  /// Retourne le brouillon et le retire du store.
  static Booking? take() {
    final draft = _pending;
    _pending = null;
    return draft;
  }

  static void clear() {
    _pending = null;
  }
}
