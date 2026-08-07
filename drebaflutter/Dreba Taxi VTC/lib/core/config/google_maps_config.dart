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

  /// Style light Uber/Bolt : gris argenté luxe, routes nettes, POI labels ON (Niamey).
  /// Pins / logique inchangés — style carte uniquement.
  static const String mapStyleDrebaLight = '''
[
  {"elementType":"geometry","stylers":[{"color":"#EDEDED"}]},
  {"elementType":"labels.icon","stylers":[{"saturation":-100},{"lightness":20}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#6B6B6B"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#F5F5F5"},{"weight":2.5}]},
  {"featureType":"administrative","elementType":"geometry.stroke","stylers":[{"color":"#C8C8C8"},{"weight":0.6}]},
  {"featureType":"administrative.land_parcel","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"administrative.neighborhood","elementType":"labels.text.fill","stylers":[{"color":"#8A8A8A"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#E8E8E8"}]},
  {"featureType":"landscape.man_made","elementType":"geometry","stylers":[{"color":"#E4E4E4"}]},
  {"featureType":"poi","elementType":"geometry","stylers":[{"color":"#E0E0E0"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi","elementType":"labels.text.fill","stylers":[{"color":"#7A7A7A"}]},
  {"featureType":"poi.business","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#D8DDD6"}]},
  {"featureType":"poi.park","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"labels.text.fill","stylers":[{"color":"#6E756C"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#FFFFFF"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#D2D2D2"}]},
  {"featureType":"road","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#5C5C5C"}]},
  {"featureType":"road.arterial","elementType":"geometry","stylers":[{"color":"#FFFFFF"}]},
  {"featureType":"road.arterial","elementType":"geometry.stroke","stylers":[{"color":"#CCCCCC"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#F2F2F2"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#C4C4C4"}]},
  {"featureType":"road.highway","elementType":"labels.text.fill","stylers":[{"color":"#4A4A4A"}]},
  {"featureType":"road.local","elementType":"geometry","stylers":[{"color":"#FFFFFF"}]},
  {"featureType":"road.local","elementType":"geometry.stroke","stylers":[{"color":"#D8D8D8"}]},
  {"featureType":"transit","stylers":[{"visibility":"simplified"}]},
  {"featureType":"transit.line","elementType":"geometry","stylers":[{"color":"#D0D0D0"}]},
  {"featureType":"transit.station","elementType":"geometry","stylers":[{"color":"#DEDEDE"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#C9D4DC"}]},
  {"featureType":"water","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#7A8A96"}]}
]
''';

  /// Alias compatibilité — pointe vers le style light gris Uber/Bolt.
  static const String mapStyleLightGray = mapStyleDrebaLight;

  /// Style économie (réseau faible) : même palette grise, géométrie simplifiée, labels routes ON.
  static const String mapStyleEconomy = '''
[
  {"elementType":"geometry","stylers":[{"color":"#EEEEEE"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#6B6B6B"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#F5F5F5"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#E9E9E9"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#FFFFFF"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#D0D0D0"}]},
  {"featureType":"road","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#F0F0F0"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#C5D0D8"}]},
  {"featureType":"water","elementType":"labels","stylers":[{"visibility":"on"}]}
]
''';

  /// Style sombre Uber/Bolt : charbon luxe, routes lisibles, POI labels ON.
  static const String mapStyleDark = '''
[
  {"elementType":"geometry","stylers":[{"color":"#1C1C1E"}]},
  {"elementType":"labels.icon","stylers":[{"saturation":-100},{"lightness":-10}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#A8A8A8"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#1C1C1E"},{"weight":2.5}]},
  {"featureType":"administrative","elementType":"geometry.stroke","stylers":[{"color":"#3A3A3C"},{"weight":0.6}]},
  {"featureType":"administrative.neighborhood","elementType":"labels.text.fill","stylers":[{"color":"#8E8E93"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#1C1C1E"}]},
  {"featureType":"landscape.man_made","elementType":"geometry","stylers":[{"color":"#242426"}]},
  {"featureType":"poi","elementType":"geometry","stylers":[{"color":"#2C2C2E"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi","elementType":"labels.text.fill","stylers":[{"color":"#8E8E93"}]},
  {"featureType":"poi.business","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#1E2A22"}]},
  {"featureType":"poi.park","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"labels.text.fill","stylers":[{"color":"#6B7A6E"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#2C2C2E"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#3A3A3C"}]},
  {"featureType":"road","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#C7C7CC"}]},
  {"featureType":"road.arterial","elementType":"geometry","stylers":[{"color":"#2C2C2E"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#3A3A3C"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#48484A"}]},
  {"featureType":"road.highway","elementType":"labels.text.fill","stylers":[{"color":"#E5E5EA"}]},
  {"featureType":"road.local","elementType":"geometry","stylers":[{"color":"#2C2C2E"}]},
  {"featureType":"transit","stylers":[{"visibility":"simplified"}]},
  {"featureType":"transit.line","elementType":"geometry","stylers":[{"color":"#3A3A3C"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#0E141C"}]},
  {"featureType":"water","elementType":"labels","stylers":[{"visibility":"on"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#636366"}]}
]
''';
}
