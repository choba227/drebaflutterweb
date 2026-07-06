import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Normalise les payloads Firestore pour éviter les erreurs d'interop JS sur le web
/// (TypeError « minified: … », FieldValue/Timestamp mal sérialisés, undefined, NaN).
class FirestorePayloadHelper {
  FirestorePayloadHelper._();

  /// Limite la taille des polylines persistées (évite payloads trop lourds en transaction).
  static const int maxRouteCoordinatePoints = 500;

  /// Nettoie récursivement une map avant `set` / `update` Firestore.
  static Map<String, dynamic> sanitizeForWrite(Map<String, dynamic> data) {
    final result = <String, dynamic>{};
    for (final entry in data.entries) {
      final sanitized = _sanitizeValue(entry.value, depth: 0);
      if (sanitized != null) {
        result[entry.key] = sanitized;
      }
    }
    return result;
  }

  /// Timestamps d'écriture : sur le web, `FieldValue.serverTimestamp()` dans une
  /// transaction provoque parfois un TypeError (interop JS). On utilise `Timestamp.now()`.
  static void applyWriteTimestamps(
    Map<String, dynamic> data, {
    required bool isCreate,
  }) {
    if (kIsWeb) {
      final now = Timestamp.now();
      data['updatedAt'] = now;
      if (isCreate) data['createdAt'] = now;
      return;
    }
    data['updatedAt'] = FieldValue.serverTimestamp();
    if (isCreate) data['createdAt'] = FieldValue.serverTimestamp();
  }

  /// Valeur `updatedAt` pour un document compteur (même règle web que ci-dessus).
  static Object counterUpdatedAt() {
    return kIsWeb ? Timestamp.now() : FieldValue.serverTimestamp();
  }

  /// Alias pour les mises à jour (`updateBooking`, etc.).
  static Object writeUpdatedAt() => counterUpdatedAt();

  /// Normalise une map lat/lng en doubles JSON-safe.
  static Map<String, dynamic> normalizeLocationMap(Map<String, dynamic>? location) {
    if (location == null || location.isEmpty) return const {};
    final lat = _coord(location['lat'] ?? location['latitude']);
    final lng = _coord(
      location['lng'] ?? location['longitude'] ?? location['lon'],
    );
    if (lat == null || lng == null) {
      final fallback = sanitizeForWrite(Map<String, dynamic>.from(location));
      return fallback;
    }
    return {
      'lat': lat,
      'lng': lng,
      'latitude': lat,
      'longitude': lng,
    };
  }

  /// Normalise une polyline [[lat,lng],…] en mémoire (modèle Dart).
  static List<List<double>>? normalizeRouteCoordinates(
    List<List<double>>? coordinates, {
    int maxPoints = maxRouteCoordinatePoints,
  }) {
    if (coordinates == null || coordinates.isEmpty) return null;
    final out = <List<double>>[];
    for (final point in coordinates) {
      if (point.length < 2) continue;
      final lat = _coord(point[0]);
      final lng = _coord(point[1]);
      if (lat == null || lng == null) continue;
      out.add([lat, lng]);
      if (out.length >= maxPoints) break;
    }
    return out.isEmpty ? null : out;
  }

  /// Encode une polyline pour Firestore : [{lat,lng},…].
  /// Firestore refuse les tableaux imbriqués ([[lat,lng],…] → invalid-argument).
  static List<Map<String, double>>? encodeRouteCoordinatesForFirestore(
    List<List<double>>? coordinates, {
    int maxPoints = maxRouteCoordinatePoints,
  }) {
    final normalized = normalizeRouteCoordinates(
      coordinates,
      maxPoints: maxPoints,
    );
    if (normalized == null) return null;
    return normalized
        .map((point) => {'lat': point[0], 'lng': point[1]})
        .toList(growable: false);
  }

