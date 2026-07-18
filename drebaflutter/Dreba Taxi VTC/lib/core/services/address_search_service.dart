import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/foundation.dart' as foundation;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:geocoding/geocoding.dart';
import 'package:http/http.dart' as http;

import '../constants/map_bounds.dart';
import '../config/google_maps_config.dart';
import 'location_service.dart';

class AddressSearchService {
  static Uri _webProxyUri(String path, Map<String, String> query) {
    final base = Uri.base;
    return base.replace(path: path, queryParameters: query);
  }

  static Future<Map<String, dynamic>?> _getJsonFromProxy(
    String path,
    Map<String, String> query,
  ) async {
    try {
      final uri = _webProxyUri(path, query);
      final response = await http.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      return json.decode(response.body) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('Proxy $path: $e');
      return null;
    }
  }
  /// Résout la meilleure correspondance Google pour une adresse tapée (sans sélection explicite).
  static Future<AddressSuggestion?> resolveBestMatch(String query) async {
    final clean = query.trim();
    if (clean.length < 2) return null;
    if (clean.toLowerCase() == 'ma position') return null;

    final results = await searchAddresses(clean);
    if (results.isEmpty) return null;

    final normalizedQuery = _normalizeForSearch(clean);
    AddressSuggestion? best;
    var bestScore = -1;

    for (final suggestion in results) {
      final address = _normalizeForSearch(suggestion.address);
      final street = _normalizeForSearch(suggestion.street);
      var score = 0;
      if (street == normalizedQuery || address == normalizedQuery) {
        score = 200;
      } else if (street.startsWith(normalizedQuery) ||
          address.startsWith(normalizedQuery)) {
        score = 150;
      } else if (address.contains(normalizedQuery)) {
        score = 100;
      } else {
        score = 50;
      }
      if (score > bestScore) {
        bestScore = score;
        best = suggestion;
      }
    }

    return best ?? results.first;
  }

