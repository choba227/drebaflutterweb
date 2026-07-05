import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Service pour calculer les scores de performance des chauffeurs
class DriverScoringService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Calcule le score global d'un chauffeur (0.0 - 1.0)
  /// Basé sur : note moyenne, nombre de courses, taux d'acceptation, ponctualité
  Future<double> calculateDriverScore(String driverId) async {
    try {
      final driverDoc = await _firestore.collection('drivers').doc(driverId).get();
      if (!driverDoc.exists) return 0.0;

      // Récupérer les statistiques
      final stats = await getDriverStats(driverId);
      
      // Note moyenne (0-5) → normalisée à 0-1
      final rating = stats['rating'] as double? ?? 0.0;
      final normalizedRating = (rating / 5.0).clamp(0.0, 1.0);
      
      // Nombre de courses complétées → normalisé (0-1, max à 100 courses)
      final completedRides = stats['completedRides'] as int? ?? 0;
      final normalizedRides = (completedRides / 100.0).clamp(0.0, 1.0);
      
      // Taux d'acceptation (0-1)
      final acceptanceRate = stats['acceptanceRate'] as double? ?? 0.0;
      
      // Taux de ponctualité (0-1)
      final punctualityRate = stats['punctualityRate'] as double? ?? 0.0;
      
      // Calcul du score pondéré
      // Note : 30%, Courses : 20%, Acceptation : 30%, Ponctualité : 20%
      final score = (normalizedRating * 0.3) +
                    (normalizedRides * 0.2) +
                    (acceptanceRate * 0.3) +
                    (punctualityRate * 0.2);
      
      return score.clamp(0.0, 1.0);
    } catch (e) {
      debugPrint('Erreur calcul score chauffeur: $e');
      return 0.0;
    }
  }

  /// Récupère les statistiques d'un chauffeur
  Future<Map<String, dynamic>> getDriverStats(String driverId) async {
    try {
      final driverDoc = await _firestore.collection('drivers').doc(driverId).get();
      final driverData = driverDoc.data() ?? <String, dynamic>{};
      final offersReceived =
          (driverData['matchingOffersReceived'] as num?)?.toInt() ?? 0;
      final offersAccepted =
          (driverData['matchingOffersAccepted'] as num?)?.toInt() ?? 0;
      final offersRejected =
          (driverData['matchingOffersRejected'] as num?)?.toInt() ?? 0;

      // Récupérer toutes les courses complétées du chauffeur
      final completedBookings = await _firestore
          .collection('bookings')
          .where('driverId', isEqualTo: driverId)
          .where('status', isEqualTo: 'completed')
          .get();

      final totalCompleted = completedBookings.docs.length;
      
      // Récupérer toutes les courses acceptées
      final acceptedBookings = await _firestore
          .collection('bookings')
          .where('driverId', isEqualTo: driverId)
          .where('status', whereIn: ['accepted', 'in_progress', 'completed'])
          .get();

      final totalAccepted = acceptedBookings.docs.length;

      // Taux d'acceptation basé sur offres reçues (matching) si disponible
      final totalRequests = offersReceived > 0
          ? offersReceived
          : (offersAccepted + offersRejected > 0
              ? offersAccepted + offersRejected
              : totalAccepted);
      final acceptanceRate = totalRequests > 0
          ? (offersReceived > 0
                  ? offersAccepted / offersReceived
                  : totalAccepted / totalRequests)
              .clamp(0.0, 1.0)
          : 0.0;
      
      // Calculer la note moyenne (si disponible dans les bookings)
      double totalRating = 0.0;
      int ratingCount = 0;
      
      for (final doc in completedBookings.docs) {
        final data = doc.data();
        final rating = data['driverRating'] as num?;
        if (rating != null) {
          totalRating += rating.toDouble();
          ratingCount++;
        }
      }
      
      final averageRating = ratingCount > 0 ? (totalRating / ratingCount) : 0.0;
      
      // Calculer la ponctualité (basée sur les arrivées à l'heure)
      // Pour simplifier, on utilise 0.9 comme valeur par défaut si pas de données
      double punctualityRate = 0.9;
      
      // Compter les courses où le chauffeur est arrivé à l'heure
      int onTimeArrivals = 0;
      for (final doc in completedBookings.docs) {
        final data = doc.data();
        final arrivedAt = (data['arrivedAt'] as Timestamp?)?.toDate();
        final scheduledPickup = (data['scheduledDateTime'] as Timestamp?)?.toDate();
        
        if (arrivedAt != null && scheduledPickup != null) {
          final diffMinutes = arrivedAt.difference(scheduledPickup).inMinutes.abs();
          if (diffMinutes <= 5) { // Arrivé dans les 5 minutes
            onTimeArrivals++;
          }
        }
      }
      
      if (completedBookings.docs.isNotEmpty) {
        punctualityRate = (onTimeArrivals / completedBookings.docs.length).clamp(0.0, 1.0);
      }
      
      return {
        'rating': averageRating,
        'completedRides': totalCompleted,
        'acceptanceRate': acceptanceRate,
        'punctualityRate': punctualityRate,
        'totalAccepted': totalAccepted,
        'totalRequests': totalRequests,
        'offersReceived': offersReceived,
        'offersRejected': offersRejected,
      };
    } catch (e) {
      debugPrint('Erreur récupération stats chauffeur: $e');
      return {
        'rating': 0.0,
        'completedRides': 0,
        'acceptanceRate': 0.0,
        'punctualityRate': 0.9,
        'totalAccepted': 0,
        'totalRequests': 0,
      };
    }
  }

  /// Calcule le score de compatibilité entre un client et un chauffeur
  /// Basé sur : historique ensemble, note du chauffeur, distance, taux d'acceptation
  Future<double> calculateCompatibilityScore({
    required String driverId,
    required String clientId,
    required double distanceKm,
    double? driverRating,
    double? driverScore,
  }) async {
    try {
      double score = 0.0;
      
      // 1. Historique ensemble (40% du score)
      final historyScore = await getHistoryScore(driverId, clientId);
      score += historyScore * 0.4;
      
      // 2. Note du chauffeur (30% du score)
      final rating = driverRating ?? await _getDriverRating(driverId);
      final normalizedRating = (rating / 5.0).clamp(0.0, 1.0);
      score += normalizedRating * 0.3;
      
      // 3. Distance (20% du score) - plus proche = meilleur score
      final distanceScore = _calculateDistanceScore(distanceKm);
      score += distanceScore * 0.2;
      
      // 4. Score global du chauffeur (10% du score)
      final driverScoreValue = driverScore ?? await calculateDriverScore(driverId);
      score += driverScoreValue * 0.1;
      
      return score.clamp(0.0, 1.0);
    } catch (e) {
      debugPrint('Erreur calcul compatibilité: $e');
      return 0.5; // Score par défaut
    }
  }

  /// Calcule le score basé sur l'historique client-chauffeur
  /// Méthode publique pour être utilisée par MatchingService
  Future<double> getHistoryScore(String driverId, String clientId) async {
    try {
      // Récupérer les courses passées ensemble
      final pastRides = await _firestore
          .collection('bookings')
          .where('driverId', isEqualTo: driverId)
          .where('clientId', isEqualTo: clientId)
          .where('status', isEqualTo: 'completed')
          .get();

      final totalRides = pastRides.docs.length;
      
      if (totalRides == 0) return 0.5; // Pas d'historique = score neutre
      
      // Plus de courses ensemble = meilleur score (max à 10 courses)
      final historyScore = (totalRides / 10.0).clamp(0.0, 1.0);
      
      // Bonus si toutes les courses ont été bien notées
      int goodRatings = 0;
      for (final doc in pastRides.docs) {
        final rating = (doc.data()['driverRating'] as num?)?.toDouble();
        if (rating != null && rating >= 4.0) {
          goodRatings++;
        }
      }
      
      final ratingBonus = totalRides > 0 ? (goodRatings / totalRides) : 0.0;
      
      // Score final : 70% historique + 30% bonus notes
      return (historyScore * 0.7) + (ratingBonus * 0.3);
    } catch (e) {
      debugPrint('Erreur calcul historique: $e');
      return 0.5;
    }
  }

  /// Récupère la note moyenne d'un chauffeur
  Future<double> _getDriverRating(String driverId) async {
    try {
      final completedBookings = await _firestore
          .collection('bookings')
          .where('driverId', isEqualTo: driverId)
          .where('status', isEqualTo: 'completed')
          .get();

      if (completedBookings.docs.isEmpty) return 0.0;
      
      double totalRating = 0.0;
      int count = 0;
      
      for (final doc in completedBookings.docs) {
        final rating = (doc.data()['driverRating'] as num?)?.toDouble();
        if (rating != null) {
          totalRating += rating;
          count++;
        }
      }
      
      return count > 0 ? (totalRating / count) : 0.0;
    } catch (e) {
      return 0.0;
    }
  }

  /// Calcule le score basé sur la distance (plus proche = meilleur)
  double _calculateDistanceScore(double distanceKm) {
    // Distance optimale : 0-2 km = score 1.0
    // Distance acceptable : 2-5 km = score 0.8-1.0
    // Distance moyenne : 5-10 km = score 0.5-0.8
    // Distance élevée : >10 km = score 0.0-0.5
    
    if (distanceKm <= 2.0) return 1.0;
    if (distanceKm <= 5.0) return 1.0 - ((distanceKm - 2.0) / 3.0) * 0.2;
    if (distanceKm <= 10.0) return 0.8 - ((distanceKm - 5.0) / 5.0) * 0.3;
    return (0.5 - ((distanceKm - 10.0) / 10.0) * 0.5).clamp(0.0, 1.0);
  }
}
