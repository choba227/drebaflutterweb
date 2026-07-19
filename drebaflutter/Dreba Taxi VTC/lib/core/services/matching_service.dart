import 'dart:math' as math;
import 'package:flutter/foundation.dart' show debugPrint;
import '../models/booking_model.dart';
import '../models/driver_model.dart';
import 'firestore_service.dart';
import 'driver_scoring_service.dart';
import 'client_scoring_service.dart';
import 'wallet_service.dart';
import 'growth_config_service.dart';
import 'matching_metrics_service.dart';

/// Modèle pour représenter un match chauffeur-demande
class DriverMatch {
  final String driverId;
  final Driver driver;
  final double matchScore;
  final double compatibilityScore;
  final double distanceKm;
  final int estimatedMinutes;
  final Map<String, double> scoreFactors;

  DriverMatch({
    required this.driverId,
    required this.driver,
    required this.matchScore,
    required this.compatibilityScore,
    required this.distanceKm,
    required this.estimatedMinutes,
    required this.scoreFactors,
  });
}

/// Service pour le matching intelligent des chauffeurs
class MatchingService {
  final FirestoreService _firestoreService = FirestoreService();
  final DriverScoringService _scoringService = DriverScoringService();
  final ClientScoringService _clientScoringService = ClientScoringService();

  /// Trouve les meilleurs chauffeurs pour une demande (batch matching)
  /// Retourne une liste triée par score de matching décroissant
  Future<List<DriverMatch>> findBestDriversForBooking({
    required Booking booking,
    required double pickupLat,
    required double pickupLng,
    double initialRadiusKm = 5.0,
    int maxDrivers = 5,
  }) async {
    try {
      // 1. Récupérer les chauffeurs disponibles dans le rayon initial
      List<Driver> nearbyDrivers = await _firestoreService.getNearbyDrivers(
        latitude: pickupLat,
        longitude: pickupLng,
        maxDistanceKm: initialRadiusKm,
        serviceType: booking.serviceType,
        limit: 35, // Plus de chauffeurs pour que davantage voient la demande
      );

      if (nearbyDrivers.isEmpty) {
        // Élargir le rayon si aucun chauffeur trouvé
        nearbyDrivers = await _firestoreService.getNearbyDrivers(
          latitude: pickupLat,
          longitude: pickupLng,
          maxDistanceKm: initialRadiusKm * 2,
          serviceType: booking.serviceType,
          limit: 35,
        );
      }

      if (nearbyDrivers.isEmpty) {
        return [];
      }

      // 2. Calculer le score de matching pour chaque chauffeur
      final matches = <DriverMatch>[];
      final clientId = booking.clientId ?? '';
      final rejectedIds = booking.rejectedByDriverIds;

      for (final driver in nearbyDrivers) {
        if (rejectedIds.contains(driver.driverId)) continue;
        try {
          // Calculer la distance
          final driverLoc = driver.location;
          if (driverLoc == null) continue;

          final driverLat = (driverLoc['lat'] ?? driverLoc['latitude']) as num?;
          final driverLng =
              (driverLoc['lng'] ?? driverLoc['longitude'] ?? driverLoc['lon'])
                  as num?;

          if (driverLat == null || driverLng == null) continue;

          final distanceKm = _calculateDistance(
            pickupLat,
            pickupLng,
            driverLat.toDouble(),
            driverLng.toDouble(),
          );

          // Calculer le temps estimé d'arrivée (approximation : 1 km = 2 minutes)
          final estimatedMinutes = (distanceKm * 2).round().clamp(1, 60);

          // Calculer les scores
          final driverScore = await _scoringService.calculateDriverScore(
            driver.driverId,
          );
          final clientScore = clientId.isNotEmpty
              ? await _clientScoringService.calculateClientScore(clientId)
              : null;

          // Calculer le score de compatibilité bidirectionnel
          final compatibilityScore = await _clientScoringService
              .calculateBidirectionalCompatibilityScore(
                driverId: driver.driverId,
                clientId: clientId,
                distanceKm: distanceKm,
                driverRating: null, // Sera calculé dans le service
                driverScore: driverScore,
                clientScore: clientScore,
              );

          // Récupérer les stats pour les facteurs
          final stats = await _scoringService.getDriverStats(driver.driverId);
          final driverRating = stats['rating'] as double? ?? 0.0;

          // Calculer les facteurs de score pour l'affichage
          final scoreFactors = await _calculateScoreFactors(
            driverId: driver.driverId,
            clientId: clientId,
            distanceKm: distanceKm,
            driverRating: driverRating,
            driverScore: driverScore,
            clientScore: clientScore,
          );

          // Score final : compatibilité + score chauffeur + solde wallet
          final balance = await WalletService.getDriverBalance(driver.driverId);
          final minBal = GrowthConfigService.config.driverMinBalanceFcfa;
          final walletScore = balance >= minBal * 1.5
              ? 1.0
              : balance >= minBal
              ? 0.75
              : (balance / minBal).clamp(0.0, 0.4);
          final matchScore =
              (compatibilityScore * 0.55) +
              (driverScore * 0.25) +
              (walletScore * 0.20);

          matches.add(
            DriverMatch(
              driverId: driver.driverId,
              driver: driver,
              matchScore: matchScore,
              compatibilityScore: compatibilityScore,
              distanceKm: distanceKm,
              estimatedMinutes: estimatedMinutes,
              scoreFactors: scoreFactors,
            ),
          );
        } catch (e) {
          debugPrint('Erreur calcul match pour ${driver.driverId}: $e');
          continue;
        }
      }

      // 3. Trier par score décroissant
      matches.sort((a, b) => b.matchScore.compareTo(a.matchScore));

      // 4. Appliquer la priorité de la queue intelligente
      // Les meilleurs scores de matching sont déjà triés, on garde cet ordre
      // La queue intelligente sera appliquée au niveau du batch matching pour prioriser les demandes

      // 5. Retourner les meilleurs (maxDrivers)
      return matches.take(maxDrivers).toList();
    } catch (e) {
      debugPrint('Erreur matching intelligent: $e');
      return [];
    }
  }

