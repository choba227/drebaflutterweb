import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../models/ride_invoice_model.dart';
import 'client_outstanding_service.dart';
import 'financial_security_service.dart';
import '../utils/driver_booking_earnings_helper.dart';

/// Confirmation chauffeur : espèces, NITA ou AMANA reçus.
class PaymentConfirmationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const String _invoicesCollection = 'rideInvoices';
  static const String _ledgerCollection = 'rideLedger';
  static const String _driverCreditsCollection = 'driverCredits';
  static const String _transactionsCollection = 'transactions';

  /// Confirme espèces, NITA ou AMANA après réception effective du paiement.
  ///
  /// [confirmationMethod] : `driver_manual` (Finances) ou `driver_complete_ride`
  /// (automatique à « Terminer la course »).
  /// [skipMinDelay] : ignore le délai anti-fraude NITA/AMANA (requis pour l'auto-confirm).
  Future<bool> confirmExternalPayment({
    required String bookingId,
    required String driverId,
    required String paymentMethod, // cash, nita, amana
    String? confirmationCode,
    String confirmationMethod = 'driver_manual',
    bool skipMinDelay = false,
  }) async {
    try {
      final methodNorm = paymentMethod.toLowerCase();
      if (methodNorm != 'cash' &&
          methodNorm != 'nita' &&
          methodNorm != 'amana') {
        debugPrint('❌ Mode de paiement non confirmable: $paymentMethod');
        return false;
      }
      // Vérifier que la facture existe et appartient au chauffeur
      final invoiceSnap = await _firestore
          .collection(_invoicesCollection)
          .where('bookingId', isEqualTo: bookingId)
          .where('driverId', isEqualTo: driverId)
          .limit(1)
          .get();

      if (invoiceSnap.docs.isEmpty) {
        debugPrint('❌ Facture introuvable pour booking: $bookingId');
        return false;
      }

      final invoiceDoc = invoiceSnap.docs.first;
      final invoice = RideInvoice.fromFirestore(invoiceDoc);

      // Vérifier que le statut est 'pending' et le mode de paiement correspond
      if (invoice.paymentStatus != 'pending') {
        debugPrint(
          '❌ Le paiement a déjà été confirmé ou n\'est pas en attente',
        );
        return false;
      }

      final invoicePaymentMethod = (invoice.paymentMethod ?? '').toLowerCase();
      if (invoicePaymentMethod != methodNorm) {
        debugPrint('❌ Mode de paiement ne correspond pas');
        return false;
      }

      // Vérifications de sécurité
      final securityCheck = await _performSecurityChecks(
        bookingId: bookingId,
        driverId: driverId,
        amount: invoice.clientTotalCharged ?? invoice.finalPrice,
        paymentMethod: methodNorm,
        skipMinDelay: skipMinDelay,
      );

      if (!securityCheck['allowed']) {
        debugPrint(
          '❌ Vérifications de sécurité échouées: ${securityCheck['reason']}',
        );
        await _logSecurityAlert(
          bookingId,
          securityCheck['reason'] ?? 'Unknown',
        );
        return false;
      }

      // Enregistrer la confirmation avec toutes les métadonnées de sécurité
      final confirmationData = {
        'bookingId': bookingId,
        'driverId': driverId,
        'clientId': invoice.clientId,
        'amount': invoice.clientTotalCharged ?? invoice.finalPrice,
        'paymentMethod': methodNorm,
        'status': 'confirmed',
        'confirmationCode': confirmationCode,
        'confirmationMethod': confirmationMethod,
        'confirmedAt': FieldValue.serverTimestamp(),
        'securityChecks': {
          'completedAt': invoice.completedAt?.toIso8601String(),
          'minutesSinceCompletion': invoice.completedAt != null
              ? DateTime.now().difference(invoice.completedAt!).inMinutes
              : null,
          'qrCodeUsed': invoice.qrCodeUsed,
          'skipMinDelay': skipMinDelay,
        },
      };

      // Confirmer le paiement dans une transaction
      await _firestore.runTransaction((tx) async {
        final bookingSnap =
            await tx.get(_firestore.collection('bookings').doc(bookingId));
        final commissionAlreadyCharged =
            ((bookingSnap.data()?['commissionDeducted'] as num?)?.toDouble() ??
                    0) >
                0;

        // 1. Mettre à jour le statut de la facture
        tx.update(invoiceDoc.reference, {
          'paymentStatus': 'paid',
          'paymentConfirmedAt': FieldValue.serverTimestamp(),
          'confirmationMethod': confirmationMethod,
          if (confirmationCode != null)
            'externalConfirmationCode': confirmationCode,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        // 2. Enregistrer la confirmation pour traçabilité
        final confirmationRef = _firestore
            .collection('paymentConfirmations')
            .doc();
        tx.set(confirmationRef, confirmationData);

        final isCash = methodNorm == 'cash';
        final driverEarningsNet = DriverBookingEarningsHelper.digitalDriverPayout(
          rideFare: invoice.finalPrice,
          netDriverEarnings: invoice.driverEarnings,
          tip: invoice.tipAmount ?? 0,
          commissionAlreadyCharged: commissionAlreadyCharged,
        );
        final clientCharged = invoice.clientTotalCharged ?? invoice.finalPrice;

        if (!isCash) {
          final creditsRef = _firestore
              .collection(_driverCreditsCollection)
              .doc(driverId);
          final creditsSnap = await tx.get(creditsRef);
          final creditsData = creditsSnap.data() ?? {};
          final balance = (creditsData['balance'] as num?)?.toDouble() ?? 0.0;
          final commissionDue =
              (creditsData['commissionDue'] as num?)?.toDouble() ?? 0.0;
          final withdrawableEarnings =
              (creditsData['withdrawableEarnings'] as num?)?.toDouble() ?? 0.0;

          final deduction = commissionDue > 0 && driverEarningsNet > 0
              ? (commissionDue < driverEarningsNet
                    ? commissionDue
                    : driverEarningsNet)
              : 0.0;
          final creditAmount = driverEarningsNet - deduction;
          final newCommissionDue = commissionDue - deduction;
          final isWithdrawalEligible =
              methodNorm == 'wallet' ||
              methodNorm == 'nita' ||
              methodNorm == 'amana';
          // Gains digitaux → withdrawable uniquement (pas le solde opérationnel).
          final newBalance = balance;
          final newWithdrawableEarnings = isWithdrawalEligible
              ? (withdrawableEarnings + creditAmount)
              : withdrawableEarnings;

          tx.set(creditsRef, {
            'driverId': driverId,
            'balance': newBalance,
            'commissionDue': newCommissionDue > 0 ? newCommissionDue : 0.0,
            'withdrawableEarnings': newWithdrawableEarnings,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

          final txRef = _firestore.collection(_transactionsCollection).doc();
          tx.set(txRef, {
            'driverId': driverId,
            'type': 'ride_credit',
            'status': 'completed',
            'amount': creditAmount,
            'grossAmount': driverEarningsNet,
            'commissionDeducted': deduction,
            'bookingId': bookingId,
            'paymentMethod': methodNorm,
            'externalConfirmationCode': confirmationCode,
            'withdrawalEligible': isWithdrawalEligible,
            'balanceBefore': balance,
            'balanceAfter': newBalance,
            'withdrawableEarningsBefore': withdrawableEarnings,
            'withdrawableEarningsAfter': newWithdrawableEarnings,
            'timestamp': FieldValue.serverTimestamp(),
            'createdAt': FieldValue.serverTimestamp(),
            'source': 'payment_confirmation_service',
          });

          final driverLedgerRef = _firestore
              .collection(_ledgerCollection)
              .doc();
          tx.set(driverLedgerRef, {
            'bookingId': bookingId,
            'invoiceId': invoiceDoc.id,
            'party': 'driver',
            'partyId': driverId,
            'type': 'credit',
            'amount': creditAmount,
            'paymentMethod': methodNorm,
            'description':
                'Recettes course (net après commission) - Paiement externe confirmé',
            'commissionDeducted': invoice.commissionTotal,
            'externalConfirmationCode': confirmationCode,
            'timestamp': FieldValue.serverTimestamp(),
          });
        }

        if (invoice.clientId != null) {
          final clientLedgerRef = _firestore
              .collection(_ledgerCollection)
              .doc();
          tx.set(clientLedgerRef, {
            'bookingId': bookingId,
            'invoiceId': invoiceDoc.id,
            'party': 'client',
            'partyId': invoice.clientId,
            'type': 'debit',
            'amount': clientCharged,
            'paymentMethod': methodNorm,
            'description': isCash
                ? 'Paiement course (espèces confirmé)'
                : 'Paiement course (externe)',
            'timestamp': FieldValue.serverTimestamp(),
          });
        }
      });

      final outstanding = invoice.outstandingSettledAmount ?? 0.0;
      if (invoice.clientId != null &&
          invoice.clientId!.isNotEmpty &&
          outstanding > 0) {
        await ClientOutstandingService.settleAllPendingForSession(
          clientId: invoice.clientId,
          phoneE164: invoice.clientPhone,
          settlementBookingId: bookingId,
          invoiceId: invoiceDoc.id,
        );
        await _firestore.collection('bookings').doc(bookingId).set({
          'outstandingSettledAmount': outstanding,
          'clientTotalCharged':
              invoice.clientTotalCharged ?? invoice.finalPrice,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      // Libérer la garantie de paiement si elle existe
      await FinancialSecurityService().releasePaymentGuarantee(bookingId);

      // Notifier le client que le paiement a été confirmé (pour qu'il puisse contester si nécessaire)
      await _notifyClientOfConfirmation(
        bookingId: bookingId,
        clientId: invoice.clientId,
        amount: invoice.clientTotalCharged ?? invoice.finalPrice,
        paymentMethod: methodNorm,
      );

      debugPrint('✅ Paiement externe confirmé pour booking: $bookingId');
      return true;
    } catch (e) {
      debugPrint('❌ Erreur confirmation paiement externe: $e');
      return false;
    }
  }

  /// Effectue des vérifications de sécurité avant de confirmer le paiement
  Future<Map<String, dynamic>> _performSecurityChecks({
    required String bookingId,
    required String driverId,
    required double amount,
    required String paymentMethod,
    bool skipMinDelay = false,
  }) async {
    try {
      // Vérifier que le booking existe et appartient au chauffeur
      final bookingSnap = await _firestore
          .collection('bookings')
          .doc(bookingId)
          .get();
      if (!bookingSnap.exists) {
        return {'allowed': false, 'reason': 'Réservation introuvable'};
      }

      final bookingData = bookingSnap.data()!;
      if (bookingData['driverId'] != driverId) {
        return {
          'allowed': false,
          'reason': 'Réservation n\'appartient pas au chauffeur',
        };
      }

      // Vérifier que le statut de la réservation est 'completed'
      if (bookingData['status'] != 'completed') {
        return {'allowed': false, 'reason': 'La course n\'est pas terminée'};
      }

      // Vérifier qu'il n'y a pas déjà une confirmation pour ce booking
      final existingConfirmations = await _firestore
          .collection('paymentConfirmations')
          .where('bookingId', isEqualTo: bookingId)
          .where('status', isEqualTo: 'confirmed')
          .limit(1)
          .get();

      if (existingConfirmations.docs.isNotEmpty) {
        return {'allowed': false, 'reason': 'Paiement déjà confirmé'};
      }

      // Vérifier que le montant est raisonnable (anti-fraude)
      if (amount <= 0 || amount > 1000000) {
        return {'allowed': false, 'reason': 'Montant suspect'};
      }

      // 1. DÉLAI MINIMUM (NITA/AMANA) — sauté pour confirmation auto à « Terminer »
      if (!skipMinDelay && paymentMethod != 'cash') {
        final completedAt = (bookingData['completedAt'] as Timestamp?)
            ?.toDate();
        if (completedAt != null) {
          final now = DateTime.now();
          final minutesSinceCompletion = now.difference(completedAt).inMinutes;
          const minDelayMinutes = 2;

          if (minutesSinceCompletion < minDelayMinutes) {
            await _logSecurityAlert(
              bookingId,
              'Tentative de confirmation trop rapide ($minutesSinceCompletion min)',
            );
            return {
              'allowed': false,
              'reason':
                  'Veuillez attendre au moins $minDelayMinutes minutes après la fin de la course avant de confirmer le paiement',
            };
          }
        }
      }

      // 2. DÉTECTION DE PATTERNS SUSPECTS : Vérifier les confirmations récentes du chauffeur
      final recentConfirmations = await _firestore
          .collection(_invoicesCollection)
          .where('driverId', isEqualTo: driverId)
          .where('paymentStatus', isEqualTo: 'paid')
          .where('paymentMethod', isEqualTo: paymentMethod)
          .where(
            'paymentConfirmedAt',
            isGreaterThan: Timestamp.fromDate(
              DateTime.now().subtract(const Duration(hours: 24)),
            ),
          )
          .get();

      // Si le chauffeur a confirmé plus de 10 paiements en 24h, alerter
      if (recentConfirmations.docs.length > 10) {
        await _logSecurityAlert(
          bookingId,
          'Nombre élevé de confirmations en 24h (${recentConfirmations.docs.length})',
        );
        // Ne pas bloquer, mais alerter l'admin
      }

      // 3. VÉRIFIER LES CONFIRMATIONS TROP RAPIDES : Si plusieurs confirmations en moins de 5 minutes
      final veryRecentConfirmations = recentConfirmations.docs.where((doc) {
        final confirmedAt = (doc.data()['paymentConfirmedAt'] as Timestamp?)
            ?.toDate();
        if (confirmedAt == null) return false;
        return DateTime.now().difference(confirmedAt).inMinutes < 5;
      }).length;

      if (veryRecentConfirmations >= 3) {
        await _logSecurityAlert(
          bookingId,
          'Pattern suspect: $veryRecentConfirmations confirmations très rapides',
        );
        return {
          'allowed': false,
          'reason':
              'Trop de confirmations rapides détectées. Veuillez contacter le support.',
        };
      }

      // 4. VÉRIFIER LA RÉPUTATION DU CHAUFFEUR : Vérifier s'il y a des alertes de fraude récentes
      final recentFraudAlerts = await _firestore
          .collection('fraudAlerts')
          .where('driverId', isEqualTo: driverId)
          .where('severity', isEqualTo: 'high')
          .where(
            'createdAt',
            isGreaterThan: Timestamp.fromDate(
              DateTime.now().subtract(const Duration(days: 7)),
            ),
          )
          .get();

      if (recentFraudAlerts.docs.length >= 3) {
        return {
          'allowed': false,
          'reason':
              'Votre compte nécessite une vérification. Veuillez contacter le support.',
        };
      }

      return {'allowed': true};
    } catch (e) {
      debugPrint('❌ Erreur vérifications sécurité: $e');
      return {'allowed': false, 'reason': 'Erreur lors des vérifications'};
    }
  }

  /// Enregistre une alerte de sécurité
  Future<void> _logSecurityAlert(String bookingId, String reason) async {
    try {
      // Récupérer le driverId depuis le booking
      final bookingSnap = await _firestore
          .collection('bookings')
          .doc(bookingId)
          .get();
      final driverId = bookingSnap.data()?['driverId'] as String?;

      await _firestore.collection('fraudAlerts').add({
        'type': 'payment_confirmation_suspicious',
        'bookingId': bookingId,
        'driverId': driverId,
        'reason': reason,
        'severity': 'medium',
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Notifier l'admin
      await _firestore.collection('adminNotifications').add({
        'type': 'suspicious_payment_confirmation',
        'title': 'Confirmation de paiement suspecte',
        'message': 'Tentative de confirmation suspecte détectée: $reason',
        'bookingId': bookingId,
        'driverId': driverId,
        'reason': reason,
        'status': 'new',
        'priority': 'high',
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
      });
    } catch (e) {
      debugPrint('❌ Erreur log alerte sécurité: $e');
    }
  }

  /// Notifie le client que le paiement a été confirmé (pour contestation possible)
  Future<void> _notifyClientOfConfirmation({
    required String bookingId,
    required String? clientId,
    required double amount,
    required String paymentMethod,
  }) async {
    try {
      if (clientId == null || clientId.isEmpty) return;

      // Notification au client
      await _firestore
          .collection('clientNotifications')
          .doc(clientId)
          .collection('items')
          .add({
            'title': 'Paiement confirmé',
            'message':
                'Le chauffeur a confirmé avoir reçu votre paiement ${paymentMethod.toUpperCase()} de ${amount.toStringAsFixed(0)} FCFA. Si vous n\'avez pas effectué ce paiement, vous pouvez contester dans les 24h.',
            'type': 'payment_confirmed',
            'bookingId': bookingId,
            'amount': amount,
            'paymentMethod': paymentMethod,
            'canContest': true,
            'contestDeadline': Timestamp.fromDate(
              DateTime.now().add(const Duration(hours: 24)),
            ),
            'isRead': false,
            'createdAt': FieldValue.serverTimestamp(),
          });
    } catch (e) {
      debugPrint('❌ Erreur notification client: $e');
    }
  }

  /// Annule une confirmation de paiement (en cas d'erreur)
  Future<bool> cancelPaymentConfirmation({
    required String bookingId,
    required String driverId,
    String? reason,
  }) async {
    try {
      final invoiceSnap = await _firestore
          .collection(_invoicesCollection)
          .where('bookingId', isEqualTo: bookingId)
          .where('driverId', isEqualTo: driverId)
          .limit(1)
          .get();

      if (invoiceSnap.docs.isEmpty) return false;

      await invoiceSnap.docs.first.reference.update({
        'paymentStatus': 'cancelled',
        'cancellationReason': reason,
        'cancelledAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      return true;
    } catch (e) {
      debugPrint('❌ Erreur annulation confirmation: $e');
      return false;
    }
  }
}
