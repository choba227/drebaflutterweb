import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:http/http.dart' as http;

import '../config/google_maps_config.dart';

class RouteService {
  static const Duration _timeout = Duration(seconds: 8);

  /// Vitesse moyenne urbaine (m/s) pour l'estimation Haversine web (~36 km/h).
  static const double _urbanSpeedMs = 10.0;

  static Future<Map<String, dynamic>?> calculateRoute({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
  }) async {
    if (kIsWeb) {
      final viaProxy = await _fetchDirectionsJson({
        'origin': '$startLat,$startLng',
        'destination': '$endLat,$endLng',
        'mode': 'driving',
        'departure_time': 'now',
        'traffic_model': 'best_guess',
      });
      if (viaProxy != null) return viaProxy;
      return _haversineFallback(
        startLat: startLat,
        startLng: startLng,
        endLat: endLat,
        endLng: endLng,
      );
    }

    try {
      final uri = Uri.https(
        GoogleMapsConfig.directionsHost,
        GoogleMapsConfig.directionsPath,
        {
          'origin': '$startLat,$startLng',
          'destination': '$endLat,$endLng',
          'mode': 'driving',
          'departure_time': 'now',
          'traffic_model': 'best_guess',
          'key': GoogleMapsConfig.apiKey,
          'language': 'fr',
          'region': 'ne',
        },
      );

      final response = await http.get(uri).timeout(_timeout);
      if (response.statusCode != 200) return null;

      final data = json.decode(response.body) as Map<String, dynamic>;
      return _parseDirectionsResponse(data);
    } catch (e) {
      debugPrint('Erreur calcul itinéraire: $e');
      return _haversineFallback(
        startLat: startLat,
        startLng: startLng,
        endLat: endLat,
        endLng: endLng,
      );
    }
  }

  /// Appel via proxy Vercel `/api/directions` (pas de CORS).
  static Future<Map<String, dynamic>?> _fetchDirectionsJson(
    Map<String, String> query,
  ) async {
    try {
      final base = Uri.base;
      final uri = base.replace(
        path: '/api/directions',
        queryParameters: {
          ...query,
          'language': 'fr',
          'region': 'ne',
        },
      );
      final response = await http.get(uri).timeout(_timeout);
      if (response.statusCode != 200) return null;
      final data = json.decode(response.body) as Map<String, dynamic>;
      return _parseDirectionsResponse(data);
    } catch (e) {
      debugPrint('Directions proxy web: $e');
      return null;
    }
  }

  static Map<String, dynamic>? _parseDirectionsResponse(
    Map<String, dynamic> data,
  ) {
    final routes = data['routes'] as List?;
    if (data['status'] != 'OK' || routes == null || routes.isEmpty) {
      debugPrint('Directions API status: ${data['status']}');
      return null;
    }

    final route = (data['routes'] as List).first as Map<String, dynamic>;
    final legs = (route['legs'] as List?) ?? [];
    double distance = 0;
    double duration = 0;
    for (final leg in legs) {
      final legMap = leg as Map<String, dynamic>;
      distance += ((legMap['distance']?['value'] as num?) ?? 0).toDouble();
      final durTraffic =
          (legMap['duration_in_traffic']?['value'] as num?)?.toDouble();
      final durNormal = (legMap['duration']?['value'] as num?)?.toDouble();
      duration += (durTraffic ?? durNormal ?? 0);
    }

    final polyline = route['overview_polyline']?['points'] as String?;
    final coordinates = _decodePolyline(polyline);

    return {
      'distance': distance,
      'duration': duration,
      'coordinates': coordinates,
    };
  }

  static Map<String, dynamic> _haversineFallback({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
  }) {
    final distance = calculateDistance(startLat, startLng, endLat, endLng);
    final duration = distance / _urbanSpeedMs;
    return {
      'distance': distance,
      'duration': duration,
      'coordinates': [
        [startLat, startLng],
        [endLat, endLng],
      ],
      'estimated': true,
    };
  }

  static List<List<double>> _decodePolyline(String? encoded) {
    if (encoded == null || encoded.isEmpty) return [];
    final points = PolylinePoints.decodePolyline(encoded);
    return points.map((p) => [p.latitude, p.longitude]).toList();
  }

  static double calculateDistance(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const double earthRadius = 6371000;

    final dLat = _toRadians(lat2 - lat1);
    final dLng = _toRadians(lng2 - lng1);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));

    return earthRadius * c;
  }

  static double _toRadians(double degrees) {
    return degrees * (math.pi / 180);
  }
}
