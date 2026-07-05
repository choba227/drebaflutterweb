import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import 'session_service.dart';

/// Type de lieu favori pour affichage et icônes
enum PlaceType { home, work, school, other }

class SavedPlace {
  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final DateTime createdAt;
  final PlaceType placeType;

  SavedPlace({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
    this.placeType = PlaceType.other,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
      'createdAt': createdAt.toIso8601String(),
      'placeType': placeType.name,
    };
  }

  factory SavedPlace.fromJson(Map<String, dynamic> json) {
    PlaceType type = PlaceType.other;
    final typeStr = json['placeType'] as String?;
    if (typeStr != null) {
      type = PlaceType.values.firstWhere(
        (e) => e.name == typeStr,
        orElse: () => PlaceType.other,
      );
    }
    return SavedPlace(
      id: json['id'] as String,
      name: json['name'] as String,
      address: json['address'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      placeType: type,
    );
  }
}

class SavedPlacesService {
  static const String _legacyKey = 'dreba_saved_places';

  static Future<String> _storageKey() async {
    final clientId = await SessionService.getClientId();
    if (clientId != null && clientId.trim().isNotEmpty) {
      return '${_legacyKey}_${clientId.trim()}';
    }
    final phone = await SessionService.getClientPhoneE164();
    if (phone != null && phone.trim().isNotEmpty) {
      final digits = phone.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 8) {
        return '${_legacyKey}_${digits.substring(digits.length - 8)}';
      }
    }
    return _legacyKey;
  }

  /// Récupère tous les lieux enregistrés
  static Future<List<SavedPlace>> getSavedPlaces() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = await _storageKey();
      var jsonString = prefs.getString(key);
      if ((jsonString == null || jsonString.isEmpty) && key != _legacyKey) {
        jsonString = prefs.getString(_legacyKey);
      }
      if (jsonString == null || jsonString.isEmpty) {
        return [];
      }

      final List<dynamic> jsonList = json.decode(jsonString);
      return jsonList
          .map((json) => SavedPlace.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Erreur chargement lieux enregistrés: $e');
      return [];
    }
  }

  /// Récupère le lieu favori pour un type (Maison, Travail, etc.).
  static Future<SavedPlace?> getPlaceByType(PlaceType type) async {
    final places = await getSavedPlaces();
    for (final place in places) {
      if (place.placeType == type) return place;
    }
    return null;
  }

  /// Enregistre un nouveau lieu
  static Future<bool> savePlace({
    required String name,
    required String address,
    required double latitude,
    required double longitude,
    PlaceType placeType = PlaceType.other,
  }) async {
    try {
      final places = await getSavedPlaces();
      if (placeType == PlaceType.home || placeType == PlaceType.work) {
        places.removeWhere((p) => p.placeType == placeType);
      }
      final newPlace = SavedPlace(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name,
        address: address,
        latitude: latitude,
        longitude: longitude,
        createdAt: DateTime.now(),
        placeType: placeType,
      );

      places.insert(0, newPlace); // Ajouter au début

      // Limiter à 20 lieux maximum
      final limitedPlaces = places.take(20).toList();

      final prefs = await SharedPreferences.getInstance();
      final key = await _storageKey();
      final jsonList = limitedPlaces.map((place) => place.toJson()).toList();
      return await prefs.setString(key, json.encode(jsonList));
    } catch (e) {
      debugPrint('Erreur sauvegarde lieu: $e');
      return false;
    }
  }

  /// Met à jour le nom et/ou le type d'un lieu existant
  static Future<bool> updatePlace(
    String id, {
    String? newName,
    PlaceType? newPlaceType,
  }) async {
    try {
      final places = await getSavedPlaces();
      final index = places.indexWhere((p) => p.id == id);
      if (index < 0) return false;

      final old = places[index];
      places[index] = SavedPlace(
        id: old.id,
        name: (newName ?? old.name).trim(),
        address: old.address,
        latitude: old.latitude,
        longitude: old.longitude,
        createdAt: old.createdAt,
        placeType: newPlaceType ?? old.placeType,
      );

      final prefs = await SharedPreferences.getInstance();
      final key = await _storageKey();
      final jsonList = places.map((place) => place.toJson()).toList();
      return await prefs.setString(key, json.encode(jsonList));
    } catch (e) {
      debugPrint('Erreur mise à jour lieu: $e');
      return false;
    }
  }

  /// Supprime un lieu enregistré
  static Future<bool> deletePlace(String id) async {
    try {
      final places = await getSavedPlaces();
      places.removeWhere((place) => place.id == id);

      final prefs = await SharedPreferences.getInstance();
      final key = await _storageKey();
      final jsonList = places.map((place) => place.toJson()).toList();
      return await prefs.setString(key, json.encode(jsonList));
    } catch (e) {
      debugPrint('Erreur suppression lieu: $e');
      return false;
    }
  }

  /// Vérifie si un lieu existe déjà
  static Future<bool> placeExists(
      String address, double latitude, double longitude) async {
    final places = await getSavedPlaces();
    return places.any((place) =>
        place.address.toLowerCase() == address.toLowerCase() ||
        (place.latitude == latitude && place.longitude == longitude));
  }
}