  /// Décode une polyline Firestore (format maps ou legacy [[lat,lng],…]).
  static List<List<double>>? decodeRouteCoordinatesFromFirestore(dynamic raw) {
    if (raw == null) return null;
    if (raw is! List || raw.isEmpty) return null;

    final out = <List<double>>[];
    for (final entry in raw) {
      double? lat;
      double? lng;
      if (entry is Map) {
        lat = _coord(entry['lat'] ?? entry['latitude']);
        lng = _coord(entry['lng'] ?? entry['longitude'] ?? entry['lon']);
      } else if (entry is List && entry.length >= 2) {
        lat = _coord(entry[0]);
        lng = _coord(entry[1]);
      }
      if (lat == null || lng == null) continue;
      out.add([lat, lng]);
    }
    return out.isEmpty ? null : out;
  }

  /// Prépare le payload complet d'une réservation avant `tx.set`.
  static Map<String, dynamic> prepareBookingCreatePayload(
    Map<String, dynamic> raw,
  ) {
    final data = Map<String, dynamic>.from(raw);
    data.remove('createdAt');
    data.remove('updatedAt');

    if (data['pickupLocation'] is Map) {
      data['pickupLocation'] = normalizeLocationMap(
        Map<String, dynamic>.from(data['pickupLocation'] as Map),
      );
    }
    if (data['destinationLocation'] is Map) {
      data['destinationLocation'] = normalizeLocationMap(
        Map<String, dynamic>.from(data['destinationLocation'] as Map),
      );
    }
    if (data['clientLocation'] is Map) {
      data['clientLocation'] = normalizeLocationMap(
        Map<String, dynamic>.from(data['clientLocation'] as Map),
      );
    }
    if (data['driverLocation'] is Map) {
      data['driverLocation'] = normalizeLocationMap(
        Map<String, dynamic>.from(data['driverLocation'] as Map),
      );
    }
    if (data['routeCoordinates'] is List) {
      final decoded = decodeRouteCoordinatesFromFirestore(data['routeCoordinates']);
      data['routeCoordinates'] = encodeRouteCoordinatesForFirestore(decoded);
    }
    if (data['scheduledDateTime'] is DateTime) {
      data['scheduledDateTime'] =
          Timestamp.fromDate(data['scheduledDateTime'] as DateTime);
    }

    final sanitized = sanitizeForWrite(data);
    applyWriteTimestamps(sanitized, isCreate: true);
    return sanitized;
  }

  static double? _coord(dynamic value) {
    if (value == null) return null;
    if (value is num) {
      final d = value.toDouble();
      if (d.isNaN || d.isInfinite) return null;
      return d;
    }
    if (value is String) return double.tryParse(value);
    return null;
  }

  static dynamic _sanitizeValue(dynamic value, {required int depth}) {
    if (value == null) return null;
    if (value is FieldValue || value is Timestamp) return value;
    if (value is bool || value is String) return value;
    if (value is int) return value;
    if (value is double) {
      if (value.isNaN || value.isInfinite) return null;
      return value;
    }
    if (value is num) {
      final d = value.toDouble();
      if (d.isNaN || d.isInfinite) return null;
      return value is int ? value : d;
    }
    if (value is Map) {
      if (depth > 8) return null;
      final map = <String, dynamic>{};
      for (final entry in value.entries) {
        if (entry.key is! String) continue;
        final sanitized = _sanitizeValue(entry.value, depth: depth + 1);
        if (sanitized != null) {
          map[entry.key as String] = sanitized;
        }
      }
      return map.isEmpty ? null : map;
    }
    if (value is List) {
      if (depth > 8) return null;
      // Tableaux imbriqués interdits par Firestore — ne pas les laisser passer.
      if (value.isNotEmpty && value.first is List) return null;
      final list = <dynamic>[];
      for (final item in value) {
        final sanitized = _sanitizeValue(item, depth: depth + 1);
        if (sanitized != null) list.add(sanitized);
      }
      return list.isEmpty ? null : list;
    }
    return null;
  }
}