  /// Calcule les facteurs de score pour l'affichage détaillé
  Future<Map<String, double>> _calculateScoreFactors({
    required String driverId,
    required String clientId,
    required double distanceKm,
    required double driverRating,
    required double driverScore,
    double? clientScore,
  }) async {
    final factors = <String, double>{};

    // Facteur distance (plus proche = meilleur)
    double distanceScore = 1.0;
    if (distanceKm <= 2.0) {
      distanceScore = 1.0;
    } else if (distanceKm <= 5.0) {
      distanceScore = 1.0 - ((distanceKm - 2.0) / 3.0) * 0.2;
    } else if (distanceKm <= 10.0) {
      distanceScore = 0.8 - ((distanceKm - 5.0) / 5.0) * 0.3;
    } else {
      distanceScore = (0.5 - ((distanceKm - 10.0) / 10.0) * 0.5).clamp(
        0.0,
        1.0,
      );
    }
    factors['distance'] = distanceScore * 100;

    // Facteur historique
    final historyScore = await _getHistoryScore(driverId, clientId);
    factors['history'] = historyScore * 100;

    // Facteur note chauffeur
    factors['rating'] = (driverRating / 5.0) * 100;

    // Facteur score global chauffeur
    factors['driverScore'] = driverScore * 100;

    // Facteur score client (si disponible)
    if (clientScore != null && clientId.isNotEmpty) {
      factors['clientScore'] = clientScore * 100;
    }

    return factors;
  }

  /// Calcule le score basé sur l'historique client-chauffeur
  /// Utilise le ClientScoringService pour le calcul réel (qui gère aussi l'historique)
  Future<double> _getHistoryScore(String driverId, String clientId) async {
    try {
      if (clientId.isEmpty) return 0.5;

      // Utiliser la méthode du client scoring service (qui gère l'historique bidirectionnel)
      return await _clientScoringService.getHistoryScore(driverId, clientId);
    } catch (e) {
      debugPrint('Erreur calcul historique: $e');
      // Fallback sur le driver scoring service pour compatibilité
      try {
        return await _scoringService.getHistoryScore(driverId, clientId);
      } catch (e2) {
        return 0.5;
      }
    }
  }

  /// Calcule la distance en km entre deux points (formule Haversine)
  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadius = 6371; // Rayon de la Terre en km
    final double dLat = _toRadians(lat2 - lat1);
    final double dLon = _toRadians(lon2 - lon1);

    final double a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  double _toRadians(double degrees) => degrees * (math.pi / 180);

  /// Envoie la demande aux meilleurs chauffeurs (batch matching)
  /// Retourne le nombre de chauffeurs notifiés
  ///
  /// [attempt] : 1 = première vague (FCM déjà géré par CF onCreate booking →
  /// `pushDelivered: true` pour éviter le double push). Relances = UID unique
  /// pour re-déclencher le push via onCreate inbox.
  Future<int> sendBatchMatching({
    required String bookingId,
    required List<DriverMatch> topDrivers,
    int attempt = 1,
  }) async {
    try {
      // Mettre à jour le booking avec les IDs des chauffeurs ciblés
      await _firestoreService.updateBooking(bookingId, {
        'batchMatchingDriverIds': topDrivers.map((m) => m.driverId).toList(),
        'batchMatchingSentAt': DateTime.now().toIso8601String(),
        'batchMatchingAttempt': attempt,
      });

      // Notifier explicitement les chauffeurs ciblés (push via Cloud Functions).
      var notified = 0;
      final notifiedIds = <String>[];
      final isFirstWave = attempt <= 1;
      final notificationUid = isFirstWave
          ? 'new_booking:$bookingId'
          : 'new_booking:$bookingId:a$attempt';
      for (final match in topDrivers) {
        try {
          await _firestoreService.addDriverNotification(
            driverId: match.driverId,
            title: 'Nouvelle demande de course',
            message:
                'Une course proche de vous est disponible. Ouvrez l\'app pour accepter.',
            bookingId: bookingId,
            type: 'new_booking',
            urgency: 'critical',
            screen: 'driver_requests',
            notificationUid: notificationUid,
            // Vague 1 : la CF booking onCreate envoie déjà le FCM.
            // Relances : laisser onCreate inbox pousser un rappel.
            pushDelivered: isFirstWave,
          );
          notified++;
          notifiedIds.add(match.driverId);
        } catch (e) {
          debugPrint('Notification chauffeur ${match.driverId}: $e');
        }
      }

      if (notifiedIds.isNotEmpty) {
        await MatchingMetricsService.recordOffersSent(
          bookingId: bookingId,
          driverIds: notifiedIds,
        );
      }

      return notified > 0 ? notified : topDrivers.length;
    } catch (e) {
      debugPrint('Erreur batch matching: $e');
      return 0;
    }
  }
}
