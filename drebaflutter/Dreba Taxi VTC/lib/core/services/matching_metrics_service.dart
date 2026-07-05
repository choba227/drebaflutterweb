import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Métriques offres de course → taux d'acceptation chauffeur.
class MatchingMetricsService {
  MatchingMetricsService._();

  static final _firestore = FirebaseFirestore.instance;

  static Future<void> recordOffersSent({
    required String bookingId,
    required List<String> driverIds,
  }) async {
    if (driverIds.isEmpty) return;
    try {
      final batch = _firestore.batch();
      for (final driverId in driverIds) {
        final ref = _firestore.collection('drivers').doc(driverId);
        batch.set(
          ref,
          {
            'matchingOffersReceived': FieldValue.increment(1),
            'lastMatchingOfferAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        final offerRef = _firestore
            .collection('matchingOffers')
            .doc('${bookingId}_$driverId');
        batch.set(offerRef, {
          'bookingId': bookingId,
          'driverId': driverId,
          'sentAt': FieldValue.serverTimestamp(),
          'outcome': 'pending',
        });
      }
      await batch.commit();
    } catch (e) {
      debugPrint('MatchingMetricsService recordOffersSent: $e');
    }
  }

  static Future<void> recordAccepted({
    required String driverId,
    required String bookingId,
  }) async {
    try {
      await _firestore.collection('drivers').doc(driverId).set({
        'matchingOffersAccepted': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await _firestore
          .collection('matchingOffers')
          .doc('${bookingId}_$driverId')
          .set({
        'outcome': 'accepted',
        'respondedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('MatchingMetricsService recordAccepted: $e');
    }
  }

  static Future<void> recordRejected({
    required String driverId,
    required String bookingId,
  }) async {
    try {
      await _firestore.collection('drivers').doc(driverId).set({
        'matchingOffersRejected': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await _firestore
          .collection('matchingOffers')
          .doc('${bookingId}_$driverId')
          .set({
        'outcome': 'rejected',
        'respondedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('MatchingMetricsService recordRejected: $e');
    }
  }
}
