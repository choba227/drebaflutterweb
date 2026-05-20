/// Mode de course : seul service proposé (véhicule privatisé).
class RideModeHelper {
  RideModeHelper._();

  static const String solo = 'solo';

  /// Normalise toute valeur historique (normal, partage, shared…) vers [solo].
  static String normalize(dynamic value) => solo;

  static String label([dynamic _]) => 'Mode seul';

  static int seatsRequested([dynamic _]) => 1;
}
