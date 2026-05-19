# Intégration SerpApi (Optionnel)

Si vous souhaitez utiliser SerpApi pour des fonctionnalités complémentaires (recherche de lieux, informations d'entreprises, etc.), voici comment l'intégrer.

## ⚠️ Important

SerpApi **ne remplace pas** Google Maps API pour l'affichage des cartes. Vous devez toujours avoir une clé Google Maps pour `google_maps_flutter`.

## Cas d'Usage Possibles avec SerpApi

1. **Recherche de lieux** : Trouver des restaurants, hôtels, etc.
2. **Informations d'entreprises** : Horaires, avis, coordonnées
3. **Recherche d'adresses** : Alternative au géocodage Google
4. **Avis et reviews** : Collecter des avis Google Maps

## Installation

Ajoutez la dépendance HTTP dans `pubspec.yaml` (déjà présent) :

```yaml
dependencies:
  http: ^1.1.2
```

## Créer un Service SerpApi

Créez `lib/core/services/serpapi_service.dart` :

```dart
import 'package:http/http.dart' as http;
import 'dart:convert';

class SerpApiService {
  // Remplacez par votre clé API SerpApi
  static const String _apiKey = 'VOTRE_CLE_SERPAPI';
  static const String _baseUrl = 'https://serpapi.com/search.json';

  /// Recherche Google Maps
  static Future<Map<String, dynamic>?> searchPlaces({
    required String query,
    double? latitude,
    double? longitude,
    int? radius,
  }) async {
    try {
      final Map<String, String> params = {
        'engine': 'google_maps',
        'api_key': _apiKey,
        'q': query,
        'type': 'search',
      };

      if (latitude != null && longitude != null) {
        params['ll'] = '@$latitude,$longitude,15z';
      }

      if (radius != null) {
        params['radius'] = radius.toString();
      }

      final uri = Uri.parse(_baseUrl).replace(queryParameters: params);
      final response = await http.get(uri);

      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      }

      return null;
    } catch (e) {
      print('Erreur SerpApi: $e');
      return null;
    }
  }

  /// Obtenir les détails d'un lieu
  static Future<Map<String, dynamic>?> getPlaceDetails({
    required String placeId,
  }) async {
    try {
      final params = {
        'engine': 'google_maps',
        'api_key': _apiKey,
        'data_id': placeId,
      };

      final uri = Uri.parse(_baseUrl).replace(queryParameters: params);
      final response = await http.get(uri);

      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      }

      return null;
    } catch (e) {
      print('Erreur SerpApi: $e');
      return null;
    }
  }
}
```

## Utilisation

```dart
// Rechercher des lieux
final results = await SerpApiService.searchPlaces(
  query: 'Restaurant Niamey',
  latitude: 13.5127,
  longitude: 2.1124,
  radius: 5000, // 5km
);

// Obtenir les détails d'un lieu
final details = await SerpApiService.getPlaceDetails(
  placeId: '0x1234567890abcdef',
);
```

## Documentation SerpApi

- [Documentation Google Maps API](https://serpapi.com/google-maps-api)
- [Documentation générale](https://serpapi.com/search-api)
- [Pricing](https://serpapi.com/pricing)

## Note

Cette intégration est **optionnelle**. L'application fonctionne parfaitement avec uniquement Google Maps API pour l'affichage des cartes et le géocodage.
