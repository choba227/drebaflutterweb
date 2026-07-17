import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'wallet_service.dart';

/// Signalements chauffeur → admin (non-paiement, litiges, comportement, etc.).
class DriverRideDisputeService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static const String collection = 'paymentDisputes';

  /// Cas utiles pour une app VTC / réservation.
  static const List<DriverDisputeType> disputeTypes = [
    DriverDisputeType(
      id: 'non_payment',
      label: 'Le client n\'a pas payé',
      description: 'Course terminée sans encaissement',
      icon: 'money_off',
      reversesPayment: true,
    ),
    DriverDisputeType(
      id: 'partial_payment',
      label: 'Paiement partiel / montant incorrect',
      description: 'Le client a payé moins que le prix convenu',
      icon: 'price_change',
      reversesPayment: true,
    ),
    DriverDisputeType(
      id: 'client_behavior',
      label: 'Comportement inapproprié',
      description: 'Insultes, menaces, non-respect des règles',
      icon: 'report',
    ),
    DriverDisputeType(
      id: 'safety',
      label: 'Sécurité / danger',
      description: 'Situation dangereuse pendant la course',
      icon: 'health_and_safety',
    ),
    DriverDisputeType(
      id: 'wrong_address',
      label: 'Adresse / destination incorrecte',
      description: 'Le client a indiqué un mauvais lieu',
      icon: 'wrong_location',
    ),
    DriverDisputeType(
      id: 'no_show',
      label: 'Client introuvable au pickup',
      description: 'Le client ne s\'est pas présenté',
      icon: 'person_off',
    ),
    DriverDisputeType(
      id: 'fraud_suspicion',
      label: 'Suspicion de fraude',
      description: 'Paiement douteux, usurpation, etc.',
      icon: 'gpp_maybe',
      reversesPayment: true,
    ),
    DriverDisputeType(
      id: 'other',
      label: 'Autre réclamation',
      description: 'Décrire le problème à l\'admin',
      icon: 'support_agent',
    ),
  ];

  /// Enregistre un litige chauffeur et notifie l'admin (toast / FCM via adminNotifications).
  Future<Map<String, dynamic>> reportDispute({
    required String bookingId,
    required String driverId,
    required String typeId,
    String? details,
  }) async {
    try {
      DriverDisputeType? type;
      for (final t in disputeTypes) {
        if (t.id == typeId) {
          type = t;
          break;
        }
      }
      if (type == null) {
        return {'success': false, 'error': 'Type de litige invalide'};
      }

      final bookingSnap =
          await _firestore.collection('bookings').doc(bookingId).get();
      if (!bookingSnap.exists) {
        return {'success': false, 'error': 'Course introuvable'};
      }
      final booking = bookingSnap.data()!;
      if (booking['driverId'] != driverId) {
        return {'success': false, 'error': 'Cette course ne vous appartient pas'};
      }

      final existing = await _firestore
          .collection(collection)
          .where('bookingId', isEqualTo: bookingId)
          .where('reportedBy', isEqualTo: 'driver')
          .limit(8)
          .get();
      final hasOpen = existing.docs.any((d) {
        final s = (d.data()['status'] ?? '').toString();
        return s == 'pending' || s == 'pending_review' || s == 'open';
      });
      if (hasOpen) {
        return {
          'success': false,
          'error': 'Un litige est déjà ouvert pour cette course',
        };
      }

      final invoiceSnap = await _firestore
          .collection('rideInvoices')
          .where('bookingId', isEqualTo: bookingId)
          .where('driverId', isEqualTo: driverId)
          .limit(1)
          .get();
      final invoiceDoc =
          invoiceSnap.docs.isNotEmpty ? invoiceSnap.docs.first : null;
      final invoiceData = invoiceDoc?.data();
      final amount = (invoiceData?['clientTotalCharged'] as num?)?.toDouble() ??
          (invoiceData?['finalPrice'] as num?)?.toDouble() ??
          (booking['finalPrice'] as num?)?.toDouble() ??
          (booking['estimatedPrice'] as num?)?.toDouble() ??
          0.0;
      final paymentMethod =
          (invoiceData?['paymentMethod'] ?? booking['paymentMethod'] ?? 'cash')
              .toString();
      final clientId = (invoiceData?['clientId'] ?? booking['clientId'])
          ?.toString();
      final paymentStatus =
          (invoiceData?['paymentStatus'] ?? 'pending').toString();

      final disputeRef = await _firestore.collection(collection).add({
        'bookingId': bookingId,
        'driverId': driverId,
        if (clientId != null) 'clientId': clientId,
        if (invoiceDoc != null) 'invoiceId': invoiceDoc.id,
        'amount': amount,
        'paymentMethod': paymentMethod,
        'paymentStatusAtReport': paymentStatus,
        'type': type.id,
        'typeLabel': type.label,
        'reason': type.label,
        'details': details?.trim(),
        'reportedBy': 'driver',
        'status': 'pending',
        'priority': type.id == 'safety' || type.id == 'non_payment'
            ? 'high'
            : 'medium',
        'reversesPayment': type.reversesPayment,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (type.reversesPayment && invoiceDoc != null) {
        await invoiceDoc.reference.update({
          'paymentStatus': 'disputed',
          'disputeId': disputeRef.id,
          'disputedAt': FieldValue.serverTimestamp(),
          'disputeReason': type.id,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        if (paymentStatus == 'paid' &&
            (paymentMethod == 'nita' || paymentMethod == 'amana')) {
          await WalletService.debitDriverWalletForDispute(
            driverId: driverId,
            bookingId: bookingId,
            disputeId: disputeRef.id,
          );
        }
      }

      await _firestore.collection('adminNotifications').add({
        'type': 'driver_ride_dispute',
        'title': 'Litige chauffeur',
        'message':
            '${type.label} — ${amount.toStringAsFixed(0)} FCFA (course $bookingId)',
        'disputeId': disputeRef.id,
        'bookingId': bookingId,
        'driverId': driverId,
        if (clientId != null) 'clientId': clientId,
        'amount': amount,
        'reason': type.label,
        'details': details?.trim(),
        'disputeType': type.id,
        'status': 'pending_review',
        'priority': type.id == 'safety' || type.id == 'non_payment'
            ? 'high'
            : 'medium',
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
        'toast': true,
      });

      await _firestore.collection('fraudAlerts').add({
        'type': 'driver_ride_dispute',
        'bookingId': bookingId,
        'driverId': driverId,
        if (clientId != null) 'clientId': clientId,
        'disputeId': disputeRef.id,
        'disputeType': type.id,
        'severity': type.id == 'safety' ? 'high' : 'medium',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (clientId != null && clientId.isNotEmpty) {
        await _firestore
            .collection('clientNotifications')
            .doc(clientId)
            .collection('items')
            .add({
          'title': 'Signalement en cours',
          'message':
              'Le chauffeur a signalé un problème sur votre course. L\'équipe Dréba examine le dossier.',
          'type': 'ride_dispute',
          'bookingId': bookingId,
          'disputeId': disputeRef.id,
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      debugPrint('✅ Litige chauffeur créé: ${disputeRef.id}');
      return {
        'success': true,
        'disputeId': disputeRef.id,
        'message':
            'Votre signalement a été transmis à l\'administration. Suivi sous 48h.',
      };
    } catch (e) {
      debugPrint('❌ DriverRideDisputeService.reportDispute: $e');
      return {
        'success': false,
        'error': 'Impossible d\'enregistrer le signalement. Réessayez.',
      };
    }
  }
}

class DriverDisputeType {
  const DriverDisputeType({
    required this.id,
    required this.label,
    required this.description,
    required this.icon,
    this.reversesPayment = false,
  });

  final String id;
  final String label;
  final String description;
  final String icon;
  final bool reversesPayment;
}
