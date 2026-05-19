import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'wallet_service.dart';

/// Service de contestation de paiement pour les clients
/// Permet aux clients de contester une confirmation de paiement frauduleuse
class PaymentDisputeService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Conteste une confirmation de paiement
  /// Le client peut contester dans les 24h après la confirmation
  Future<Map<String, dynamic>> disputePaymentConfirmation({
    required String bookingId,
    required String clientId,
    required String reason,
    String? evidence, // Preuve (capture d'écran, etc.)
  }) async {
    try {
      // Vérifier que la facture existe et appartient au client
      final invoiceSnap = await _firestore
          .collection('rideInvoices')
          .where('bookingId', isEqualTo: bookingId)
          .where('clientId', isEqualTo: clientId)
          .limit(1)
          .get();

      if (invoiceSnap.docs.isEmpty) {
        return {
          'success': false,
          'error': 'Facture introuvable',
        };
      }

      final invoice = invoiceSnap.docs.first;
      final invoiceData = invoice.data();

      // Vérifier que le paiement a été confirmé
      if (invoiceData['paymentStatus'] != 'paid') {
        return {
          'success': false,
          'error': 'Le paiement n\'a pas encore été confirmé',
        };
      }

      // Vérifier le délai de 24h
      final confirmedAt = (invoiceData['paymentConfirmedAt'] as Timestamp?)?.toDate();
      if (confirmedAt == null) {
        return {
          'success': false,
          'error': 'Date de confirmation introuvable',
        };
      }

      final hoursSinceConfirmation = DateTime.now().difference(confirmedAt).inHours;
      if (hoursSinceConfirmation > 24) {
        return {
          'success': false,
          'error': 'Le délai de contestation (24h) est dépassé',
        };
      }

      // Vérifier qu'il n'y a pas déjà une contestation en cours
      final existingDisputes = await _firestore
          .collection('paymentDisputes')
          .where('bookingId', isEqualTo: bookingId)
          .where('status', isEqualTo: 'pending')
          .limit(1)
          .get();

      if (existingDisputes.docs.isNotEmpty) {
        return {
          'success': false,
          'error': 'Une contestation est déjà en cours pour ce paiement',
        };
      }

      // Créer la contestation
      final disputeRef = await _firestore.collection('paymentDisputes').add({
        'bookingId': bookingId,
        'clientId': clientId,
        'driverId': invoiceData['driverId'],
        'invoiceId': invoice.id,
        'amount': invoiceData['finalPrice'],
        'paymentMethod': invoiceData['paymentMethod'],
        'reason': reason,
        'evidence': evidence,
        'status': 'pending',
        'confirmedAt': invoiceData['paymentConfirmedAt'],
        'hoursSinceConfirmation': hoursSinceConfirmation,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Bloquer temporairement le crédit du chauffeur (mettre en attente)
      await _firestore.collection('rideInvoices').doc(invoice.id).update({
        'paymentStatus': 'disputed',
        'disputeId': disputeRef.id,
        'disputedAt': FieldValue.serverTimestamp(),
      });

      // Notifier l'admin
      await _firestore.collection('adminNotifications').add({
        'type': 'payment_dispute',
        'title': 'Contestation de paiement',
        'message': 'Un client a contesté un paiement de ${invoiceData['finalPrice']} FCFA. Raison: $reason',
        'disputeId': disputeRef.id,
        'bookingId': bookingId,
        'clientId': clientId,
        'driverId': invoiceData['driverId'],
        'amount': invoiceData['finalPrice'],
        'reason': reason,
        'status': 'pending_review',
        'priority': 'high',
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
      });

      // Notifier le chauffeur
      await _firestore
          .collection('driverNotifications')
          .doc(invoiceData['driverId'])
          .collection('items')
          .add({
        'title': 'Contestation de paiement',
        'message':
            'Le client a contesté le paiement de ${invoiceData['finalPrice']} FCFA. L\'administration va examiner votre cas.',
        'type': 'payment_dispute',
        'bookingId': bookingId,
        'disputeId': disputeRef.id,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Enregistrer une alerte de sécurité
      await _firestore.collection('fraudAlerts').add({
        'type': 'payment_dispute',
        'bookingId': bookingId,
        'driverId': invoiceData['driverId'],
        'clientId': clientId,
        'disputeId': disputeRef.id,
        'severity': 'high',
        'createdAt': FieldValue.serverTimestamp(),
      });

      debugPrint('✅ Contestation de paiement créée: ${disputeRef.id}');
      return {
        'success': true,
        'disputeId': disputeRef.id,
        'message': 'Votre contestation a été enregistrée et sera examinée sous 48h',
      };
    } catch (e) {
      debugPrint('❌ Erreur contestation paiement: $e');
      return {
        'success': false,
        'error': 'Erreur lors de la création de la contestation',
      };
    }
  }

  /// Résout une contestation (par l'admin)
  Future<bool> resolveDispute({
    required String disputeId,
    required String resolution, // 'client_wins' or 'driver_wins'
    required String adminNotes,
  }) async {
    try {
      final disputeSnap = await _firestore.collection('paymentDisputes').doc(disputeId).get();
      if (!disputeSnap.exists) return false;

      final disputeData = disputeSnap.data()!;
      final bookingId = disputeData['bookingId'] as String;
      final driverId = disputeData['driverId'] as String;
      final clientId = disputeData['clientId'] as String;
      await _firestore.runTransaction((tx) async {
        // Mettre à jour la contestation
        tx.update(disputeSnap.reference, {
          'status': 'resolved',
          'resolution': resolution,
          'adminNotes': adminNotes,
          'resolvedAt': FieldValue.serverTimestamp(),
        });

        // Mettre à jour la facture
        final invoiceRef = _firestore
            .collection('rideInvoices')
            .where('bookingId', isEqualTo: bookingId)
            .limit(1);
        final invoiceSnap = await invoiceRef.get();
        if (invoiceSnap.docs.isNotEmpty) {
          if (resolution == 'client_wins') {
            // Le client a raison : annuler le crédit du chauffeur
            tx.update(invoiceSnap.docs.first.reference, {
              'paymentStatus': 'cancelled',
              'disputeResolution': 'client_wins',
            });
          } else {
            // Le chauffeur a raison : confirmer le paiement
            tx.update(invoiceSnap.docs.first.reference, {
              'paymentStatus': 'paid',
              'disputeResolution': 'driver_wins',
            });
          }
        }
      });

      // Si le client gagne, inverser le crédit chauffeur s'il a déjà été appliqué.
      if (resolution == 'client_wins') {
        await WalletService.debitDriverWalletForDispute(
          driverId: driverId,
          bookingId: bookingId,
          disputeId: disputeId,
        );
      }

      // Notifier les parties
      await _firestore
          .collection('clientNotifications')
          .doc(clientId)
          .collection('items')
          .add({
        'title': 'Résolution de contestation',
        'message': resolution == 'client_wins'
            ? 'Votre contestation a été acceptée. Le paiement a été annulé.'
            : 'Votre contestation a été rejetée. Le paiement reste confirmé.',
        'type': 'dispute_resolved',
        'bookingId': bookingId,
        'resolution': resolution,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      await _firestore
          .collection('driverNotifications')
          .doc(driverId)
          .collection('items')
          .add({
        'title': 'Résolution de contestation',
        'message': resolution == 'driver_wins'
            ? 'La contestation a été rejetée. Votre paiement reste confirmé.'
            : 'La contestation a été acceptée. Le crédit a été annulé.',
        'type': 'dispute_resolved',
        'bookingId': bookingId,
        'resolution': resolution,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      return true;
    } catch (e) {
      debugPrint('❌ Erreur résolution contestation: $e');
      return false;
    }
  }
}
