/// Clé API Google Maps.
/// - Android : la clé doit aussi être dans android/app/src/main/AndroidManifest.xml
///   (meta-data com.google.android.geo.API_KEY) ; build.gradle.kts injecte GOOGLE_MAPS_API_KEY.
/// - Pour que la carte s'affiche : activer "Maps SDK for Android" (et "Directions API" si itinéraires)
///   dans Google Cloud Console pour le projet lié à cette clé.
/// - Navigation chauffeur in-app : activer aussi "Navigation SDK for Android/iOS" sur la même clé.
class GoogleMapsConfig {
  /// Même clé que Android (Firebase) pour Directions API / carte.
  static const String apiKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: 'AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU',
  );

  static const String directionsHost = 'maps.googleapis.com';
  static const String directionsPath = '/maps/api/directions/json';
  static const String geocodePath = '/maps/api/geocode/json';

  /// Style carte grise légère (POIs masqués) — conservé pour compatibilité.
  static const String mapStyleLightGray = '''
[
  {"featureType":"poi.business","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.place_of_worship","stylers":[{"visibility":"off"}]},
  {"featureType":"transit","stylers":[{"visibility":"simplified"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#e8e8e8"}]},
  {"featureType":"road","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#f5f5f5"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#a3d2e0"}]},
  {"featureType":"water","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#c5e8c5"}]}
]
''';

  /// Style léger pour connexion faible : palette épurée, moins de rendu, POIs conservés (précision intacte).
  static const String mapStyleEconomy = '''
[
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#e8e8e8"}]},
  {"featureType":"road","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#f8f8f8"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#b8d4e0"}]},
  {"featureType":"water","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"transit","stylers":[{"visibility":"simplified"}]}
]
''';

  /// Style sombre (mode nuit) : fond sombre, routes lisibles, POIs et lieux visibles.
  /// Pas de surcharge des POIs pour conserver infos, lieux et business sur la carte.
  static const String mapStyleDark = '''
[
  {"elementType":"geometry","stylers":[{"color":"#1d1d1d"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#9e9e9e"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#212121"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#2c2c2c"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#212121"}]},
  {"featureType":"road","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#0e1626"}]},
  {"featureType":"water","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#1d1d1d"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.business","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"transit","stylers":[{"visibility":"simplified"}]}
]
''';
}
