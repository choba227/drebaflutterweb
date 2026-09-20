/// Clé API Google Maps — utilisée côté Dart uniquement pour les appels REST
/// directs (Directions / Geocoding / Places Autocomplete, voir [directionsHost]).
///
/// L'affichage de la carte elle-même (widget natif) NE dépend PAS de cette
/// constante : Android lit sa clé via AndroidManifest.xml (injectée par
/// android/app/build.gradle.kts) et iOS via Info.plist (GMSApiKey /
/// AppDelegate.swift). Ces deux mécanismes ont leur propre valeur de secours
/// et ne sont pas affectés si la variable ci-dessous est vide.
///
/// Aucune clé en dur ici (règle sécurité du projet — voir SECURITE.md) :
/// - Dev local : créer `dart_define.json` (voir `dart_define.example.json`)
///   puis lancer avec `--dart-define-from-file=dart_define.json`.
/// - CI/CD (Vercel, etc.) : définir la variable d'environnement
///   `GOOGLE_MAPS_API_KEY` et la passer en `--dart-define` au build.
/// - Google Cloud Console : restreindre cette clé (package Android + SHA-1,
///   bundle iOS, referrer HTTP web) et n'activer que Maps/Directions/
///   Geocoding/Places/Navigation — la clé seule ne protège rien.
///
/// Pour que la carte s'affiche : activer "Maps SDK for Android"/"Maps SDK for
/// iOS" (et "Directions API" si itinéraires) dans Google Cloud Console.
/// Navigation chauffeur in-app : activer aussi "Navigation SDK for Android/iOS".
class GoogleMapsConfig {
  /// Vide si `GOOGLE_MAPS_API_KEY` n'est pas fourni au build/run — voir la
  /// doc de classe ci-dessus pour la configurer sans la coder en dur.
  static const String apiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');

  /// À vérifier avant tout appel Directions/Geocoding/Places direct depuis
  /// Dart : si `false`, l'appel échouera côté Google (clé manquante) plutôt
  /// que de silencieusement utiliser une clé partagée codée en dur.
  static bool get isConfigured => apiKey.isNotEmpty;

  static const String directionsHost = 'maps.googleapis.com';
  static const String directionsPath = '/maps/api/directions/json';
  static const String geocodePath = '/maps/api/geocode/json';

  /// Style light Uber/Bolt (gris argenté).
  /// Important web Flutter : uniquement `color` / `visibility` — pas de
  /// weight / lightness / saturation (sinon TypeError et carte blanche).
  static const String mapStyleDrebaLight = '''
[
  {"elementType":"geometry","stylers":[{"color":"#EDEDED"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#6B6B6B"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#F5F5F5"}]},
  {"featureType":"administrative","elementType":"geometry.stroke","stylers":[{"color":"#C8C8C8"}]},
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

  /// Style économie (réseau faible) : même palette grise, géométrie simplifiée.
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
  {"elementType":"labels.text.fill","stylers":[{"color":"#A8A8A8"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#1C1C1E"}]},
  {"featureType":"administrative","elementType":"geometry.stroke","stylers":[{"color":"#3A3A3C"}]},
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
