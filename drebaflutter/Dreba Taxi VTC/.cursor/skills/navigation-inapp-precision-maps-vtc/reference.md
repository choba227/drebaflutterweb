# Référence – Navigation in-app, précision & design map VTC

Complément du skill [SKILL.md](SKILL.md). Snippets, seuils et patterns d’implémentation pour Taxi Dreba.

---

## Seuils de précision recommandés

| Seuil | Valeur | Usage |
|-------|--------|-------|
| Excellent | ≤ 8 m | Arrêter raffinement tôt |
| Bon (cible UI) | ≤ 10 m | Halo bleu « prêt » |
| Acceptable | ≤ 15 m | Premier fix OK, retry recommandé |
| Médiocre | 15–40 m | Halo ambre, continuer raffinement |
| Mauvais | > 40 m | Relancer GPS / message soft |

Constantes suggérées dans le code :

```dart
static const double goodAccuracyMeters = 10.0;
static const double retryAccuracyMeters = 15.0;
static const int maxPickupRefinements = 5; // web: 3
static const Duration refinementInterval = Duration(seconds: 4); // web: 6
```

---

## LocationSettings plateforme (snippet)

```dart
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:geolocator/geolocator.dart';

LocationSettings bookingLocationSettings({
  Duration timeLimit = const Duration(seconds: 12),
}) {
  const accuracy = LocationAccuracy.bestForNavigation;
  if (kIsWeb) {
    return WebSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      maximumAge: Duration.zero,
      timeLimit: timeLimit,
    );
  }
  if (defaultTargetPlatform == TargetPlatform.android) {
    return AndroidSettings(
      accuracy: accuracy,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 1),
      timeLimit: timeLimit,
      // forceLocationManager: false (défaut) — garder FusedLocationProvider
    );
  }
  if (defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS) {
    return AppleSettings(
      accuracy: accuracy,
      activityType: ActivityType.automotiveNavigation,
      distanceFilter: 0,
      pauseLocationUpdatesAutomatically: false,
      allowBackgroundLocationUpdates: false,
      timeLimit: timeLimit,
    );
  }
  return LocationSettings(accuracy: accuracy, timeLimit: timeLimit);
}
```

### Multi-échantillon

```dart
Future<Position?> bestOfSamples({int samples = 2}) async {
  Position? best;
  for (var i = 0; i < samples; i++) {
    final p = await Geolocator.getCurrentPosition(
      locationSettings: bookingLocationSettings(),
    );
    if (best == null || p.accuracy < best.accuracy) best = p;
    if (best.accuracy <= 10) break;
    await Future<void>.delayed(const Duration(milliseconds: 800));
  }
  return best;
}
```

---

## Proxy geocode web

```dart
// LocationService reverse geocode
if (kIsWeb) {
  final uri = Uri.base.replace(
    path: '/api/geocode',
    queryParameters: {
      'latlng': '$lat,$lng',
      'language': 'fr',
      'region': 'ne',
    },
  );
  // http.get(uri) — la clé est injectée serveur (api/_maps_api_key.js)
} else {
  // maps.googleapis.com/maps/api/geocode/json?...&key=
}
```

Ne jamais appeler `maps.googleapis.com` depuis le navigateur pour Geocoding (CORS).

---

## Halo accuracy

```dart
double haloRadiusMeters(double? accuracy) {
  final a = accuracy ?? 38;
  return a.clamp(16.0, 90.0);
}

Color haloColor(double? accuracy, {double good = 10}) {
  final a = accuracy ?? 38;
  return a <= good
      ? const Color(0xFF1E88E5) // bleu prêt
      : const Color(0xFFFFA000); // ambre en raffinement
}
```

---

## Pins teardrop (ancrage)

- Canvas : goutte + cercle label ; pointe en bas du bitmap.
- `Marker.anchor = Offset(0.5, 1.0)` — la pointe touche lat/lng.
- Client blue dot : `anchor = Offset(0.5, 0.5)`.
- Pin central overlay Flutter : colonne (tête → tige → pointe) avec `Transform.translate` pour que la pointe soit au centre optique de la map.

---

## Styles carte Dreba (principes JSON)

**Light**

- `landscape.geometry` ≈ `#F7F4EE` (sable très léger, pas cream marketing)
- `road.geometry` ≈ `#FFFFFF` / stroke `#D8D0C4`
- `water` ≈ `#C5D9E3`
- Labels POI / business **on** (Niamey landmarks)
- Masquer uniquement le bruit inutile (`poi.business` icons si trop dense, garder labels)

**Dark**

- Fond `#121212` / `#1A1A1A`
- Routes `#2A2A2A` stroke `#3A3A3A`
- Labels `#B0B0B0`
- POI labels on

**Economy**

- Moins de features stylées ; routes + landscape + water seulement ; labels routes on.

---

## Fluidité caméra (contrat comportement)

Conserver :

1. Pan utilisateur → `_hasUserManuallyMovedMap = true`
2. Programmatic move → `_suppressCameraIdle` / ignore next move-started
3. Idle → geocode centre si destination non lockée
4. Sélection suggestion → lock coords + move programmatique
5. `MapBounds.containsPosition` avant snackbar / accept

Ne pas « améliorer » en retirant ces garde-fous.

---

## Comparatif leviers vs Uber / Lyft / Bolt

| Leviers | Uber/Bolt typique | Dreba cible |
|---------|-------------------|-------------|
| Feedback accuracy | Souvent caché | Halo + teinte |
| Web GPS | Secondaire | First-class + proxy |
| Raffinement pendant search | Variable | Actif étape 1 |
| Ancrage pin | Variable | Teardrop tip = truth |
| Style | Gris neutre global | Or taxi + POI locaux |
| Adresses | Places fort | Places + geocode + Nominatim fallback Niamey |

---

## Permissions plateforme (rappel)

**Android** : `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` ; background seulement si disclosure Play + besoin chauffeur.

**iOS** : `NSLocationWhenInUseUsageDescription` (+ Always si background chauffeur) ; `GMSApiKey`.

**Web** : HTTPS / localhost ; permission navigateur ; Maps JS `libraries=places,geometry`.

---

## Tests manuels prioritaires

1. Étape 1 réservation : « Ma position » → point bleu + halo ; accuracy s’améliore sans bouger la carte.
2. Pan pin destination → adresse se met à jour (debounce).
3. Suggestion Places → lock coords, pin ne dérive plus.
4. Web : reverse geocode fonctionne (pas d’erreur CORS).
5. Dark / light : style Dreba, pins lisibles.
6. Publication course : lat/lng pickup/destination inchangés fonctionnellement.
