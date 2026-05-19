import 'package:flutter/foundation.dart' show debugPrint;
import '../models/booking_model.dart';
import 'client_scoring_service.dart';

/// Service pour la queue intelligente des demandes
/// Priorise selon : urgence, type de service, score client
class IntelligentQueueService {
  final ClientScoringService _clientScoringService = ClientScoringService();

  /// Calcule le score de priorité d'une demande (0.0 - 1.0)
  /// Plus le score est élevé, plus la demande est prioritaire
  Future<double> calculatePriorityScore(Booking booking) async {
    try {
      double score = 0.0;

      // 1. Urgence (heure de pickup proche) - 40% du score
      final urgencyScore = _calculateUrgencyScore(booking);
      score += urgencyScore * 0.4;

      // 2. Type de service - 30% du score
      final serviceTypeScore = _calculateServiceTypeScore(booking.serviceType);
      score += serviceTypeScore * 0.3;

      // 3. Score client (fiabilité) - 20% du score
      final clientScore = booking.clientId != null && booking.clientId!.isNotEmpty
          ? await _clientScoringService.calculateClientScore(booking.clientId!)
          : 0.5;
      score += clientScore * 0.2;

      // 4. Temps d'attente - 10% du score
      final waitingTimeScore = _calculateWaitingTimeScore(booking);
      score += waitingTimeScore * 0.1;

      return score.clamp(0.0, 1.0);
    } catch (e) {
      debugPrint('Erreur calcul priorité: $e');
      return 0.5; // Score par défaut
    }
  }

  /// Calcule le score d'urgence basé sur l'heure de pickup
  double _calculateUrgencyScore(Booking booking) {
    if (booking.scheduledDateTime == null) {
      // Course immédiate = très urgente
      return 1.0;
    }

    final now = DateTime.now();
    final scheduledTime = booking.scheduledDateTime!;
    final minutesUntilPickup = scheduledTime.difference(now).inMinutes;

    // Moins de 15 minutes = très urgent
    if (minutesUntilPickup <= 15) return 1.0;
    // 15-30 minutes = urgent
    if (minutesUntilPickup <= 30) return 0.8;
    // 30-60 minutes = moyen
    if (minutesUntilPickup <= 60) return 0.6;
    // Plus d'une heure = moins urgent
    return 0.4;
  }

  /// Calcule le score basé sur le type de service
  double _calculateServiceTypeScore(String? serviceType) {
    switch (serviceType?.toUpperCase()) {
      case 'VIP':
        return 1.0; // Priorité maximale
      case 'STANDARD':
        return 0.7;
      case 'SIMPLE':
        return 0.5;
      default:
        return 0.5;
    }
  }

  /// Calcule le score basé sur le temps d'attente
  double _calculateWaitingTimeScore(Booking booking) {
    if (booking.createdAt == null) return 0.5;

    final now = DateTime.now();
    final waitingMinutes = now.difference(booking.createdAt!).inMinutes;

    // Plus de 10 minutes d'attente = priorité élevée
    if (waitingMinutes >= 10) return 1.0;
    // 5-10 minutes = priorité moyenne
    if (waitingMinutes >= 5) return 0.7;
    // Moins de 5 minutes = priorité normale
    return 0.5;
  }

  /// Trie une liste de bookings par priorité (ordre décroissant)
  Future<List<Booking>> sortByPriority(List<Booking> bookings) async {
    final bookingsWithScores = <MapEntry<Booking, double>>[];

    for (final booking in bookings) {
      final score = await calculatePriorityScore(booking);
      bookingsWithScores.add(MapEntry(booking, score));
    }

    // Trier par score décroissant
    bookingsWithScores.sort((a, b) => b.value.compareTo(a.value));

    return bookingsWithScores.map((e) => e.key).toList();
  }
}
