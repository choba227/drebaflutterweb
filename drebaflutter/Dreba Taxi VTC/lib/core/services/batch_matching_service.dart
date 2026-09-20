import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show debugPrint;
import '../models/booking_model.dart';
import '../utils/price_rounding_helper.dart';
import 'matching_service.dart' show DriverMatch, MatchingService;
import 'firestore_service.dart';
import 'intelligent_notification_service.dart';
import 'driver_preferences_service.dart';
import 'pricing_service.dart';

/// Service pour gérer le batch matching avec timeout et élargissement automatique
class BatchMatchingService {
  static const int defaultTimeoutSeconds = 90;
  static const double defaultInitialRadiusKm = 5.0;

  final MatchingService _matchingService = MatchingService();
  final FirestoreService _firestoreService = FirestoreService();
  final IntelligentNotificationService _intelligentNotificationService = IntelligentNotificationService();
  final DriverPreferencesService _preferencesService = DriverPreferencesService();

  /// Lance le batch matching avec timeout et élargissement automatique
  /// Retourne un stream qui émet les états du matching
  Stream<BatchMatchingState> startBatchMatching({
    required Booking booking,
    required double pickupLat,
    required double pickupLng,
    double initialRadiusKm = defaultInitialRadiusKm,
    int timeoutSeconds = defaultTimeoutSeconds,
    int maxDriversPerBatch = 10,
  }) async* {
    double currentRadius = initialRadiusKm;
    int attempt = 1;
    const maxAttempts = 3; // Maximum 3 tentatives avec élargissement
    final commissionPercent = PricingService.commissionPercentForCategory(
      PricingService.categoryFromBookingFields(
        taxiCategory: booking.taxiCategory,
        serviceType: booking.serviceType,
      ),
    );

    while (attempt <= maxAttempts) {
      debugPrint('Batch matching - Tentative $attempt, rayon: ${currentRadius}km');

      // Rayon initial adaptatif selon la densité chauffeurs
      if (attempt == 1) {
        final density = await _calculateSurgePricing(
          pickupLat: pickupLat,
          pickupLng: pickupLng,
          radiusKm: currentRadius,
          serviceType: booking.serviceType,
        );
        if (density >= 1.4) {
          currentRadius = (currentRadius * 0.8).clamp(3.0, 8.0);
        } else if (density <= 1.0) {
          currentRadius = (currentRadius * 1.2).clamp(5.0, 12.0);
        }
      }

      final existingBookingId = booking.bookingId;
      if (existingBookingId != null && existingBookingId.isNotEmpty) {
        final existing = await _firestoreService.getBooking(existingBookingId);
        if (existing != null && existing.status == 'cancelled') {
          yield BatchMatchingState(
            status: BatchMatchingStatus.failed,
            message: 'Demande annulée.',
            currentRadius: currentRadius,
            attempt: attempt,
          );
          return;
        }
        if (existing != null &&
            (existing.status == 'accepted' ||
                existing.status == 'in_progress')) {
          yield BatchMatchingState(
            status: BatchMatchingStatus.accepted,
            message: 'Chauffeur trouvé !',
            currentRadius: currentRadius,
            attempt: attempt,
          );
          return;
        }
      }

      // 1. Trouver les meilleurs chauffeurs
      final topDrivers = await _matchingService.findBestDriversForBooking(
        booking: booking,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        initialRadiusKm: currentRadius,
        maxDrivers: maxDriversPerBatch,
      );

      if (topDrivers.isEmpty) {
        // Aucun chauffeur trouvé, élargir le rayon
        yield BatchMatchingState(
          status: BatchMatchingStatus.expanding,
          message: 'Aucun chauffeur trouvé. Élargissement de la zone de recherche...',
          currentRadius: currentRadius,
          attempt: attempt,
        );

        currentRadius *= 1.5; // Élargir de 50%
        attempt++;
        await Future.delayed(const Duration(seconds: 2));
        continue;
      }

      // 2. Calculer le surge pricing si nécessaire
      final surgeMultiplier = await _calculateSurgePricing(
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        radiusKm: currentRadius,
        serviceType: booking.serviceType,
      );
      final basePrice = booking.estimatedPrice ?? 0.0;
      final effectivePrice = surgeMultiplier > 1.0
          ? PriceRoundingHelper.roundRidePrice(basePrice * surgeMultiplier)
          : basePrice;
      final requiredCommission = effectivePrice > 0
          ? PricingService.commissionOnAmountWithPercent(
              effectivePrice,
              commissionPercent,
            )
          : 0.0;

      // 3. Appliquer le surge au prix client verrouillé (offre/demande).
      if (booking.bookingId != null && surgeMultiplier > 1.0) {
        await _firestoreService.updateBooking(booking.bookingId!, {
          'surgeMultiplier': surgeMultiplier,
          'lockedPrice': effectivePrice,
          'quotedPrice': effectivePrice,
          'estimatedPrice': effectivePrice,
        });
      }

      // 4. Publier le booking si ce n'est pas déjà fait
      String bookingId = booking.bookingId ?? '';
      if (bookingId.isEmpty) {
        bookingId = await _firestoreService.createBooking(booking);
        debugPrint('Booking créé: $bookingId');
      }

      // 5. Filtrer les chauffeurs avec notifications intelligentes
      final driverIdsToNotify = await _intelligentNotificationService.filterDriversForNotification(
        driverIds: topDrivers.map((m) => m.driverId).toList(),
        booking: booking,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        requiredCommission: requiredCommission,
      );

      // Vérifier l'auto-accept pour les clients favoris
      String? autoAcceptedDriverId;
      String? failedAutoAcceptDriverId;
      if (booking.clientId != null && booking.clientId!.isNotEmpty) {
        for (final driverId in driverIdsToNotify) {
          final shouldAutoAccept = await _preferencesService.shouldAutoAccept(
            driverId: driverId,
            clientId: booking.clientId!,
          );
          if (shouldAutoAccept) {
            autoAcceptedDriverId = driverId;
            break;
          }
        }
      }

      // Si auto-accept, accepter immédiatement
      if (autoAcceptedDriverId != null) {
        try {
          await _firestoreService.acceptBooking(
            bookingId: bookingId,
            driverId: autoAcceptedDriverId,
            driverName: topDrivers.firstWhere((m) => m.driverId == autoAcceptedDriverId).driver.firstName,
            driverPhoneE164: topDrivers.firstWhere((m) => m.driverId == autoAcceptedDriverId).driver.phone,
          );
          final top5 = topDrivers.take(5).toList();
          yield BatchMatchingState(
            status: BatchMatchingStatus.accepted,
            message: 'Chauffeur trouvé (auto-accept) !',
            currentRadius: currentRadius,
            attempt: attempt,
            driversFound: topDrivers.length,
            driversNotified: driverIdsToNotify.length,
            topMatch: top5.isNotEmpty ? top5.first : null,
            topMatches: top5.isEmpty ? null : top5,
          );
          return;
        } catch (e) {
          debugPrint('Auto-accept échoué pour $autoAcceptedDriverId: $e');
          failedAutoAcceptDriverId = autoAcceptedDriverId;
          // Fallback: poursuivre le flux normal de notifications.
        }
      }

      // 6. Envoyer aux meilleurs chauffeurs (filtrés)
      final filteredDrivers = topDrivers
          .where((m) =>
              driverIdsToNotify.contains(m.driverId) &&
              m.driverId != failedAutoAcceptDriverId)
          .toList();

      if (topDrivers.isNotEmpty) {
        final previewTop = filteredDrivers.isEmpty
            ? topDrivers.take(5).toList()
            : filteredDrivers.take(5).toList();
        yield BatchMatchingState(
          status: BatchMatchingStatus.searching,
          message: 'Contact des chauffeurs à proximité…',
          currentRadius: currentRadius,
          attempt: attempt,
          driversFound: topDrivers.length,
          driversNotified: 0,
          topMatch: previewTop.isNotEmpty ? previewTop.first : null,
          topMatches: previewTop.isEmpty ? null : previewTop,
        );
      }

      final notifiedCount = await _matchingService.sendBatchMatching(
        bookingId: bookingId,
        topDrivers: filteredDrivers,
        attempt: attempt,
      );
      final top5 = filteredDrivers.isEmpty
          ? (topDrivers.take(5).toList())
          : filteredDrivers.take(5).toList();
      final best = top5.isNotEmpty ? top5.first : (topDrivers.isNotEmpty ? topDrivers.first : null);

      yield BatchMatchingState(
        status: BatchMatchingStatus.searching,
        message: 'Recherche de chauffeur en cours...',
        currentRadius: currentRadius,
        attempt: attempt,
        driversFound: topDrivers.length,
        driversNotified: notifiedCount,
        topMatch: best,
        topMatches: top5.isEmpty ? null : top5,
      );

      // 6. Attendre la réponse avec timeout
      final accepted = await _waitForAcceptance(
        bookingId: bookingId,
        timeoutSeconds: timeoutSeconds,
      );

      if (accepted) {
        // Un chauffeur a accepté !
        yield BatchMatchingState(
          status: BatchMatchingStatus.accepted,
          message: 'Chauffeur trouvé !',
          currentRadius: currentRadius,
          attempt: attempt,
          driversFound: topDrivers.length,
          driversNotified: notifiedCount,
        );
        return; // Succès, arrêter le matching
      }

      // Timeout : aucun chauffeur n'a accepté
      if (attempt < maxAttempts) {
        yield BatchMatchingState(
          status: BatchMatchingStatus.timeout,
          message: 'Aucune réponse. Élargissement de la zone...',
          currentRadius: currentRadius,
          attempt: attempt,
        );

        // Élargir le rayon pour la prochaine tentative
        currentRadius *= 1.5;
        attempt++;
        await Future.delayed(const Duration(seconds: 2));
      } else {
        // Maximum d'essais atteint
        yield BatchMatchingState(
          status: BatchMatchingStatus.failed,
          message: 'Aucun chauffeur disponible pour le moment.',
          currentRadius: currentRadius,
          attempt: attempt,
        );
        return;
      }
    }
  }

