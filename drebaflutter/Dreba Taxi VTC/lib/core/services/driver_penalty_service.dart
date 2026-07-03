import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'driver_account_guard_service.dart';
import 'pricing_service.dart';

/// Suivi des annulations chauffeur — sans pénalités financières.
/// Blocage automatique du compte après 5 annulations (via [DriverAccountGuardService]).
class DriverPenaltyService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final DriverAccountGuardService _guard = DriverAccountGuardService();
  static const String _penaltiesCollection = 'driverPenalties';
  static const String _transactionsCollection = 'transactions';
  static const String _clientNotificationsCollection = 'clientNotifications';
  static const String _clientWalletsCollection = 'clientWallets';

  int _calculateTimeSinceAcceptance(DateTime? acceptedAt) {
    if (acceptedAt == null) return 0;
    return DateTime.now().difference(acceptedAt).inMinutes;
  }

  /// Enregistre l'annulation, rembourse 100 % de la commission, vérifie le seuil de blocage.
  Future<Map<String, dynamic>> applyDriverCancellationPenalty({
    required String driverId,
    required String bookingId,
    required Map<String, dynamic> bookingData,
    String? cancellationReason,
  }) async {
    try {
      final ridePrice = (bookingData['estimatedPrice'] as num?)?.toDouble() ??
          (bookingData['ridePrice'] as num?)?.toDouble() ??
          (bookingData['price'] as num?)?.toDouble() ??
          0.0;
      final commission = await PricingService.calculateCommission(ridePrice);
      final acceptedAt = bookingData['acceptedAt'] as Timestamp?;
      final acceptedAtDateTime = acceptedAt?.toDate();
      final rideStatus = bookingData['rideStatus'] as String? ?? '';
      final clientId = bookingData['clientId'] as String?;

      final minutesSinceAcceptance =
          _calculateTimeSinceAcceptance(acceptedAtDateTime);

      String penaltyType = 'cancellation';
      String penaltyDescription = 'Annulation après acceptation';

      if (rideStatus == 'arrived' ||
          rideStatus == 'driver_arrived' ||
          rideStatus == 'arrived_destination') {
        penaltyType = 'cancellation_after_arrival';
        penaltyDescription = 'Annulation après arrivée au point de prise en charge';
      } else if (minutesSinceAcceptance < 5) {
        penaltyType = 'cancellation_early';
        penaltyDescription =
            'Annulation dans les $minutesSinceAcceptance premières minutes';
      } else {
        penaltyType = 'cancellation_late';
        penaltyDescription = 'Annulation après $minutesSinceAcceptance minutes';
      }

      // Remboursement intégral de la commission (aucune pénalité financière)
      final commissionRefund = commission;

      final penaltyRef = await _firestore.collection(_penaltiesCollection).add({
        'driverId': driverId,
        'bookingId': bookingId,
        'clientId': clientId,
        'type': penaltyType,
        'amount': 0,
        'commissionAmount': commission,
        'commissionRefunded': commissionRefund,
        'penaltyKept': 0,
        'ridePrice': ridePrice,
        'minutesSinceAcceptance': minutesSinceAcceptance,
        'reason': cancellationReason ?? 'Non spécifié',
        'status': 'recorded',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (commissionRefund > 0) {
        await _firestore.runTransaction((transaction) async {
          final creditRef =
              _firestore.collection('driverCredits').doc(driverId);
          final creditSnap = await transaction.get(creditRef);
          final currentBalance =
              (creditSnap.data()?['balance'] as num?)?.toDouble() ?? 0.0;

          transaction.set(
            creditRef,
            {
              'driverId': driverId,
              'balance': currentBalance + commissionRefund,
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );

          final txRef = _firestore.collection(_transactionsCollection).doc();
          transaction.set(txRef, {
            'driverId': driverId,
            'bookingId': bookingId,
            'type': 'commission_refund',
            'amount': commissionRefund,
            'penaltyKept': 0,
            'description':
                'Remboursement commission (annulation) : $penaltyDescription',
            'status': 'completed',
            'timestamp': FieldValue.serverTimestamp(),
            'createdAt': FieldValue.serverTimestamp(),
          });
        });

        await _firestore.collection('bookings').doc(bookingId).update({
          'commissionRefunded': true,
          'commissionRefundedAt': FieldValue.serverTimestamp(),
          'commissionRefundedAmount': commissionRefund,
        });
      }

      await _sendDriverCancellationNotification(
        driverId: driverId,
        bookingId: bookingId,
        commissionRefunded: commissionRefund,
        description: penaltyDescription,
        reason: cancellationReason,
      );

      if (clientId != null && acceptedAtDateTime != null) {
        final compensationAmount = (ridePrice * 0.1).clamp(0.0, 500.0);
        await _compensateClient(
          clientId: clientId,
          bookingId: bookingId,
          amount: compensationAmount,
          driverId: driverId,
        );
      }

      await _guard.checkCancellationBlockThreshold(
        driverId: driverId,
        bookingId: bookingId,
      );

      final cancellationCount =
          await _guard.getAcceptedCancellationCount(driverId);

      return {
        'success': true,
        'penaltyId': penaltyRef.id,
        'penaltyAmount': 0,
        'commissionAmount': commission,
        'commissionRefunded': commissionRefund,
        'penaltyKept': 0,
        'cancellationCount': cancellationCount,
        'minutesSinceAcceptance': minutesSinceAcceptance,
      };
    } catch (e) {
      debugPrint('DriverPenaltyService applyDriverCancellationPenalty: $e');
      rethrow;
    }
  }

  Future<void> _sendDriverCancellationNotification({
    required String driverId,
    required String bookingId,
    required double commissionRefunded,
    required String description,
    String? reason,
  }) async {
    try {
      final count = await _guard.getAcceptedCancellationCount(driverId);
      final remaining =
          (DriverAccountGuardService.blockThreshold - count).clamp(0, 999);

      final message = StringBuffer()
        ..writeln('Annulation enregistrée.')
        ..writeln()
        ..writeln(
            'Commission remboursée : ${commissionRefunded.toStringAsFixed(0)} FCFA.')
        ..writeln()
        ..writeln(
            'Attention : après ${DriverAccountGuardService.blockThreshold} annulations de courses acceptées, votre compte sera suspendu.')
        ..writeln('Annulations : $count/${DriverAccountGuardService.blockThreshold}'
            '${remaining > 0 ? ' ($remaining restante(s) avant suspension)' : ''}.')
        ..writeln()
        ..writeln('Raison : $description')
        ..write(reason != null ? '\nVotre raison : $reason' : '');

      await _firestore
          .collection('driverNotifications')
          .doc(driverId)
          .collection('items')
          .add({
        'title': 'Annulation enregistrée',
        'message': message.toString(),
        'type': 'cancellation_warning',
        'bookingId': bookingId,
        'commissionRefunded': commissionRefunded,
        'cancellationCount': count,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint(
          'DriverPenaltyService _sendDriverCancellationNotification: $e');
    }
  }

  Future<void> _compensateClient({
    required String clientId,
    required String bookingId,
    required double amount,
    required String driverId,
  }) async {
    try {
      if (clientId.isEmpty || amount <= 0) return;

      final walletRef =
          _firestore.collection(_clientWalletsCollection).doc(clientId);
      await _firestore.runTransaction((transaction) async {
        final walletSnap = await transaction.get(walletRef);
        final currentBalance =
            (walletSnap.data()?['balance'] as num?)?.toDouble() ?? 0.0;

        transaction.set(
          walletRef,
          {
            'balance': currentBalance + amount,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );

        final txRef = _firestore.collection('walletTransactions').doc();
        transaction.set(txRef, {
          'clientId': clientId,
          'bookingId': bookingId,
          'type': 'credit',
          'amount': amount,
          'description': 'Compensation annulation chauffeur',
          'compensationFor': driverId,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      });

      await _firestore
          .collection(_clientNotificationsCollection)
          .doc(clientId)
          .collection('items')
          .add({
        'title': 'Compensation reçue',
        'message':
            'Le chauffeur a annulé votre course. Vous avez reçu une compensation de ${amount.toStringAsFixed(0)} FCFA dans votre portefeuille.',
        'type': 'compensation',
        'bookingId': bookingId,
        'amount': amount,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('DriverPenaltyService _compensateClient: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getPenaltyHistory(
    String driverId, {
    int limit = 50,
  }) async {
    try {
      final penaltiesSnapshot = await _firestore
          .collection(_penaltiesCollection)
          .where('driverId', isEqualTo: driverId)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();

      return penaltiesSnapshot.docs
          .map((doc) => {'id': doc.id, ...doc.data()})
          .toList();
    } catch (e) {
      debugPrint('DriverPenaltyService getPenaltyHistory: $e');
      return [];
    }
  }

  Future<int> getRecentCancellationCount(String driverId) async {
    return _guard.getAcceptedCancellationCount(driverId);
  }

  /// Contestation désactivée : politique remplacée par blocage de compte.
  Future<Map<String, dynamic>> contestPenalty({
    required String penaltyId,
    required String driverId,
    required String reason,
    required String justification,
  }) async {
    return {
      'success': false,
      'message':
          'Les contestations de pénalités ne sont plus disponibles. En cas de blocage, contactez Dréba.',
    };
  }
}