  /// Recherche d'adresses hybride : Google Geocoding (prioritaire) + Nominatim + géocodage local
  static Future<List<AddressSuggestion>> searchAddresses(String query) async {
    if (query.trim().isEmpty || query.trim().length < 2) {
      return [];
    }

    final cleanQuery = query.trim();
    final queryLower = cleanQuery.toLowerCase();

    // Ignorer les recherches pour "Ma position" et ses variantes
    if (queryLower == 'ma position' ||
        queryLower.startsWith('ma positi') ||
        queryLower == 'ma pos' ||
        queryLower == 'ma po') {
      return [];
    }

    final suggestions = <AddressSuggestion>[];

    try {
      // PRIORITÉ 1: Google Places Autocomplete (business, lieux, places)
      List<AddressSuggestion> googlePlacesResults = [];
      try {
        googlePlacesResults = await _searchGooglePlacesAutocomplete(cleanQuery);
      } catch (e) {
        debugPrint('Erreur Google Places Autocomplete: $e');
      }

      // PRIORITÉ 2: Google Geocoding API (cohérent avec Google Maps)
      List<AddressSuggestion> googleGeocodeResults = [];
      try {
        googleGeocodeResults = await _searchGoogleGeocode(cleanQuery);
      } catch (e) {
        debugPrint('Erreur Google Geocoding, fallback Nominatim: $e');
      }

      final mergedGoogleResults = mergeAndRankSuggestions(
        query: cleanQuery,
        primary: googlePlacesResults,
        secondary: googleGeocodeResults,
      );
      if (mergedGoogleResults.isNotEmpty) {
        return mergedGoogleResults.take(5).toList();
      }

      // PRIORITÉ 3: Utiliser Nominatim pour des suggestions rapides et précises
      try {
        final nominatimResults = await _searchNominatim(cleanQuery);
        if (nominatimResults.isNotEmpty) {
          return nominatimResults.take(5).toList();
        }
      } catch (e) {
        // Ignorer silencieusement les erreurs Nominatim (souvent timeout sur web)
        if (foundation.kDebugMode) {
          debugPrint('Erreur Nominatim, fallback sur géocodage local: $e');
        }
      }

      // PRIORITÉ 4: Liste de quartiers/lieux/business connus de Niamey pour suggestions rapides
      final knownPlaces = _getKnownPlacesInNiamey();
      for (var place in knownPlaces) {
        if (place.toLowerCase().contains(queryLower)) {
          try {
            List<Location> locations = await locationFromAddress(
              '$place, Niamey, Niger',
            ).timeout(const Duration(seconds: 3));

            if (locations.isNotEmpty) {
              final location = locations[0];
              if (MapBounds.contains(location.latitude, location.longitude)) {
                try {
                  List<Placemark> placemarks = await placemarkFromCoordinates(
                    location.latitude,
                    location.longitude,
                  ).timeout(const Duration(seconds: 2));

                  if (placemarks.isNotEmpty) {
                    final placemark = placemarks[0];
                    final address = _formatAddress(placemark);

                    if (!suggestions.any((s) =>
                        s.latitude == location.latitude &&
                        s.longitude == location.longitude)) {
                      suggestions.add(AddressSuggestion(
                        address: address,
                        latitude: location.latitude,
                        longitude: location.longitude,
                        street: placemark.street ?? '',
                        locality: placemark.locality ?? '',
                        subLocality: placemark.subLocality ?? '',
                      ));
                    }
                  }
                } catch (e) {
                  // Utiliser les coordonnées même si le géocodage inverse échoue
                  if (!suggestions.any((s) =>
                      s.latitude == location.latitude &&
                      s.longitude == location.longitude)) {
                    suggestions.add(AddressSuggestion(
                      address: place,
                      latitude: location.latitude,
                      longitude: location.longitude,
                      street: place,
                      locality: 'Niamey',
                      subLocality: '',
                    ));
                  }
                }
              }
            }
          } catch (e) {
            continue;
          }
        }
      }

      // Si on a déjà des suggestions, les retourner
      if (suggestions.isNotEmpty) {
        return suggestions.take(5).toList();
      }

      // Sinon, essayer la recherche standard avec "Niamey, Niger"
      try {
        List<Location> locations = await locationFromAddress(
          '$cleanQuery, Niamey, Niger',
        ).timeout(const Duration(seconds: 5));

        for (var location in locations) {
          if (MapBounds.contains(location.latitude, location.longitude)) {
            try {
              List<Placemark> placemarks = await placemarkFromCoordinates(
                location.latitude,
                location.longitude,
              ).timeout(const Duration(seconds: 3));

              if (placemarks.isNotEmpty) {
                final placemark = placemarks[0];
                final address = _formatAddress(placemark);

                if (!suggestions.any((s) =>
                    s.latitude == location.latitude &&
                    s.longitude == location.longitude)) {
                  suggestions.add(AddressSuggestion(
                    address: address,
                    latitude: location.latitude,
                    longitude: location.longitude,
                    street: placemark.street ?? '',
                    locality: placemark.locality ?? '',
                    subLocality: placemark.subLocality ?? '',
                  ));
                }
              }
            } catch (e) {
              // Utiliser les coordonnées même si le géocodage inverse échoue
              if (!suggestions.any((s) =>
                  s.latitude == location.latitude &&
                  s.longitude == location.longitude)) {
                suggestions.add(AddressSuggestion(
                  address: cleanQuery,
                  latitude: location.latitude,
                  longitude: location.longitude,
                  street: cleanQuery,
                  locality: 'Niamey',
                  subLocality: '',
                ));
              }
            }
          }
        }
      } catch (e) {
        // Si la recherche échoue, essayer sans "Niamey, Niger"
        try {
          List<Location> locations = await locationFromAddress(
            cleanQuery,
          ).timeout(const Duration(seconds: 5));

          for (var location in locations) {
            if (MapBounds.contains(location.latitude, location.longitude)) {
              if (!suggestions.any((s) =>
                  s.latitude == location.latitude &&
                  s.longitude == location.longitude)) {
                try {
                  List<Placemark> placemarks = await placemarkFromCoordinates(
                    location.latitude,
                    location.longitude,
                  ).timeout(const Duration(seconds: 2));

                  if (placemarks.isNotEmpty) {
                    final placemark = placemarks[0];
                    suggestions.add(AddressSuggestion(
                      address: _formatAddress(placemark),
                      latitude: location.latitude,
                      longitude: location.longitude,
                      street: placemark.street ?? '',
                      locality: placemark.locality ?? '',
                      subLocality: placemark.subLocality ?? '',
                    ));
                  } else {
                    suggestions.add(AddressSuggestion(
                      address: cleanQuery,
                      latitude: location.latitude,
                      longitude: location.longitude,
                      street: cleanQuery,
                      locality: 'Niamey',
                      subLocality: '',
                    ));
                  }
                } catch (e) {
                  suggestions.add(AddressSuggestion(
                    address: cleanQuery,
                    latitude: location.latitude,
                    longitude: location.longitude,
                    street: cleanQuery,
                    locality: 'Niamey',
                    subLocality: '',
                  ));
                }
              }
            }
          }
        } catch (e) {
          // Retourner les suggestions déjà trouvées
        }
      }

      return suggestions.take(5).toList();
    } catch (e) {
      return suggestions.take(5).toList();
    }
  }