  /// Attend qu'un chauffeur accepte la demande (avec timeout)
  Future<bool> _waitForAcceptance({
    required String bookingId,
    required int timeoutSeconds,
  }) async {
    final initial = await _firestoreService.getBooking(bookingId);
    if (initial != null &&
        (initial.status == 'accepted' || initial.status == 'in_progress')) {
      return true;
    }

    final completer = Completer<bool>();
    Timer? timeoutTimer;
    StreamSubscription<Booking?>? subscription;

    // Timeout
    timeoutTimer = Timer(Duration(seconds: timeoutSeconds), () {
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    });

    // Écouter les changements du booking
    subscription = _firestoreService.watchBooking(bookingId).listen((booking) {
      if (booking != null && booking.status == 'cancelled') {
        if (!completer.isCompleted) {
          completer.complete(false);
        }
        return;
      }
      if (booking != null &&
          (booking.status == 'accepted' || booking.status == 'in_progress')) {
        if (!completer.isCompleted) {
          completer.complete(true);
        }
      }
    });

    try {
      final result = await completer.future;
      return result;
    } finally {
      timeoutTimer.cancel();
      await subscription.cancel();
    }
  }

  /// Calcule le multiplicateur de surge pricing basé sur l'offre/demande
  Future<double> _calculateSurgePricing({
    required double pickupLat,
    required double pickupLng,
    required double radiusKm,
    String? serviceType,
  }) async {
    try {
      // Récupérer le nombre de chauffeurs disponibles dans la zone
      final availableDrivers = await _firestoreService.getNearbyDrivers(
        latitude: pickupLat,
        longitude: pickupLng,
        maxDistanceKm: radiusKm,
        serviceType: serviceType,
        limit: 50,
      );

      // Récupérer le nombre de demandes en attente dans la zone
      // Utiliser le stream et prendre la première valeur
      final pendingBookingsStream = _firestoreService.watchPendingBookings(serviceType);
      final pendingBookingsSnapshot = await pendingBookingsStream.first;
      final pendingBookings = pendingBookingsSnapshot.where((b) {
        final pickup = b.pickupLocation;
        if (pickup.isEmpty) return false;
        final lat = pickup['lat'] ?? pickup['latitude'];
        final lng = pickup['lng'] ?? pickup['longitude'] ?? pickup['lon'];
        if (lat == null || lng == null) return false;
        final pickLat = (lat is num) ? lat.toDouble() : 0.0;
        final pickLng = (lng is num) ? lng.toDouble() : 0.0;
        final distance = _calculateDistance(pickupLat, pickupLng, pickLat, pickLng);
        return distance <= radiusKm;
      }).toList();

      final driversCount = availableDrivers.length;
      final bookingsCount = pendingBookings.length;

      // Calculer le ratio offre/demande
      // Si ratio < 0.5 (moins de chauffeurs que de demandes), appliquer surge
      if (driversCount == 0) {
        return 1.5; // Pas de chauffeurs = surge élevé
      }

      final ratio = driversCount / (bookingsCount + 1); // +1 pour éviter division par 0

      if (ratio < 0.3) {
        return 1.5; // Très peu de chauffeurs = surge élevé
      } else if (ratio < 0.5) {
        return 1.3; // Peu de chauffeurs = surge moyen
      } else if (ratio < 0.7) {
        return 1.15; // Ratio moyen = petit surge
      }

      return 1.0; // Ratio normal = pas de surge
    } catch (e) {
      debugPrint('Erreur calcul surge pricing: $e');
      return 1.0; // Par défaut, pas de surge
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

/// État du batch matching
class BatchMatchingState {
  final BatchMatchingStatus status;
  final String message;
  final double currentRadius;
  final int attempt;
  final int? driversFound;
  final int? driversNotified;
  /// Meilleur match (premier de la liste).
  final DriverMatch? topMatch;
  /// Liste des meilleurs chauffeurs trouvés (max 5), triés par score ; le premier = topMatch.
  final List<DriverMatch>? topMatches;

  BatchMatchingState({
    required this.status,
    required this.message,
    required this.currentRadius,
    required this.attempt,
    this.driversFound,
    this.driversNotified,
    this.topMatch,
    this.topMatches,
  });
}

enum BatchMatchingStatus {
  searching, // Recherche en cours
  expanding, // Élargissement de la zone
  timeout, // Timeout sans réponse
  accepted, // Chauffeur accepté
  failed, // Échec (max tentatives atteint)
}
