import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Garde-fou compte client : blocage après 5 annulations de courses.
class ClientAccountGuardService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static const int blockThreshold = 5;
  static const String _clientsCollection = 'clients';
  static const String _cancellationsCollection = 'clientCancellationEvents';
  static const String _clientNotificationsCollection = 'clientNotifications';

  Future<void> recordCancellationAndCheckBlock({
    required String clientId,
    required String bookingId,
    String? cancelReason,
    String? cancelReasonCustom,
    String? rideStatus,
    String? pickupAddress,
    String? destinationAddress,
  }) async {
    if (clientId.isEmpty) return;

    await _firestore.collection(_cancellationsCollection).add({
      'clientId': clientId,
      'bookingId': bookingId,
      if (cancelReason != null) 'cancelReason': cancelReason,
      if (cancelReasonCustom != null && cancelReasonCustom.trim().isNotEmpty)
        'cancelReasonCustom': cancelReasonCustom.trim(),
      if (rideStatus != null) 'rideStatus': rideStatus,
      if (pickupAddress != null) 'pickupAddress': pickupAddress,
      if (destinationAddress != null) 'destinationAddress': destinationAddress,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await _notifyAdminCancellation(clientId, bookingId);

    final count = await getCancellationCount(clientId);
    if (count >= blockThreshold) {
      await blockClient(
        clientId: clientId,
        cancellationCount: count,
        lastBookingId: bookingId,
        lastCancelReason: cancelReasonCustom ?? cancelReason,
      );
    }
  }

  Future<int> getCancellationCount(String clientId) async {
    try {
      final snap = await _firestore
          .collection(_cancellationsCollection)
          .where('clientId', isEqualTo: clientId)
          .get();
      return snap.size;
    } catch (e) {
      debugPrint('ClientAccountGuardService getCancellationCount: $e');
      return 0;
    }
  }

  Future<void> blockClient({
    required String clientId,
    required int cancellationCount,
    required String lastBookingId,
    String? lastCancelReason,
  }) async {
    final clientRef = _firestore.collection(_clientsCollection).doc(clientId);
    final clientSnap = await clientRef.get();
    if (!clientSnap.exists) return;
    if (clientSnap.data()?['isBlocked'] == true) return;

    final data = clientSnap.data() ?? {};
    final firstName = (data['firstName'] ?? '').toString().trim();
    final lastName = (data['lastName'] ?? '').toString().trim();
    final phone = (data['phone'] ?? clientId).toString();
    final fullName = [firstName, lastName].where((s) => s.isNotEmpty).join(' ');

    final detail =
        'Bonjour, votre compte Dréba Taxi a été temporairement suspendu après '
        '$cancellationCount annulations de courses. '
        'Nous comprenons que des imprévus arrivent ; pour protéger nos chauffeurs '
        'et garantir un service fiable, un seuil d\'annulations a été atteint. '
        'Contactez Dréba pour débloquer votre compte — nous vous répondrons rapidement.';

    await clientRef.set({
      'isBlocked': true,
      'blockedAt': FieldValue.serverTimestamp(),
      'blockReason': 'cancellations',
      'blockMessage': detail,
      'blockMeta': {
        'cancellationCount': cancellationCount,
        'lastBookingId': lastBookingId,
        if (lastCancelReason != null) 'lastCancelReason': lastCancelReason,
        'clientName': fullName.isNotEmpty ? fullName : 'Client',
        'clientPhone': phone,
      },
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final phoneE164 = phone.startsWith('+') ? phone : '+227$phone';

    await _firestore.collection('adminNotifications').add({
      'type': 'client_auto_blocked',
      'title': 'Compte client bloqué automatiquement',
      'message':
          'Client $fullName ($phone) — $cancellationCount annulations. Dernière course: $lastBookingId.',
      'clientId': clientId,
      'bookingId': lastBookingId,
      'cancellationCount': cancellationCount,
      'status': 'new',
      'priority': 'high',
      'createdAt': FieldValue.serverTimestamp(),
      'read': false,
    });

    await _firestore
        .collection(_clientNotificationsCollection)
        .doc(phoneE164)
        .collection('items')
        .add({
      'title': 'Compte suspendu',
      'message': detail,
      'type': 'account_blocked',
      'blockReason': 'cancellations',
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> unblockClient(String clientId) async {
    await _firestore.collection(_clientsCollection).doc(clientId).set({
      'isBlocked': false,
      'unblockedAt': FieldValue.serverTimestamp(),
      'blockReason': FieldValue.delete(),
      'blockMessage': FieldValue.delete(),
      'blockMeta': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _notifyAdminCancellation(
      String clientId, String bookingId) async {
    try {
      final count = await getCancellationCount(clientId);
      await _firestore.collection('adminNotifications').add({
        'type': 'client_cancellation',
        'title': 'Annulation client',
        'message':
            'Annulation enregistrée ($count/$blockThreshold avant blocage auto).',
        'clientId': clientId,
        'bookingId': bookingId,
        'cancellationCount': count,
        'status': 'new',
        'priority': count >= blockThreshold - 1 ? 'high' : 'medium',
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
      });
    } catch (e) {
      debugPrint('ClientAccountGuardService _notifyAdminCancellation: $e');
    }
  }
}