  /// Liste de quartiers et lieux connus de Niamey
  static List<String> _getKnownPlacesInNiamey() {
    return [
      'Aéroport International Diori Hamani',
      'Place de la Concertation',
      'Grande Mosquée',
      'Marché Central',
      'Stade Général Seyni Kountché',
      'Palais des Congrès',
      'Université Abdou Moumouni',
      'Hôpital National',
      'Clinique Magori',
      'Clinique Gamkalley',
      'Hôpital Lamordé',
      'Gare Routière',
      'Terminal Routier',
      'Grand Marché de Niamey',
      'Marché Katako',
      'Marché Wadata',
      'Petit Marché',
      'Rond-point Kennedy',
      'Rond-point Escadrille',
      'Rond-point Harobanda',
      'Grand Hôtel de Niamey',
      'Noom Hotel Niamey',
      'Radisson Blu Hotel Niamey',
      'Bravia Hotel Niamey',
      'Gaweye Hotel',
      'Stade Municipal',
      'Institut Français du Niger',
      'Musée National Boubou Hama',
      'Palais présidentiel',
      'Banque Atlantique',
      'Ecobank',
      'BOA Niamey',
      'Orabank',
      'SONIDEP',
      'Total Energies',
      'Niger Telecoms',
      'Plateau',
      'Yantala',
      'Lazaret',
      'Gamkallé',
      'Kouara Kano',
      'Katako',
      'Wadata',
      'Kalley',
      'Banifandou',
      'Banifandou',
      'Banizoumbou',
      'Boukoki',
      'Cité Caisse',
      'Cité des Ministres',
      'Cité des ONG',
      'Cité Fayçal',
      'Cité Sonara',
      'Dar Es Salam',
      'Djamadjé',
      'Gorou Banda',
      'Issa Beri',
      'Kongou',
      'Koré',
      'Kouara Kano',
      'Lazaret',
      'Maourey',
      'Nassara',
      'Niger Sépia',
      'Niamey 2000',
      'PK 10',
      'PK 12',
      'PK 15',
      'PK 18',
      'PK 25',
      'PK 30',
      'Saga',
      'Talladjé',
      'Tondibia',
      'Yantala',
      'Zongo',
    ];
  }

  static const String _placesAutocompletePath =
      '/maps/api/place/autocomplete/json';

