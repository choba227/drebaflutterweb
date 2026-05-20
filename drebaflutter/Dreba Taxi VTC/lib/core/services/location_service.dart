import 'dart:convert';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../config/google_maps_config.dart';

class LocationService {
  static const Duration _timeout = Duration(seconds: 5);

  /// Centre Niamey — repli web si la géolocalisation est refusée ou indisponible.
  static const double fallbackLatitude = 13.5127;
  static const double fallbackLongitude = 2.1124;

  /// Cache de la dernière position utilisée (accueil, réservation, etc.) pour affichage immédiat au retour.
  static Position? _cachedPosition;
  static Position? get cachedPosition => _cachedPosition;

  /// Dernière position connue (cache), retournée immédiatement si disponible.
  static Future<Position?> getLastKnownPosition() async {
    try {
      final pos = await Geolocator.getLastKnownPosition();
      if (pos != null) _cachedPosition = pos;
      return pos;
    } catch (_) {
      return null;
    }
  }

  static Future<Position?> getCurrentPosition() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return null;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return null;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return null;
    }

    // Précision maximale (visée 5–8 m) : best. TimeLimit court pour ne pas bloquer l’UI.
    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.best,
      timeLimit: Duration(seconds: 10),
    );
    Position pos = await Geolocator.getCurrentPosition(
      locationSettings: locationSettings,
    );
    if (pos.accuracy > 15) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      const retrySettings = LocationSettings(
        accuracy: LocationAccuracy.best,
        timeLimit: Duration(seconds: 8),
      );
      final retry = await Geolocator.getCurrentPosition(
        locationSettings: retrySettings,
      );
      if (retry.accuracy < pos.accuracy) pos = retry;
    }
    _cachedPosition = pos;
    return pos;
  }

  /// Retourne la région de l'utilisateur (ex. "Niamey, Niger", "Maradi, Niger") pour l'affichage sur la home.
  /// Retourne null si le géocodage échoue (fallback côté appelant).
  static Future<String?> getRegionFromCoordinates(
    double latitude,
    double longitude,
  ) async {
    try {
      final result = await _getGoogleGeocodeFirstResult(latitude, longitude);
      if (result != null) {
        final region = _buildRegionFromResult(result);
        if (region != null && region.isNotEmpty) return region;
      }
    } catch (_) {}
    return null;
  }

  /// Adresse lisible (quartier, lieu, ville) sans code Plus — pour résa, historique, chauffeur.
  /// Ex. "Yantala, Niamey" ou "Samira Boutique, Bobiel ou "Rond Point Village de la Francophonie".
  /// Ne modifie que le libellé affiché : la navigation et le matching utilisent toujours
  /// les coordonnées (lat/lng) stockées dans pickupLocation/destinationLocation.
  static Future<String> getAddressFromCoordinates(
    double latitude,
    double longitude,
  ) async {
    try {
      final result = await _getGoogleGeocodeFirstResult(latitude, longitude);
      if (result != null) {
        final readable = _buildReadableAddressFromResult(result);
        if (readable.isNotEmpty) return readable;
      }
    } catch (_) {}

    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(
        latitude,
        longitude,
      );
      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        final parts = <String>[];
        if (place.subLocality != null && place.subLocality!.isNotEmpty) {
          parts.add(place.subLocality!);
        }
        if (place.locality != null && place.locality!.isNotEmpty) {
          parts.add(place.locality!);
        }
        if (place.street != null && place.street!.isNotEmpty && parts.length < 2) {
          parts.add(place.street!);
        }
        if (parts.isEmpty && place.locality != null) {
          parts.add(place.locality!);
        }
        if (parts.isNotEmpty) {
          return parts.join(', ');
        }
        return '${place.street}, ${place.locality}, ${place.country}';
      }
      return 'Adresse non trouvée';
    } catch (_) {
      return 'Erreur de géocodage';
    }
  }

  static Future<Map<String, dynamic>?> _getGoogleGeocodeFirstResult(
    double latitude,
    double longitude,
  ) async {
    final uri = Uri.https(
      GoogleMapsConfig.directionsHost,
      GoogleMapsConfig.geocodePath,
      {
        'latlng': '$latitude,$longitude',
        'key': GoogleMapsConfig.apiKey,
        'language': 'fr',
        'region': 'ne',
      },
    );
    final response = await http.get(uri).timeout(_timeout);
    if (response.statusCode != 200) return null;
    final data = json.decode(response.body) as Map<String, dynamic>;
    if (data['status'] != 'OK') return null;
    final results = (data['results'] as List?) ?? [];
    if (results.isEmpty) return null;
    return results.first as Map<String, dynamic>;
  }

  static String? _getComponent(
    Map<String, dynamic> result,
    List<String> types,
  ) {
    final components = result['address_components'] as List? ?? [];
    for (final c in components) {
      final map = c as Map<String, dynamic>;
      final t = map['types'] as List? ?? [];
      if (types.any((type) => t.contains(type))) {
        final name = map['long_name']?.toString();
        if (name != null && name.trim().isNotEmpty) return name.trim();
      }
    }
    return null;
  }

  /// Région : "Ville, Pays" (ex. Niamey, Niger).
  static String? _buildRegionFromResult(Map<String, dynamic> result) {
    final locality = _getComponent(result, ['locality']);
    final admin1 = _getComponent(result, ['administrative_area_level_1']);
    final country = _getComponent(result, ['country']);
    final city = locality ?? admin1;
    if (city != null && country != null) return '$city, $country';
    if (country != null) return country;
    return null;
  }

  /// Adresse lisible : quartier, lieu business, rue, ville (sans code Plus).
  static String _buildReadableAddressFromResult(Map<String, dynamic> result) {
    final formatted = result['formatted_address']?.toString() ?? '';

    final establishment = _getComponent(result, ['establishment']);
    final premise = _getComponent(result, ['premise']);
    final sublocality = _getComponent(result, ['sublocality', 'sublocality_level_1']);
    final neighborhood = _getComponent(result, ['neighborhood']);
    final route = _getComponent(result, ['route']);
    final streetNumber = _getComponent(result, ['street_number']);
    final locality = _getComponent(result, ['locality']);
    final admin1 = _getComponent(result, ['administrative_area_level_1']);

    final parts = <String>[];
    if (establishment != null && establishment.isNotEmpty) {
      parts.add(establishment);
    } else if (premise != null && premise.isNotEmpty) {
      parts.add(premise);
    }
    final quartier = sublocality ?? neighborhood;
    if (quartier != null && quartier.isNotEmpty && !parts.contains(quartier)) {
      parts.add(quartier);
    }
    if (route != null && route.isNotEmpty) {
      parts.add(streetNumber != null ? '$streetNumber $route' : route);
    }
    final ville = locality ?? admin1;
    if (ville != null && ville.isNotEmpty) {
      parts.add(ville);
    }

    if (parts.isNotEmpty) {
      return parts.join(', ');
    }

    final stripped = _stripPlusCodeFromFormatted(formatted);
    if (stripped.isNotEmpty) return stripped;
    return formatted;
  }

  static final RegExp _plusCodePattern = RegExp(r'[A-Z0-9]{4,}\+[A-Z0-9]{2,}');

  static String _stripPlusCodeFromFormatted(String formatted) {
    if (formatted.isEmpty) return '';
    final parts = formatted.split(',').map((s) => s.trim()).toList();
    final filtered = parts.where((p) => p.isNotEmpty && !_plusCodePattern.hasMatch(p)).toList();
    if (filtered.isEmpty) return '';
    return filtered.join(', ');
  }

  /// Utilisé par AddressSearchService pour afficher des adresses lisibles (quartier, lieu, ville).
  static String buildReadableAddressFromGoogleResult(Map<String, dynamic> result) {
    final built = _buildReadableAddressFromResult(result);
    if (built.isNotEmpty) return built;
    final formatted = result['formatted_address']?.toString() ?? '';
    return _stripPlusCodeFromFormatted(formatted).isEmpty ? formatted : _stripPlusCodeFromFormatted(formatted);
  }

  static Future<Position?> getCoordinatesFromAddress(String address) async {
    try {
      List<Location> locations = await locationFromAddress(address);
      if (locations.isNotEmpty) {
        return Position(
          latitude: locations[0].latitude,
          longitude: locations[0].longitude,
          timestamp: DateTime.now(),
          accuracy: 0,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        );
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  static double calculateDistance(
    double startLatitude,
    double startLongitude,
    double endLatitude,
    double endLongitude,
  ) {
    return Geolocator.distanceBetween(
      startLatitude,
      startLongitude,
      endLatitude,
      endLongitude,
    );
  }

  static Stream<Position> getPositionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10, // Update every 10 meters
      ),
    );
  }
}
