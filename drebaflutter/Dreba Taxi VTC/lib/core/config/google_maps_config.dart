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

  /// Style Dreba light (défaut) : sable clair, routes nettes, POI labels ON (précision adresse Niamey).
  static const String mapStyleDrebaLight = '''
[
  {"elementType":"geometry","stylers":[{"color":"#F7F4EE"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#5C5346"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#F7F4EE"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#F3EFE6"}]},
  {"featureType":"landscape.man_made","elementType":"geometry","stylers":[{"color":"#EFE9DE"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#FFFFFF"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#D8D0C4"}]},
  {"featureType":"road","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#F5E6B8"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#EDAE10"}]},
  {"featureType":"road.arterial","elementType":"geometry","stylers":[{"color":"#FFFCF5"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#C5D9E3"}]},
  {"featureType":"water","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.business","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#D8E8C8"}]},
  {"featureType":"poi.park","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"transit","stylers":[{"visibility":"simplified"}]},
  {"featureType":"administrative","elementType":"geometry.stroke","stylers":[{"color":"#CABB9A"}]}
]
''';

  /// Alias compatibilité — pointe vers le style Dreba light.
  static const String mapStyleLightGray = mapStyleDrebaLight;

  /// Style léger pour connexion faible : palette épurée, moins de rendu, labels routes ON.
  static const String mapStyleEconomy = '''
[
  {"elementType":"geometry","stylers":[{"color":"#F8F6F1"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#FFFFFF"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#DCD6CB"}]},
  {"featureType":"road","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#F4F1EA"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#B8D4E0"}]},
  {"featureType":"water","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]}
]
''';

  /// Style sombre Dreba : fond charbon, routes lisibles, POI labels ON.
  static const String mapStyleDark = '''
[
  {"elementType":"geometry","stylers":[{"color":"#121212"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#B0B0B0"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#121212"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#2A2A2A"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#3A3A3A"}]},
  {"featureType":"road","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#3D3420"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#EDAE10"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#0E1626"}]},
  {"featureType":"water","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#1A1A1A"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.business","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#1C2A1C"}]},
  {"featureType":"poi.park","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"transit","stylers":[{"visibility":"simplified"}]},
  {"featureType":"administrative","elementType":"geometry.stroke","stylers":[{"color":"#3A3A3A"}]}
]
''';
}
