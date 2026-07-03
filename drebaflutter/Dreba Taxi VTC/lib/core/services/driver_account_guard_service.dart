import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Garde-fou compte chauffeur : blocage automatique (sans pénalités financières).
/// - 5 annulations de courses déjà acceptées
/// - 5 signalements clients
class DriverAccountGuardService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static const int blockThreshold = 5;
  static const String _penaltiesCollection = 'driverPenalties';
  static const String _reportsCollection = 'driverReports';
  static const String _driversCollection = 'drivers';
  static const String _driverNotificationsCollection = 'driverNotifications';

  /// Vérifie le seuil d'annulations et bloque si nécessaire (après enregistrement pénalité).
  Future<void> checkCancellationBlockThreshold({
    required String driverId,
    required String bookingId,
  }) async {
    await _notifyAdminCancellation(driverId, bookingId);

    final count = await getAcceptedCancellationCount(driverId);
    if (count >= blockThreshold) {
      await blockDriver(
        driverId: driverId,
        reason: 'cancellations',
        detail:
            'Vous avez annulé $count courses après les avoir acceptées. Contactez Dréba pour débloquer votre compte.',
      );
    }
  }

  /// Signalement client → chauffeur.
  Future<void> reportDriver({
    required String driverId,
    required String clientId,
    required String bookingId,
    required String reason,
    String? comment,
  }) async {
    if (driverId.isEmpty || clientId.isEmpty) return;

    final existing = await _firestore
        .collection(_reportsCollection)
        .where('driverId', isEqualTo: driverId)
        .where('clientId', isEqualTo: clientId)
        .where('bookingId', isEqualTo: bookingId)
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) return;

    await _firestore.collection(_reportsCollection).add({
      'driverId': driverId,
      'clientId': clientId,
      'bookingId': bookingId,
      'reason': reason,
      if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
      'status': 'new',
      'createdAt': FieldValue.serverTimestamp(),
    });

    await _firestore.collection('adminNotifications').add({
      'type': 'driver_report',
      'title': 'Signalement chauffeur',
      'message': 'Un client a signalé un chauffeur ($reason).',
      'driverId': driverId,
      'bookingId': bookingId,
      'clientId': clientId,
      'status': 'new',
      'priority': 'high',
      'createdAt': FieldValue.serverTimestamp(),
      'read': false,
    });

    final count = await getClientReportCount(driverId);
    if (count >= blockThreshold) {
      await blockDriver(
        driverId: driverId,
        reason: 'reports',
        detail:
            'Votre compte a reçu $count signalements de clients. Contactez Dréba pour le débloquer.',
      );
    }
  }

  Future<int> getAcceptedCancellationCount(String driverId) async {
    try {
      final cycleStart = await _getPenaltyCycleStart(driverId);
      final snap = await _firestore
          .collection(_penaltiesCollection)
          .where('driverId', isEqualTo: driverId)
          .where('type', whereIn: [
            'cancellation_early',
            'cancellation_late',
            'cancellation_after_arrival',
            'cancellation',
          ])
          .get();
      return snap.docs.where((doc) {
        if (cycleStart == null) return true;
        final created = doc.data()['createdAt'];
        if (created is! Timestamp) return false;
        return !created.toDate().isBefore(cycleStart);
      }).length;
    } catch (e) {
      debugPrint('DriverAccountGuardService getAcceptedCancellationCount: $e');
      return 0;
    }
  }

  Future<DateTime?> _getPenaltyCycleStart(String driverId) async {
    try {
      final snap =
          await _firestore.collection(_driversCollection).doc(driverId).get();
      final ts = snap.data()?['penaltyCycleStartedAt'];
      if (ts is Timestamp) return ts.toDate();
    } catch (e) {
      debugPrint('DriverAccountGuardService _getPenaltyCycleStart: $e');
    }
    return null;
  }

  Future<int> getClientReportCount(String driverId) async {
    try {
      final snap = await _firestore
          .collection(_reportsCollection)
          .where('driverId', isEqualTo: driverId)
          .get();
      return snap.size;
    } catch (e) {
      debugPrint('DriverAccountGuardService getClientReportCount: $e');
      return 0;
    }
  }

  Future<void> blockDriver({
    required String driverId,
    required String reason,
    required String detail,
  }) async {
    final driverRef = _firestore.collection(_driversCollection).doc(driverId);
    final driverSnap = await driverRef.get();
    if (!driverSnap.exists) return;
    if (driverSnap.data()?['isBlocked'] == true) return;

    await driverRef.set({
      'isBlocked': true,
      'isOnline': false,
      'blockedAt': FieldValue.serverTimestamp(),
      'blockReason': reason,
      'blockMessage': detail,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _firestore.collection('adminNotifications').add({
      'type': 'driver_auto_blocked',
      'title': 'Compte chauffeur bloqué automatiquement',
      'message': detail,
      'driverId': driverId,
      'blockReason': reason,
      'status': 'new',
      'priority': 'high',
      'createdAt': FieldValue.serverTimestamp(),
      'read': false,
    });

    await _firestore
        .collection(_driverNotificationsCollection)
        .doc(driverId)
        .collection('items')
        .add({
      'title': 'Compte suspendu',
      'message': detail,
      'type': 'account_blocked',
      'blockReason': reason,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> unblockDriver(String driverId) async {
    await _firestore.collection(_driversCollection).doc(driverId).set({
      'isBlocked': false,
      'unblockedAt': FieldValue.serverTimestamp(),
      'penaltyCycleStartedAt': FieldValue.serverTimestamp(),
      'blockReason': FieldValue.delete(),
      'blockMessage': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _notifyAdminCancellation(
      String driverId, String bookingId) async {
    try {
      final count = await getAcceptedCancellationCount(driverId);
      await _firestore.collection('adminNotifications').add({
        'type': 'driver_cancellation',
        'title': 'Annulation chauffeur',
        'message':
            'Annulation enregistrée ($count/$blockThreshold avant blocage auto).',
        'driverId': driverId,
        'bookingId': bookingId,
        'cancellationCount': count,
        'status': 'new',
        'priority': count >= blockThreshold - 1 ? 'high' : 'medium',
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
      });
    } catch (e) {
      debugPrint('DriverAccountGuardService _notifyAdminCancellation: $e');
    }
  }
}
