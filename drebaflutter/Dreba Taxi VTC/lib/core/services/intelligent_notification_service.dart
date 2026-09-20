import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../models/booking_model.dart';
import 'driver_preferences_service.dart';
import 'firestore_service.dart';
import 'wallet_service.dart';
import 'pricing_service.dart';

/// Service pour les notifications intelligentes
/// Ne notifie que si le chauffeur est disponible et correspond aux critères
class IntelligentNotificationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final DriverPreferencesService _preferencesService = DriverPreferencesService();
  final FirestoreService _firestoreService = FirestoreService();
  static double get _kMinBalanceToReceiveRequests =>
      WalletService.minBalanceToOperateFCFA;

  /// Vérifie si un chauffeur doit recevoir une notification pour une demande
  Future<bool> shouldNotifyDriver({
    required String driverId,
    required Booking booking,
    required double pickupLat,
    required double pickupLng,
    double? requiredCommission,
  }) async {
    try {
      // 1. Vérifier que le chauffeur existe et est en ligne
      final driver = await _firestoreService.getDriver(driverId);
      if (driver == null) {
        debugPrint('Chauffeur $driverId introuvable');
        return false;
      }

      if (!driver.isOnline) {
        debugPrint('Chauffeur $driverId hors ligne');
        return false;
      }

      if (driver.isBlocked == true) {
        debugPrint('Chauffeur $driverId bloqué');
        return false;
      }

      if (driver.isOccupied == true) {
        debugPrint('Chauffeur $driverId occupé');
        return false;
      }

      // 2. Vérifier les refus récents (trop de refus = ne pas notifier pendant un moment)
      final recentRejections = await _getRecentRejections(driverId);
      if (recentRejections >= 8) {
        debugPrint('Chauffeur $driverId a trop de refus récents ($recentRejections)');
        return false;
      }

      // 3. Vérifier les préférences du chauffeur
      final matchesPreferences = await _preferencesService.matchesPreferences(
        driverId: driverId,
        serviceType: booking.serviceType,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        scheduledDateTime: booking.scheduledDateTime,
      );

      if (!matchesPreferences) {
        debugPrint('Demande ne correspond pas aux préférences du chauffeur $driverId');
        return false;
      }

      // 4. Vérifier le solde du chauffeur (doit avoir assez de crédits)
      try {
        final balance = await WalletService.getDriverBalance(driverId);
        final estimatedPrice = booking.estimatedPrice ?? 0.0;
        final category = PricingService.categoryFromBookingFields(
          taxiCategory: booking.taxiCategory,
          serviceType: booking.serviceType,
        );
        final computedCommission = estimatedPrice > 0
            ? await PricingService.calculateCommission(
                estimatedPrice,
                serviceCategory: category,
              )
            : 0.0;
        final commissionThreshold = requiredCommission ?? computedCommission;
        final requiredBalance = commissionThreshold > _kMinBalanceToReceiveRequests
            ? commissionThreshold
            : _kMinBalanceToReceiveRequests;

        if (balance < requiredBalance) {
          debugPrint('Chauffeur $driverId solde insuffisant ($balance)');
          return false;
        }
      } catch (e) {
        debugPrint('Erreur vérification solde chauffeur: $e');
        // Continuer même en cas d'erreur de solde
      }

      return true;
    } catch (e) {
      debugPrint('Erreur vérification notification intelligente: $e');
      return false; // En cas d'erreur, ne pas notifier
    }
  }

  /// Récupère le nombre de refus récents (dernières 30 minutes)
  Future<int> _getRecentRejections(String driverId) async {
    try {
      final thirtyMinutesAgo = DateTime.now().subtract(const Duration(minutes: 30));
      
      final rejections = await _firestore
          .collection('bookings')
          .where('rejectedByDriverIds', arrayContains: driverId)
          .where('updatedAt', isGreaterThan: Timestamp.fromDate(thirtyMinutesAgo))
          .get();

      return rejections.docs.length;
    } catch (e) {
      debugPrint('Erreur récupération refus récents: $e');
      return 0;
    }
  }

  /// Enregistre un refus pour tracking
  Future<void> recordRejection({
    required String driverId,
    required String bookingId,
  }) async {
    try {
      await _firestore.collection('bookings').doc(bookingId).update({
        'rejectedByDriverIds': FieldValue.arrayUnion([driverId]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Erreur enregistrement refus: $e');
    }
  }

  /// Filtre une liste de chauffeurs pour ne garder que ceux qui doivent être notifiés
  Future<List<String>> filterDriversForNotification({
    required List<String> driverIds,
    required Booking booking,
    required double pickupLat,
    required double pickupLng,
    double? requiredCommission,
  }) async {
    final filteredIds = <String>[];
    
    for (final driverId in driverIds) {
      final shouldNotify = await shouldNotifyDriver(
        driverId: driverId,
        booking: booking,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        requiredCommission: requiredCommission,
      );
      
      if (shouldNotify) {
        filteredIds.add(driverId);
      }
    }
    
    return filteredIds;
  }
}
