import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Service pour calculer les scores de performance des clients
class ClientScoringService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Cache session : le score client ne change pas pendant une course active.
  static final Map<String, double> _scoreCache = {};
  static final Map<String, Future<double>> _inflight = {};

  /// Score déjà calculé pour [clientId], ou null si pas encore en cache.
  static double? cachedScore(String clientId) {
    final id = clientId.trim();
    if (id.isEmpty) return null;
    return _scoreCache[id];
  }

  /// Calcule le score global d'un client (0.0 - 1.0)
  /// Basé sur : taux d'annulation, ponctualité, historique de paiement, nombre de courses
  Future<double> calculateClientScore(String clientId) async {
    try {
      final id = clientId.trim();
      if (id.isEmpty) return 0.5; // Score neutre pour nouveaux clients

      final cached = _scoreCache[id];
      if (cached != null) return cached;

      final existing = _inflight[id];
      if (existing != null) return await existing;

      final future = _computeClientScore(id);
      _inflight[id] = future;
      try {
        final score = await future;
        _scoreCache[id] = score;
        return score;
      } finally {
        _inflight.remove(id);
      }
    } catch (e) {
      debugPrint('Erreur calcul score client: $e');
      return 0.5; // Score neutre en cas d'erreur
    }
  }

  Future<double> _computeClientScore(String clientId) async {
    // Récupérer les statistiques
    final stats = await getClientStats(clientId);

    // Taux de complétion (1 - taux d'annulation) (30% du score)
    final completionRate = stats['completionRate'] as double? ?? 1.0;
    final normalizedCompletion = completionRate.clamp(0.0, 1.0);

    // Ponctualité client (25% du score)
    final punctualityRate = stats['punctualityRate'] as double? ?? 0.9;

    // Historique de paiement (25% du score)
    final paymentSuccessRate = stats['paymentSuccessRate'] as double? ?? 1.0;

    // Nombre de courses complétées → normalisé (20% du score, max à 50 courses)
    final completedRides = stats['completedRides'] as int? ?? 0;
    final normalizedRides = (completedRides / 50.0).clamp(0.0, 1.0);

    // Calcul du score pondéré
    final score = (normalizedCompletion * 0.3) +
        (punctualityRate * 0.25) +
        (paymentSuccessRate * 0.25) +
        (normalizedRides * 0.2);

    return score.clamp(0.0, 1.0);
  }

  /// Récupère les statistiques d'un client
  Future<Map<String, dynamic>> getClientStats(String clientId) async {
    try {
      // Récupérer toutes les courses du client
      final allBookings = await _firestore
          .collection('bookings')
          .where('clientId', isEqualTo: clientId)
          .get();

      final totalBookings = allBookings.docs.length;

      // Récupérer les courses complétées
      final completedBookings = allBookings.docs
          .where((doc) => doc.data()['status'] == 'completed')
          .toList();

      final totalCompleted = completedBookings.length;

      // Récupérer les annulations par le client
      final cancelledByClient = allBookings.docs
          .where((doc) {
            final data = doc.data();
            return data['status'] == 'cancelled' && data['cancelledBy'] == 'client';
          })
          .toList();

      final totalCancelled = cancelledByClient.length;

      // Calculer le taux de complétion (1 - taux d'annulation)
      final completionRate = totalBookings > 0
          ? (totalCompleted / (totalCompleted + totalCancelled)).clamp(0.0, 1.0)
          : 1.0;

      // Calculer la ponctualité client (basée sur les arrivées à l'heure)
      double punctualityRate = 0.9; // Par défaut bon score
      int onTimeArrivals = 0;

      for (final doc in completedBookings) {
        final data = doc.data();
        final scheduledPickup = (data['scheduledDateTime'] as Timestamp?)?.toDate();
        final driverArrivedAt = (data['arrivedAt'] as Timestamp?)?.toDate();
        final pickupStartedAt = (data['pickupStartedAt'] as Timestamp?)?.toDate();

        // Si le chauffeur est arrivé et le client était prêt rapidement
        if (driverArrivedAt != null && pickupStartedAt != null) {
          final waitTime = pickupStartedAt.difference(driverArrivedAt).inMinutes.abs();
          // Client prêt dans les 3 minutes = ponctuel
          if (waitTime <= 3) {
            onTimeArrivals++;
          }
        } else if (scheduledPickup != null && driverArrivedAt != null) {
          // Vérifier si le client était prêt à l'heure prévue
          final diffMinutes = driverArrivedAt.difference(scheduledPickup).inMinutes.abs();
          if (diffMinutes <= 5) {
            onTimeArrivals++;
          }
        }
      }

      if (completedBookings.isNotEmpty) {
        punctualityRate = (onTimeArrivals / completedBookings.length).clamp(0.0, 1.0);
      }

      // Calculer le taux de réussite des paiements
      double paymentSuccessRate = 1.0;
      int successfulPayments = 0;
      int totalPayments = 0;

      for (final doc in completedBookings) {
        final data = doc.data();
        final paymentMethod = data['paymentMethod'] as String?;
        final status = data['status'] as String?;

        if (paymentMethod != null && status == 'completed') {
          totalPayments++;
          // Si la course est complétée, le paiement a réussi
          successfulPayments++;
        }
      }

      if (totalPayments > 0) {
        paymentSuccessRate = (successfulPayments / totalPayments).clamp(0.0, 1.0);
      }

      return {
        'completedRides': totalCompleted,
        'totalBookings': totalBookings,
        'cancelledRides': totalCancelled,
        'completionRate': completionRate,
        'punctualityRate': punctualityRate,
        'paymentSuccessRate': paymentSuccessRate,
      };
    } catch (e) {
      debugPrint('Erreur récupération stats client: $e');
      return {
        'completedRides': 0,
        'totalBookings': 0,
        'cancelledRides': 0,
        'completionRate': 1.0,
        'punctualityRate': 0.9,
        'paymentSuccessRate': 1.0,
      };
    }
  }

  /// Calcule le score de compatibilité entre un client et un chauffeur (version améliorée)
  /// Prend en compte le score client ET le score chauffeur
  Future<double> calculateBidirectionalCompatibilityScore({
    required String driverId,
    required String clientId,
    required double distanceKm,
    double? driverRating,
    double? driverScore,
    double? clientScore,
  }) async {
    try {
      if (clientId.isEmpty) {
        // Si pas de clientId, utiliser seulement le score chauffeur
        return await _calculateDriverOnlyScore(
          driverId: driverId,
          distanceKm: distanceKm,
          driverRating: driverRating,
          driverScore: driverScore,
        );
      }

      // Calculer le score client si non fourni
      final clientScoreValue = clientScore ?? await calculateClientScore(clientId);

      // Calculer le score chauffeur si non fourni
      final driverScoreValue = driverScore ?? await _getDriverScore(driverId);

      // Score de compatibilité bidirectionnel :
      // 50% score client + 50% score chauffeur
      // Ajusté par la distance et l'historique
      double score = 0.0;

      // 1. Historique ensemble (30% du score)
      final historyScore = await getHistoryScore(driverId, clientId);
      score += historyScore * 0.3;

      // 2. Score client (25% du score)
      score += clientScoreValue * 0.25;

      // 3. Score chauffeur (25% du score)
      score += driverScoreValue * 0.25;

      // 4. Distance (15% du score) - plus proche = meilleur score
      final distanceScore = _calculateDistanceScore(distanceKm);
      score += distanceScore * 0.15;

      // 5. Note du chauffeur (5% du score)
      final rating = driverRating ?? await _getDriverRating(driverId);
      final normalizedRating = (rating / 5.0).clamp(0.0, 1.0);
      score += normalizedRating * 0.05;

      return score.clamp(0.0, 1.0);
    } catch (e) {
      debugPrint('Erreur calcul compatibilité bidirectionnelle: $e');
      return 0.5; // Score par défaut
    }
  }

  /// Calcule le score basé uniquement sur le chauffeur (pour compatibilité)
  Future<double> _calculateDriverOnlyScore({
    required String driverId,
    required double distanceKm,
    double? driverRating,
    double? driverScore,
  }) async {
    double score = 0.0;

    final driverScoreValue = driverScore ?? await _getDriverScore(driverId);
    score += driverScoreValue * 0.4;

    final distanceScore = _calculateDistanceScore(distanceKm);
    score += distanceScore * 0.3;

    final rating = driverRating ?? await _getDriverRating(driverId);
    final normalizedRating = (rating / 5.0).clamp(0.0, 1.0);
    score += normalizedRating * 0.3;

    return score.clamp(0.0, 1.0);
  }

  /// Calcule le score basé sur l'historique client-chauffeur
  Future<double> getHistoryScore(String driverId, String clientId) async {
    try {
      if (clientId.isEmpty) return 0.5;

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

  /// Récupère le score global d'un chauffeur (méthode helper)
  Future<double> _getDriverScore(String driverId) async {
    try {
      // Utiliser le DriverScoringService via une méthode simplifiée
      final completedBookings = await _firestore
          .collection('bookings')
          .where('driverId', isEqualTo: driverId)
          .where('status', isEqualTo: 'completed')
          .get();

      if (completedBookings.docs.isEmpty) return 0.5;

      // Score simplifié basé sur le nombre de courses
      final rideCount = completedBookings.docs.length;
      final normalizedRides = (rideCount / 100.0).clamp(0.0, 1.0);

      // Calculer la note moyenne
      double totalRating = 0.0;
      int ratingCount = 0;
      for (final doc in completedBookings.docs) {
        final rating = (doc.data()['driverRating'] as num?)?.toDouble();
        if (rating != null) {
          totalRating += rating;
          ratingCount++;
        }
      }

      final averageRating = ratingCount > 0 ? (totalRating / ratingCount) / 5.0 : 0.5;

      // Score combiné
      return ((normalizedRides * 0.5) + (averageRating * 0.5)).clamp(0.0, 1.0);
    } catch (e) {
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
