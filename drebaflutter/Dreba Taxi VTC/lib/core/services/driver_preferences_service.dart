import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Modèle pour les préférences complètes d'un chauffeur
class DriverPreferences {
  final String driverId;
  final double maxDistanceKm;
  final List<String> preferredServiceTypes; // SIMPLE, STANDARD, VIP
  final List<int> preferredHours; // 0-23
  final List<LatLng> preferredZones; // Zones géographiques préférées
  final bool autoAcceptEnabled;
  final List<String> favoriteClientIds; // Clients pour auto-accept
  final DateTime? updatedAt;

  DriverPreferences({
    required this.driverId,
    this.maxDistanceKm = 10.0,
    this.preferredServiceTypes = const [],
    this.preferredHours = const [],
    this.preferredZones = const [],
    this.autoAcceptEnabled = false,
    this.favoriteClientIds = const [],
    this.updatedAt,
  });

  DriverPreferences copyWith({
    String? driverId,
    double? maxDistanceKm,
    List<String>? preferredServiceTypes,
    List<int>? preferredHours,
    List<LatLng>? preferredZones,
    bool? autoAcceptEnabled,
    List<String>? favoriteClientIds,
    DateTime? updatedAt,
  }) {
    return DriverPreferences(
      driverId: driverId ?? this.driverId,
      maxDistanceKm: maxDistanceKm ?? this.maxDistanceKm,
      preferredServiceTypes: preferredServiceTypes ?? this.preferredServiceTypes,
      preferredHours: preferredHours ?? this.preferredHours,
      preferredZones: preferredZones ?? this.preferredZones,
      autoAcceptEnabled: autoAcceptEnabled ?? this.autoAcceptEnabled,
      favoriteClientIds: favoriteClientIds ?? this.favoriteClientIds,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory DriverPreferences.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return DriverPreferences(
      driverId: data['driverId'] as String,
      maxDistanceKm: (data['maxDistanceKm'] as num?)?.toDouble() ?? 10.0,
      preferredServiceTypes: List<String>.from(data['preferredServiceTypes'] ?? []),
      preferredHours: List<int>.from(data['preferredHours'] ?? []),
      preferredZones: (data['preferredZones'] as List?)
          ?.map((z) => LatLng(
                (z['lat'] ?? z['latitude']) as double,
                (z['lng'] ?? z['longitude'] ?? z['lon']) as double,
              ))
          .toList() ?? [],
      autoAcceptEnabled: data['autoAcceptEnabled'] as bool? ?? false,
      favoriteClientIds: List<String>.from(data['favoriteClientIds'] ?? []),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'driverId': driverId,
      'maxDistanceKm': maxDistanceKm,
      'preferredServiceTypes': preferredServiceTypes,
      'preferredHours': preferredHours,
      'preferredZones': preferredZones.map((z) => {
        'lat': z.latitude,
        'lng': z.longitude,
        'latitude': z.latitude,
        'longitude': z.longitude,
      }).toList(),
      'autoAcceptEnabled': autoAcceptEnabled,
      'favoriteClientIds': favoriteClientIds,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}

/// Service pour gérer les préférences des chauffeurs
class DriverPreferencesService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Récupère les préférences d'un chauffeur
  Future<DriverPreferences> getPreferences(String driverId) async {
    try {
      final doc = await _firestore
          .collection('driverPreferences')
          .doc(driverId)
          .get();

      if (doc.exists) {
        return DriverPreferences.fromFirestore(doc);
      }

      // Retourner les préférences par défaut
      return DriverPreferences(driverId: driverId);
    } catch (e) {
      debugPrint('Erreur récupération préférences: $e');
      return DriverPreferences(driverId: driverId);
    }
  }

  /// Sauvegarde les préférences d'un chauffeur
  Future<void> savePreferences(DriverPreferences preferences) async {
    try {
      await _firestore
          .collection('driverPreferences')
          .doc(preferences.driverId)
          .set(preferences.toFirestore(), SetOptions(merge: true));
    } catch (e) {
      debugPrint('Erreur sauvegarde préférences: $e');
      rethrow;
    }
  }

  /// Vérifie si un chauffeur accepte automatiquement un client
  Future<bool> shouldAutoAccept({
    required String driverId,
    required String clientId,
  }) async {
    try {
      final prefs = await getPreferences(driverId);
      if (!prefs.autoAcceptEnabled) return false;
      return prefs.favoriteClientIds.contains(clientId);
    } catch (e) {
      debugPrint('Erreur vérification auto-accept: $e');
      return false;
    }
  }

  /// Vérifie si une demande correspond aux préférences d'un chauffeur
  Future<bool> matchesPreferences({
    required String driverId,
    required String? serviceType,
    required double pickupLat,
    required double pickupLng,
    DateTime? scheduledDateTime,
  }) async {
    try {
      final prefs = await getPreferences(driverId);

      // Vérifier le type de service
      if (prefs.preferredServiceTypes.isNotEmpty) {
        if (serviceType == null ||
            !prefs.preferredServiceTypes.contains(serviceType.toUpperCase())) {
          return false;
        }
      }

      // Vérifier les heures préférées
      if (prefs.preferredHours.isNotEmpty) {
        final hour = scheduledDateTime?.hour ?? DateTime.now().hour;
        if (!prefs.preferredHours.contains(hour)) {
          return false;
        }
      }

      // Vérifier les zones préférées
      if (prefs.preferredZones.isNotEmpty) {
        bool inPreferredZone = false;
        for (final zone in prefs.preferredZones) {
          final distance = _calculateDistance(
            pickupLat,
            pickupLng,
            zone.latitude,
            zone.longitude,
          );
          // Si dans un rayon de 5 km d'une zone préférée
          if (distance <= 5.0) {
            inPreferredZone = true;
            break;
          }
        }
        if (!inPreferredZone) {
          return false;
        }
      }

      return true;
    } catch (e) {
      debugPrint('Erreur vérification préférences: $e');
      return true; // Par défaut, accepter si erreur
    }
  }

  /// Calcule la distance en km entre deux points (formule Haversine)
  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const double earthRadius = 6371; // Rayon de la Terre en km
    final double dLat = _toRadians(lat2 - lat1);
    final double dLon = _toRadians(lon2 - lon1);

    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  double _toRadians(double degrees) => degrees * (math.pi / 180);
}