  /// Recherche via Google Places Autocomplete pour capter business/lieux/places.
  static Future<List<AddressSuggestion>> _searchGooglePlacesAutocomplete(
    String query,
  ) async {
    Map<String, dynamic>? data;
    if (kIsWeb) {
      data = await _getJsonFromProxy('/api/places-autocomplete', {
        'input': query,
        'language': 'fr',
        'components': 'country:ne',
        'location': '13.5137,2.1098',
        'radius': '35000',
        // Biais fort Niamey sans couper les lieux utiles en bordure.
        'strictbounds': 'false',
      });
    } else {
      final uri = Uri.https(
        GoogleMapsConfig.directionsHost,
        _placesAutocompletePath,
        {
          'input': query,
          'key': GoogleMapsConfig.apiKey,
          'language': 'fr',
          'components': 'country:ne',
          'location': '13.5137,2.1098',
          'radius': '35000',
          'strictbounds': 'false',
        },
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return [];
      data = json.decode(response.body) as Map<String, dynamic>;
    }
    if (data == null) return [];

    final status = data['status']?.toString() ?? '';
    if (status != 'OK' && status != 'ZERO_RESULTS') {
      return [];
    }

    final predictions = (data['predictions'] as List?) ?? [];
    // Max 3 résolutions geocode (coût / perf) — precision via resolve place_id.
    final top = predictions.take(3).toList();
    final resolved = await Future.wait(top.map((prediction) async {
      final placeId = prediction['place_id']?.toString() ?? '';
      if (placeId.isEmpty) return null;
      final coords = await _resolveGooglePlaceCoordinates(placeId);
      if (coords == null) return null;
      final lat = coords.$1;
      final lng = coords.$2;
      if (!MapBounds.contains(lat, lng)) return null;

      final description = prediction['description']?.toString().trim() ?? '';
      final structured =
          prediction['structured_formatting'] as Map<String, dynamic>?;
      final mainText = structured?['main_text']?.toString().trim() ?? '';
      final secondaryText =
          structured?['secondary_text']?.toString().trim() ?? '';
      final composedAddress = description.isNotEmpty
          ? description
          : [mainText, secondaryText].where((s) => s.isNotEmpty).join(', ');

      return AddressSuggestion(
        address: composedAddress.isNotEmpty ? composedAddress : query,
        latitude: lat,
        longitude: lng,
        street: mainText.isNotEmpty ? mainText : composedAddress,
        locality: _extractLocalityFromPrediction(secondaryText),
        subLocality: _extractSubLocalityFromPrediction(secondaryText),
      );
    }));

    return resolved.whereType<AddressSuggestion>().toList();
  }

  static Future<(double, double)?> _resolveGooglePlaceCoordinates(
    String placeId,
  ) async {
    try {
      Map<String, dynamic>? data;
      if (kIsWeb) {
        data = await _getJsonFromProxy('/api/geocode', {
          'place_id': placeId,
          'language': 'fr',
          'region': 'ne',
        });
      } else {
        final uri = Uri.https(
          GoogleMapsConfig.directionsHost,
          GoogleMapsConfig.geocodePath,
          {
            'place_id': placeId,
            'key': GoogleMapsConfig.apiKey,
            'language': 'fr',
            'region': 'ne',
          },
        );
        final response = await http.get(uri).timeout(const Duration(seconds: 5));
        if (response.statusCode != 200) return null;
        data = json.decode(response.body) as Map<String, dynamic>;
      }
      if (data == null) return null;
      if (data['status'] != 'OK') return null;
      final results = (data['results'] as List?) ?? [];
      if (results.isEmpty) return null;
      final first = results.first as Map<String, dynamic>;
      final geometry = first['geometry'] as Map<String, dynamic>?;
      final location = geometry?['location'] as Map<String, dynamic>?;
      final lat = (location?['lat'] as num?)?.toDouble();
      final lng = (location?['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;
      return (lat, lng);
    } catch (_) {
      return null;
    }
  }

  static String _extractLocalityFromPrediction(String secondaryText) {
    if (secondaryText.trim().isEmpty) return 'Niamey';
    final parts = secondaryText.split(',').map((e) => e.trim()).toList();
    for (final p in parts) {
      final n = _normalizeForSearch(p);
      if (n.contains('niamey')) return 'Niamey';
    }
    return parts.isNotEmpty ? parts.first : 'Niamey';
  }

  static String _extractSubLocalityFromPrediction(String secondaryText) {
    if (secondaryText.trim().isEmpty) return '';
    final parts = secondaryText.split(',').map((e) => e.trim()).toList();
    return parts.isNotEmpty ? parts.first : '';
  }

  @visibleForTesting
  static List<AddressSuggestion> mergeAndRankSuggestions({
    required String query,
    required List<AddressSuggestion> primary,
    required List<AddressSuggestion> secondary,
  }) {
    final normalizedQuery = _normalizeForSearch(query);
    if (normalizedQuery.isEmpty) {
      return [...primary, ...secondary];
    }

    final byKey = <String, _RankedSuggestion>{};
    var ordinal = 0;

    void addSuggestions(List<AddressSuggestion> list,
        {required int sourceBoost}) {
      for (final s in list) {
        final key = _dedupKey(s);
        final score = _computeSuggestionScore(
          query: normalizedQuery,
          suggestion: s,
          sourceBoost: sourceBoost,
        );
        final ranked = _RankedSuggestion(
          suggestion: s,
          score: score,
          ordinal: ordinal++,
        );
        final existing = byKey[key];
        if (existing == null || ranked.score > existing.score) {
          byKey[key] = ranked;
        }
      }
    }

    addSuggestions(primary, sourceBoost: 20);
    addSuggestions(secondary, sourceBoost: 0);

    final ranked = byKey.values.toList()
      ..sort((a, b) {
        final scoreCmp = b.score.compareTo(a.score);
        if (scoreCmp != 0) return scoreCmp;
        return a.ordinal.compareTo(b.ordinal);
      });

    return ranked.map((e) => e.suggestion).toList();
  }

  static String _dedupKey(AddressSuggestion s) {
    final lat = s.latitude.toStringAsFixed(5);
    final lng = s.longitude.toStringAsFixed(5);
    return '$lat|$lng';
  }

  static int _computeSuggestionScore({
    required String query,
    required AddressSuggestion suggestion,
    required int sourceBoost,
  }) {
    final address = _normalizeForSearch(suggestion.address);
    final street = _normalizeForSearch(suggestion.street);
    final locality = _normalizeForSearch(suggestion.locality);
    final subLocality = _normalizeForSearch(suggestion.subLocality);
    final combined = '$address $street $locality $subLocality';
    var score = sourceBoost;

    if (street.startsWith(query) || address.startsWith(query)) {
      score += 120;
    } else if (combined.contains(' $query')) {
      score += 90;
    } else if (combined.contains(query)) {
      score += 60;
    }

    if (_looksLikeBusinessOrPlace(combined)) {
      score += 25;
    }
    if (locality.contains('niamey') || combined.contains('niamey')) {
      score += 10;
    }
    // Léger bonus aux intitulés plus concis.
    score += (80 - suggestion.address.length.clamp(0, 80));
    return score;
  }

  static bool _looksLikeBusinessOrPlace(String combined) {
    const tokens = [
      'hotel',
      'hôtel',
      'restaurant',
      'marche',
      'marché',
      'mosquee',
      'mosquée',
      'aeroport',
      'aéroport',
      'gare',
      'stade',
      'universite',
      'université',
      'hopital',
      'hôpital',
      'clinique',
      'banque',
      'station',
      'rond point',
      'palais',
      'musee',
      'musée',
      'centre',
      'mall',
    ];
    for (final t in tokens) {
      if (combined.contains(t)) return true;
    }
    return false;
  }

  static String _normalizeForSearch(String value) {
    final lower = value.toLowerCase().trim();
    return lower
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('ë', 'e')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ä', 'a')
        .replaceAll('ô', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('û', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('î', 'i')
        .replaceAll('ï', 'i')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Recherche via Google Geocoding API (prioritaire)
  static Future<List<AddressSuggestion>> _searchGoogleGeocode(
      String query) async {
    Map<String, dynamic>? data;
    // Bounds Niamey pour biaiser le geocode (meilleure précision locale).
    final bounds =
        '${MapBounds.minLat},${MapBounds.minLng}|${MapBounds.maxLat},${MapBounds.maxLng}';
    if (kIsWeb) {
      data = await _getJsonFromProxy('/api/geocode', {
        'address': query,
        'language': 'fr',
        'region': 'ne',
        'components': 'country:ne',
        'bounds': bounds,
      });
    } else {
      final uri = Uri.https(
        GoogleMapsConfig.directionsHost,
        GoogleMapsConfig.geocodePath,
        {
          'address': query,
          'key': GoogleMapsConfig.apiKey,
          'language': 'fr',
          'region': 'ne',
          'components': 'country:ne',
          'bounds': bounds,
        },
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return [];
      data = json.decode(response.body) as Map<String, dynamic>;
    }
    if (data == null) return [];
    if (data['status'] != 'OK') return [];

    final results = (data['results'] as List?) ?? [];
    final suggestions = <AddressSuggestion>[];
    final seenKeys = <String>{};

    void tryAdd(Map<String, dynamic> resultMap) {
      final geometry = resultMap['geometry'] as Map<String, dynamic>?;
      final location = geometry?['location'] as Map<String, dynamic>?;
      if (location == null) return;
      final lat = (location['lat'] as num?)?.toDouble();
      final lng = (location['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return;
      if (!MapBounds.contains(lat, lng)) return;
      final key = '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}';
      if (!seenKeys.add(key)) return;
      final address =
          LocationService.buildReadableAddressFromGoogleResult(resultMap);
      suggestions.add(AddressSuggestion(
        address: address.isNotEmpty ? address : query,
        latitude: lat,
        longitude: lng,
        street: address.isNotEmpty ? address : query,
        locality: 'Niamey',
        subLocality: '',
      ));
    }

    // ROOFTOP / RANGE d'abord, puis le reste (précision adresse).
    final best = LocationService.pickBestGeocodeResult(results);
    if (best != null) tryAdd(best);
    for (final result in results) {
      if (result is Map) tryAdd(Map<String, dynamic>.from(result));
      if (suggestions.length >= 5) break;
    }

    return suggestions;
  }

  /// Recherche via Nominatim (aligné avec la version web)
  static Future<List<AddressSuggestion>> _searchNominatim(String query) async {
    try {
      // Ignorer les recherches trop courtes ou pour "Ma position"
      final cleanQuery = query.trim();
      if (cleanQuery.length < 2 ||
          cleanQuery.toLowerCase().startsWith('ma positi')) {
        return [];
      }

      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search?format=json&addressdetails=1&limit=5&countrycodes=ne&q=${Uri.encodeComponent(cleanQuery)}',
      );

      final response = await http.get(
        url,
        headers: {
          'User-Agent': 'DrebaVTC/1.0',
          'Accept-Language': 'fr',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final List<dynamic> results = json.decode(response.body);
        final suggestions = <AddressSuggestion>[];

        for (final result in results) {
          final lat = double.tryParse(result['lat']?.toString() ?? '');
          final lon = double.tryParse(result['lon']?.toString() ?? '');

          if (lat == null || lon == null) continue;

          // Vérifier que c'est dans Niamey
          if (MapBounds.contains(lat, lon)) {
            final displayName = result['display_name']?.toString() ?? '';
            final addressParts = displayName.split(',');
            final mainLabel =
                addressParts.isNotEmpty ? addressParts[0].trim() : displayName;

            final address = result['address'];
            final street = address?['road']?.toString() ??
                address?['street']?.toString() ??
                '';
            final locality = address?['city']?.toString() ??
                address?['town']?.toString() ??
                address?['village']?.toString() ??
                'Niamey';
            final subLocality = address?['suburb']?.toString() ??
                address?['neighbourhood']?.toString() ??
                '';

            suggestions.add(AddressSuggestion(
              address: displayName.isNotEmpty ? displayName : mainLabel,
              latitude: lat,
              longitude: lon,
              street: street.isNotEmpty ? street : mainLabel,
              locality: locality.isNotEmpty ? locality : 'Niamey',
              subLocality: subLocality,
            ));
          }
        }

        return suggestions;
      }
    } catch (e) {
      // Ignorer silencieusement les erreurs (timeout fréquent sur web)
      if (foundation.kDebugMode) {
        debugPrint('Erreur recherche Nominatim: $e');
      }
    }

    return [];
  }

  static String _formatAddress(Placemark placemark) {
    final parts = <String>[];

    if (placemark.street != null && placemark.street!.isNotEmpty) {
      parts.add(placemark.street!);
    }
    if (placemark.subLocality != null && placemark.subLocality!.isNotEmpty) {
      parts.add(placemark.subLocality!);
    }
    if (placemark.locality != null && placemark.locality!.isNotEmpty) {
      parts.add(placemark.locality!);
    }

    return parts.isNotEmpty ? parts.join(', ') : 'Adresse non disponible';
  }
}

class AddressSuggestion {
  final String address;
  final double latitude;
  final double longitude;
  final String street;
  final String locality;
  final String subLocality;

  AddressSuggestion({
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.street,
    required this.locality,
    required this.subLocality,
  });
}

class _RankedSuggestion {
  final AddressSuggestion suggestion;
  final int score;
  final int ordinal;

  _RankedSuggestion({
    required this.suggestion,
    required this.score,
    required this.ordinal,
  });
}
