import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import 'saved_places_service.dart';
import 'session_service.dart';

/// Lieu visité fréquemment (apprentissage par compte).
class FrequentPlace {
  final String key;
  final String address;
  final double latitude;
  final double longitude;
  final int visitCount;
  final DateTime lastVisit;
  final bool suggestionDismissed;

  const FrequentPlace({
    required this.key,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.visitCount,
    required this.lastVisit,
    this.suggestionDismissed = false,
  });

  Map<String, dynamic> toJson() => {
        'key': key,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
        'visitCount': visitCount,
        'lastVisit': lastVisit.toIso8601String(),
        'suggestionDismissed': suggestionDismissed,
      };

  factory FrequentPlace.fromJson(Map<String, dynamic> json) => FrequentPlace(
        key: json['key'] as String,
        address: json['address'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        visitCount: (json['visitCount'] as num?)?.toInt() ?? 1,
        lastVisit: DateTime.tryParse(json['lastVisit'] as String? ?? '') ??
            DateTime.now(),
        suggestionDismissed: json['suggestionDismissed'] == true,
      );

  FrequentPlace copyWith({
    int? visitCount,
    DateTime? lastVisit,
    bool? suggestionDismissed,
  }) =>
      FrequentPlace(
        key: key,
        address: address,
        latitude: latitude,
        longitude: longitude,
        visitCount: visitCount ?? this.visitCount,
        lastVisit: lastVisit ?? this.lastVisit,
        suggestionDismissed: suggestionDismissed ?? this.suggestionDismissed,
      );
}

/// Apprend les lieux fréquents par compte et propose l'enregistrement en favori.
class FrequentPlacesService {
  FrequentPlacesService._();

  static const int suggestAfterVisits = 3;
  static const double clusterRadiusMeters = 120;

  static Future<String?> _accountKey() async {
    final clientId = await SessionService.getClientId();
    if (clientId != null && clientId.trim().isNotEmpty) {
      return clientId.trim();
    }
    final phone = await SessionService.getClientPhoneE164();
    if (phone != null && phone.trim().isNotEmpty) {
      return phone.replaceAll(RegExp(r'\D'), '');
    }
    return null;
  }

  static Future<String?> _prefsKey() async {
    final account = await _accountKey();
    if (account == null) return null;
    return 'dreba_frequent_places_$account';
  }

  static String _placeKey(double lat, double lng) {
    final rlat = (lat * 1000).round() / 1000;
    final rlng = (lng * 1000).round() / 1000;
    return '${rlat}_$rlng';
  }

  static double _distanceMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const r = 6371000.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLng = _deg2rad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _deg2rad(double deg) => deg * math.pi / 180;

  static Future<List<FrequentPlace>> _load() async {
    try {
      final key = await _prefsKey();
      if (key == null) return [];
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return [];
      final list = json.decode(raw) as List<dynamic>;
      return list
          .map((e) => FrequentPlace.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('FrequentPlacesService load: $e');
      return [];
    }
  }

  static Future<void> _save(List<FrequentPlace> places) async {
    try {
      final key = await _prefsKey();
      if (key == null) return;
      final prefs = await SharedPreferences.getInstance();
      final trimmed = places.take(30).toList();
      await prefs.setString(
        key,
        json.encode(trimmed.map((p) => p.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('FrequentPlacesService save: $e');
    }
  }

  /// Enregistre une visite (départ ou destination de course).
  static Future<void> recordVisit({
    required String address,
    required double latitude,
    required double longitude,
  }) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'ma position') return;
    if (latitude == 0 && longitude == 0) return;

    final places = await _load();
    final idx = places.indexWhere(
      (p) =>
          _distanceMeters(p.latitude, p.longitude, latitude, longitude) <
          clusterRadiusMeters,
    );

    if (idx >= 0) {
      final current = places[idx];
      places[idx] = current.copyWith(
        visitCount: current.visitCount + 1,
        lastVisit: DateTime.now(),
        suggestionDismissed: current.suggestionDismissed,
      );
    } else {
      places.insert(
        0,
        FrequentPlace(
          key: _placeKey(latitude, longitude),
          address: trimmed,
          latitude: latitude,
          longitude: longitude,
          visitCount: 1,
          lastVisit: DateTime.now(),
        ),
      );
    }
    await _save(places);
  }

  /// Meilleure suggestion à afficher (pas déjà favori, assez de visites).
  static Future<FrequentPlace?> getSuggestion() async {
    final places = await _load();
    if (places.isEmpty) return null;

    places.sort((a, b) {
      final byCount = b.visitCount.compareTo(a.visitCount);
      if (byCount != 0) return byCount;
      return b.lastVisit.compareTo(a.lastVisit);
    });

    for (final place in places) {
      if (place.visitCount < suggestAfterVisits) continue;
      if (place.suggestionDismissed) continue;
      final exists = await SavedPlacesService.placeExists(
        place.address,
        place.latitude,
        place.longitude,
      );
      if (!exists) return place;
    }
    return null;
  }

  static Future<void> dismissSuggestion(String placeKey) async {
    final places = await _load();
    final idx = places.indexWhere((p) => p.key == placeKey);
    if (idx < 0) return;
    places[idx] = places[idx].copyWith(suggestionDismissed: true);
    await _save(places);
  }

  static Future<void> markSavedAsFavorite(String placeKey) async {
    final places = await _load();
    final idx = places.indexWhere((p) => p.key == placeKey);
    if (idx < 0) return;
    places[idx] = places[idx].copyWith(suggestionDismissed: true);
    await _save(places);
  }
}
