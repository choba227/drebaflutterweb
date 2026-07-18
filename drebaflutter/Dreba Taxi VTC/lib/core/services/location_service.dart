import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../config/google_maps_config.dart';

/// Modes de précision GPS — settings plateforme adaptés (Android / iOS / Web).
enum LocationPrecisionMode {
  /// Fix rapide (warm start, last-known acceptable).
  quick,

  /// Pickup / « Ma position » — précision maximale.
  booking,

  /// Course active / suivi — stream haute précision.
  tracking,
}

class LocationService {
  static const Duration _timeout = Duration(seconds: 5);

  /// Seuils alignés skill navigation-inapp-precision-maps-vtc.
  static const double goodAccuracyMeters = 10.0;
  static const double retryAccuracyMeters = 15.0;

  /// Centre Niamey — repli web si la géolocalisation est refusée ou indisponible.
  static const double fallbackLatitude = 13.5127;
  static const double fallbackLongitude = 2.1124;

  /// Cache de la dernière position utilisée (accueil, réservation, etc.) pour affichage immédiat au retour.
  static Position? _cachedPosition;
  static Position? get cachedPosition => _cachedPosition;

  /// Settings GPS plateforme-spécifiques (bestForNavigation + WebSettings frais).
  /// [indefinite] : pas de timeLimit (streams de position).
  static LocationSettings precisionSettings({
    LocationPrecisionMode mode = LocationPrecisionMode.booking,
    Duration? timeLimit,
    int distanceFilter = 0,
    bool indefinite = false,
  }) {
    final accuracy = switch (mode) {
      LocationPrecisionMode.quick => LocationAccuracy.high,
      LocationPrecisionMode.booking => LocationAccuracy.bestForNavigation,
      LocationPrecisionMode.tracking => LocationAccuracy.bestForNavigation,
    };
    final Duration? limit = indefinite
        ? null
        : (timeLimit ??
            (mode == LocationPrecisionMode.quick
                ? const Duration(seconds: 6)
                : const Duration(seconds: 12)));

    if (kIsWeb) {
      return WebSettings(
        accuracy: mode == LocationPrecisionMode.quick
            ? LocationAccuracy.high
            : LocationAccuracy.best,
        distanceFilter: distanceFilter,
        // Fix frais pour le pickup ; cache OK uniquement en mode quick.
        maximumAge: mode == LocationPrecisionMode.quick
            ? const Duration(seconds: 30)
            : Duration.zero,
        timeLimit: limit,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: accuracy,
        distanceFilter: distanceFilter,
        intervalDuration: mode == LocationPrecisionMode.tracking
            ? const Duration(seconds: 2)
            : const Duration(seconds: 1),
        timeLimit: limit,
        // Garder FusedLocationProvider (forceLocationManager: false).
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: accuracy,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: distanceFilter,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: false,
        timeLimit: limit,
      );
    }

    return LocationSettings(accuracy: accuracy, timeLimit: limit);
  }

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

  static Future<bool> _ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return false;
    }
    if (permission == LocationPermission.deniedForever) return false;
    return true;
  }

  /// Position courante haute précision (Android / iOS / Web).
  /// Warm path : last-known déjà en cache côté appelant ; ici fix frais + retry + multi-échantillon.
  /// [lightweight] : un seul fix (+ retry si > 15 m) — pour raffinement périodique.
  static Future<Position?> getCurrentPosition({
    LocationPrecisionMode mode = LocationPrecisionMode.booking,
    bool lightweight = false,
  }) async {
    if (!await _ensurePermission()) return null;

    try {
      Position pos = await Geolocator.getCurrentPosition(
        locationSettings: precisionSettings(
          mode: mode,
          timeLimit: const Duration(seconds: 10),
        ),
      );

      // Retry si accuracy médiocre.
      if (pos.accuracy > retryAccuracyMeters) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        try {
          final retry = await Geolocator.getCurrentPosition(
            locationSettings: precisionSettings(
              mode: mode,
              timeLimit: const Duration(seconds: 8),
            ),
          );
          if (retry.accuracy < pos.accuracy) pos = retry;
        } catch (_) {}
      }

      // Multi-échantillon booking : 2e fix si toujours > 10 m (sauf raffinement léger).
      if (!lightweight &&
          mode == LocationPrecisionMode.booking &&
          pos.accuracy > goodAccuracyMeters) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        try {
          final sample = await Geolocator.getCurrentPosition(
            locationSettings: precisionSettings(
              mode: mode,
              timeLimit: const Duration(seconds: 6),
            ),
          );
          if (sample.accuracy < pos.accuracy) pos = sample;
        } catch (_) {}
      }

      _cachedPosition = pos;
      return pos;
    } catch (_) {
      return _cachedPosition;
    }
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
    final query = <String, String>{
      'latlng': '$latitude,$longitude',
      'language': 'fr',
      'region': 'ne',
    };

    // Web : proxy CORS `/api/geocode` (même pattern qu'AddressSearchService).
    if (kIsWeb) {
      try {
        final uri = Uri.base.replace(
          path: '/api/geocode',
          queryParameters: query,
        );
        final response = await http.get(uri).timeout(_timeout);
        if (response.statusCode != 200) return null;
        final data = json.decode(response.body) as Map<String, dynamic>;
        if (data['status'] != 'OK') return null;
        final results = (data['results'] as List?) ?? [];
        if (results.isEmpty) return null;
        return results.first as Map<String, dynamic>;
      } catch (_) {
        return null;
      }
    }

    final uri = Uri.https(
      GoogleMapsConfig.directionsHost,
      GoogleMapsConfig.geocodePath,
      {
        ...query,
        'key': GoogleMapsConfig.apiKey,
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

  /// Rayon du halo UI (mètres) lié à l'accuracy GPS.
  static double accuracyHaloRadius(double? accuracyMeters) {
    final a = accuracyMeters ?? 38;
    return a.clamp(16.0, 90.0);
  }

  /// Stream position : tracking serré (course) ou idle (dashboard).
  static Stream<Position> getPositionStream({
    LocationPrecisionMode mode = LocationPrecisionMode.tracking,
  }) {
    final distanceFilter = mode == LocationPrecisionMode.tracking ? 4 : 10;
    return Geolocator.getPositionStream(
      locationSettings: precisionSettings(
        mode: mode,
        distanceFilter: distanceFilter,
        indefinite: true,
      ),
    );
  }
}
