import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../models/ride_invoice_model.dart';
import '../utils/ride_label_helper.dart';
import 'client_outstanding_service.dart';
import '../utils/locked_price_helper.dart';
import 'pricing_service.dart';
import 'wallet_service.dart';
import 'firestore_service.dart';
import '../utils/driver_booking_earnings_helper.dart';
import 'payment_confirmation_service.dart';

/// Service de finalisation des courses : facture, paiement, crédit chauffeur, commission admin.
/// Commission prélevée AVANT versement chauffeur (tous modes : wallet, nita, amana, cash).
/// Traces rideLedger pour client, chauffeur et admin.
class RideCompletionService {
  static const String _invoicesCollection = 'rideInvoices';
  static const String _ledgerCollection = 'rideLedger';
  static const String _adminCommissionDoc = 'appSettings/adminCommission';

  /// Finalise une course : crée la facture, traite le paiement, crédite le chauffeur (montant net),
  /// enregistre la commission admin. Commission déduite avant crédit chauffeur.
  /// [clientSelectedPaymentMethod] : si fourni (fin de course par le client), ce mode
  /// est utilisé à la place de celui de la réservation. Valeurs : wallet, cash, nita, amana.
  static Future<RideCompletionResult> completeRide({
    required String bookingId,
    required double actualDistanceKm,
    required int actualDurationMinutes,
    double? tipAmount,
    String? completedBy,
    String? qrCodeUsed, // QR code utilisé pour paiement NITA/AMANA
    String?
        clientSelectedPaymentMethod, // mode choisi par le client en fin de course
  }) async {
    final firestore = FirebaseFirestore.instance;
    final booking = await FirestoreService().getBooking(bookingId);
    if (booking == null) {
      return RideCompletionResult(
          success: false, error: 'Réservation introuvable');
    }
    if (booking.status == 'completed') {
      return RideCompletionResult(
          success: false, error: 'Course déjà terminée');
    }
    if (booking.status == 'completing') {
      return RideCompletionResult(
          success: false,
          error: 'Clôture déjà en cours. Patientez quelques secondes.');
    }

    final bookingRef = firestore.collection('bookings').doc(bookingId);
    String? transactionAbort;
    final rawMethod = clientSelectedPaymentMethod ?? booking.paymentMethod;
    final effectivePaymentMethod = _normalizePaymentMethod(rawMethod) ??
        _normalizePaymentMethod(booking.paymentMethod) ??
        'cash';

    final taxiCategory =
        (booking.taxiCategory ?? booking.serviceType ?? 'simple')
            .toString()
            .toLowerCase();
    final serviceCategory = taxiCategory == 'simple' ||
            taxiCategory == 'standard' ||
            taxiCategory == 'vip'
        ? taxiCategory
        : 'simple';

    final contractPrice = LockedPriceHelper.contractPrice(booking);
    final RidePriceResult priceResult;
    if (contractPrice != null) {
      priceResult = await LockedPriceHelper.buildFromContractPrice(
        booking: booking,
        contractPrice: contractPrice,
        actualDistanceKm: actualDistanceKm,
        actualDurationMinutes: actualDurationMinutes,
      );
    } else {
      priceResult = await PricingService.calculatePrice(
        distanceKm: actualDistanceKm,
        durationMinutes: actualDurationMinutes,
        serviceCategory: serviceCategory,
        rideMode: 'solo',
        isAirportTrip: PricingService.isAirportRideFromAddresses(
          pickupAddress: booking.pickupAddress,
          destinationAddress: booking.destinationAddress,
        ),
      );
    }

    final rideFare = priceResult.finalPrice;
    final tip = tipAmount ?? 0.0;
    final clientId = booking.clientId;
    List<Map<String, dynamic>> outstandingLines = [];
    var outstandingTotal = 0.0;
    var outstandingAlreadyPrepaid = false;
    if (clientId != null && clientId.isNotEmpty) {
      await WalletService.prepareClientWalletSession(
        clientId: clientId,
        phoneE164: booking.clientPhone,
      );
      outstandingLines =
          await ClientOutstandingService.getPendingChargesForSession(
            clientId: clientId,
            phoneE164: booking.clientPhone,
          );
      outstandingTotal =
          await ClientOutstandingService.getOutstandingForSession(
            clientId: clientId,
            phoneE164: booking.clientPhone,
          );

      // Prépaiement wallet : régularisation déjà encaissée à la publication —
      // la faire figurer quand même sur la facture (ligne séparée du prix verrouillé).
      if (outstandingTotal <= 0) {
        final bookingSnapPre = await bookingRef.get();
        final prepaidOutstanding =
            (bookingSnapPre.data()?['walletPrepaidOutstandingAmount'] as num?)
                ?.toDouble() ??
            0.0;
        if (prepaidOutstanding > 0) {
          outstandingAlreadyPrepaid = true;
          outstandingTotal = prepaidOutstanding;
          outstandingLines =
              await ClientOutstandingService.getChargesSettledByBooking(
                settlementBookingId: bookingId,
                clientId: clientId,
                phoneE164: booking.clientPhone,
              );
          if (outstandingLines.isEmpty) {
            outstandingLines = [
              {
                'label': 'Régularisation (payée à la réservation)',
                'amount': prepaidOutstanding,
              },
            ];
          }
        }
      }
    }
    // Prix course verrouillé (rideFare) + régularisation + tip — jamais fusionnés
    // dans lockedPrice : le contrat course reste inchangé.
    final clientTotalCharged = rideFare + outstandingTotal + tip;

    if (effectivePaymentMethod == 'wallet' && clientId != null) {
      final bookingSnapPre = await bookingRef.get();
      final prepaid = (bookingSnapPre.data()?['walletPrepaidAmount'] as num?)
              ?.toDouble() ??
          0.0;
      final walletAmountDue = prepaid > 0
          ? (clientTotalCharged - prepaid).clamp(0.0, double.infinity)
          : clientTotalCharged;

      if (walletAmountDue > 0) {
        final balance = await WalletService.getClientBalanceForSession(
          clientId: clientId,
          phoneE164: booking.clientPhone,
        );
        if (balance < walletAmountDue) {
          return RideCompletionResult(
            success: false,
            error:
                'Solde insuffisant (${balance.toStringAsFixed(0)} FCFA). Total à payer : ${walletAmountDue.toStringAsFixed(0)} FCFA'
                '${outstandingTotal > 0 ? ' (dont ${outstandingTotal.toStringAsFixed(0)} F à régulariser)' : ''}.',
          );
        }
      }
    }

    final invoice = RideInvoice(
      bookingId: bookingId,
      clientId: booking.clientId,
      clientPhone: booking.clientPhone,
      driverId: booking.driverId,
      rideMode: 'solo',
      baseFare: priceResult.baseFare,
      distanceKm: actualDistanceKm,
      durationMinutes: actualDurationMinutes,
      distanceAmount: priceResult.distanceAmount,
      durationAmount: priceResult.durationAmount,
      subtotal: priceResult.subtotal,
      promoDiscount: priceResult.promoDiscount,
      totalBeforeCommission: priceResult.totalBeforeCommission,
      commissionTotal: priceResult.commissionTotal,
      taxesAmount: priceResult.taxesAmount,
      drebaAmount: priceResult.drebaAmount,
      finalPrice: rideFare,
      rideFareAmount: rideFare,
      outstandingSettledAmount:
          outstandingTotal > 0 ? outstandingTotal : null,
      clientTotalCharged: clientTotalCharged,
      outstandingBreakdown: outstandingLines,
      driverEarnings: priceResult.driverEarnings,
      tipAmount: tipAmount,
      paymentMethod: effectivePaymentMethod,
      paymentStatus: 'pending',
      qrCodeUsed: qrCodeUsed,
      promoActive: priceResult.promoActive,
      completedAt: DateTime.now(),
      createdAt: DateTime.now(),
    );

    final invoiceRef = firestore.collection(_invoicesCollection).doc();
    try {
      await firestore.runTransaction((tx) async {
        final snap = await tx.get(bookingRef);
        if (!snap.exists) {
          transactionAbort = 'Réservation introuvable';
          return;
        }
        final currentStatus = (snap.data()?['status'] ?? '').toString();
        if (currentStatus == 'completed') {
          transactionAbort = 'Course déjà terminée';
          return;
        }
        if (currentStatus == 'completing') {
          transactionAbort =
              'Clôture déjà en cours. Patientez quelques secondes.';
          return;
        }
        if (currentStatus != 'accepted' && currentStatus != 'in_progress') {
          transactionAbort =
              'Cette course ne peut pas être clôturée (statut: $currentStatus).';
          return;
        }

        // Verrou anti double-clôture (chauffeur + client en parallèle).
        tx.update(bookingRef, {
          'status': 'completing',
          'updatedAt': FieldValue.serverTimestamp(),
        });

        tx.set(invoiceRef, _invoiceToMap(invoice));

        tx.update(bookingRef, {
          'status': 'completed',
          'completedAt': FieldValue.serverTimestamp(),
          'rideStatus': 'arrived_destination',
          // finalPrice = prix course verrouillé uniquement (hors régularisation).
          'finalPrice': rideFare,
          'clientTotalCharged': clientTotalCharged,
          if (outstandingTotal > 0)
            'outstandingSettledAmount': outstandingTotal,
          'actualDistanceKm': actualDistanceKm,
          'actualDurationMinutes': actualDurationMinutes,
          if (completedBy != null) 'completedBy': completedBy,
          'invoiceId': invoiceRef.id,
          'paymentMethod': effectivePaymentMethod,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        if (booking.driverId != null) {
          tx.update(firestore.collection('drivers').doc(booking.driverId!), {
            'isOccupied': false,
            'currentBookingId': null,
            'currentBookingStatus': 'completed',
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (e) {
      debugPrint('RideCompletionService transaction: $e');
      return RideCompletionResult(
        success: false,
        error: 'Impossible de finaliser la course. Réessayez.',
      );
    }

    if (transactionAbort != null) {
      return RideCompletionResult(success: false, error: transactionAbort);
    }

    try {
      final paymentMethodNorm = effectivePaymentMethod;
      final driverId = booking.driverId;
      final driverEarningsNet = priceResult.driverEarnings + tip;
      final commissionAlreadyCharged = (booking.commissionDeducted ?? 0) > 0;
      // Commission déjà sortie du crédit opérationnel à l'acceptation :
      // créditer le tarif brut (+ pourboire). Créditer le net la compterait deux fois.
      final driverCreditAmount = DriverBookingEarningsHelper.digitalDriverPayout(
        rideFare: rideFare,
        netDriverEarnings: priceResult.driverEarnings,
        tip: tip,
        commissionAlreadyCharged: commissionAlreadyCharged,
      );

      if (clientId != null && driverId != null) {
        if (paymentMethodNorm == 'wallet') {
          final bookingSnap = await bookingRef.get();
          final prepaid = (bookingSnap.data()?['walletPrepaidAmount'] as num?)
                  ?.toDouble() ??
              0.0;
          final amountToDebit = prepaid > 0
              ? (clientTotalCharged - prepaid).clamp(0.0, double.infinity)
              : clientTotalCharged;

          if (amountToDebit > 0) {
            final debitDesc = outstandingTotal > 0 && !outstandingAlreadyPrepaid
                ? 'Course + régularisation (${outstandingTotal.toStringAsFixed(0)} F)'
                : 'Paiement ${RideLabelHelper.rideNameFromId(bookingId)}';
            final canonicalWalletId =
                WalletService.canonicalClientWalletId(
                  clientId: clientId,
                  phoneE164: booking.clientPhone,
                ) ??
                clientId;
            final debited = await WalletService.debitClientWallet(
              clientId: canonicalWalletId,
              amount: amountToDebit,
              bookingId: bookingId,
              description: prepaid > 0
                  ? '$debitDesc (complément après prépaiement)'
                  : debitDesc,
            );
            if (!debited) {
              await _updateInvoicePaymentStatus(bookingId, 'failed',
                  invoiceId: invoiceRef.id);
              await _recordFailedPaymentAlert(
                bookingId: bookingId,
                invoiceId: invoiceRef.id,
                reason: 'wallet_debit_failed',
                detail: 'Solde insuffisant après marquage course terminée',
              );
              await _revertRideAfterFailedWalletDebit(
                bookingId: bookingId,
                driverId: driverId,
                restoreStatus: booking.status == 'accepted'
                    ? 'accepted'
                    : 'in_progress',
              );
              return RideCompletionResult(
                success: false,
                error:
                    'Solde portefeuille insuffisant pour le total (${clientTotalCharged.toStringAsFixed(0)} FCFA'
                    '${outstandingTotal > 0 ? ' dont ${outstandingTotal.toStringAsFixed(0)} F de régularisation' : ''}'
                    '). Rechargez puis réessayez.',
              );
            }
          }
          if (outstandingTotal > 0 && !outstandingAlreadyPrepaid) {
            await ClientOutstandingService.settleAllPendingForSession(
              clientId: clientId,
              phoneE164: booking.clientPhone,
              settlementBookingId: bookingId,
              invoiceId: invoiceRef.id,
            );
          }
        }
        // Pour NITA/AMANA : pas de débit wallet (paiement externe)
        // Confirmation automatique juste après clôture (voir ci-dessous)

        // 2. CHAUFFEUR
        if (paymentMethodNorm == 'cash') {
          // Cash : pas de crédit wallet (chauffeur a l'espèce).
          // Si la commission n'a pas encore été prélevée, on l'ajoute en due.
          if (!commissionAlreadyCharged) {
            await WalletService.addDriverCommissionDue(
              driverId: driverId,
              commissionAmount: priceResult.commissionTotal,
              bookingId: bookingId,
            );
          }
        } else if (paymentMethodNorm == 'wallet') {
          // Wallet : brut si la commission est déjà sortie du crédit opérationnel.
          // Déduit auto commissionDue si existante
          await WalletService.creditDriverWallet(
            driverId: driverId,
            amount: driverCreditAmount,
            bookingId: bookingId,
            paymentMethod: paymentMethodNorm,
          );
        }
        // Cash / NITA / AMANA : régularisation ledger via confirmation auto.

        // 3. ADMIN : commission
        await _recordAdminCommission(
          commissionTotal: priceResult.commissionTotal,
          taxesAmount: priceResult.taxesAmount,
          drebaAmount: priceResult.drebaAmount,
          bookingId: bookingId,
        );

        // 4. TRACES rideLedger — wallet immédiat ; cash/NITA/AMANA après confirmation
        if (paymentMethodNorm == 'wallet') {
          await _recordRideLedger(
            bookingId: bookingId,
            invoiceId: invoiceRef.id,
            clientId: clientId,
            driverId: driverId,
            finalPrice: clientTotalCharged,
            driverEarnings: driverEarningsNet,
            commissionTotal: priceResult.commissionTotal,
            paymentMethod: paymentMethodNorm,
          );
        }
      }

      final paymentStatus = paymentStatusForMethod(paymentMethodNorm);
      await _updateInvoicePaymentStatus(bookingId, paymentStatus,
          invoiceId: invoiceRef.id);

      // Terminer (chauffeur) = preuve de paiement : confirmation auto espèces / NITA / AMANA.
      // Si le client clôture, le paiement reste pending jusqu'à confirmation chauffeur / litige.
      if (driverId != null &&
          completedBy == 'driver' &&
          requiresDriverPaymentConfirmation(paymentMethodNorm)) {
        try {
          final confirmed =
              await PaymentConfirmationService().confirmExternalPayment(
            bookingId: bookingId,
            driverId: driverId,
            paymentMethod: paymentMethodNorm,
            confirmationMethod: 'driver_complete_ride',
            skipMinDelay: true,
          );
          if (!confirmed) {
            debugPrint(
              'RideCompletionService: auto-confirm échouée pour $bookingId '
              '($paymentMethodNorm) — facture reste pending',
            );
          }
        } catch (e) {
          debugPrint('RideCompletionService auto-confirm: $e');
        }
      }

      // Récompense parrainage (première course complétée du filleul)
      await FirestoreService().triggerReferralRewardForCompletedBooking(bookingId);

      return RideCompletionResult(
        success: true,
        finalPrice: clientTotalCharged,
        driverEarnings: driverEarningsNet,
        invoiceId: invoiceRef.id,
      );
    } catch (e) {
      debugPrint('RideCompletionService completeRide: $e');
      return RideCompletionResult(
        success: false,
        error: e.toString(),
      );
    }
  }

  static Map<String, dynamic> _invoiceToMap(RideInvoice inv) {
    return {
      'bookingId': inv.bookingId,
      if (inv.clientId != null) 'clientId': inv.clientId,
      if (inv.clientPhone != null) 'clientPhone': inv.clientPhone,
      if (inv.driverId != null) 'driverId': inv.driverId,
      'rideMode': inv.rideMode,
      'baseFare': inv.baseFare,
      'distanceKm': inv.distanceKm,
      'durationMinutes': inv.durationMinutes,
      'distanceAmount': inv.distanceAmount,
      'durationAmount': inv.durationAmount,
      'subtotal': inv.subtotal,
      'promoDiscount': inv.promoDiscount,
      'totalBeforeCommission': inv.totalBeforeCommission,
      'commissionTotal': inv.commissionTotal,
      'taxesAmount': inv.taxesAmount,
      'drebaAmount': inv.drebaAmount,
      'finalPrice': inv.finalPrice,
      if (inv.rideFareAmount != null) 'rideFareAmount': inv.rideFareAmount,
      if (inv.outstandingSettledAmount != null)
        'outstandingSettledAmount': inv.outstandingSettledAmount,
      if (inv.clientTotalCharged != null)
        'clientTotalCharged': inv.clientTotalCharged,
      if (inv.outstandingBreakdown.isNotEmpty)
        'outstandingBreakdown': inv.outstandingBreakdown,
      'driverEarnings': inv.driverEarnings,
      'tipAmount': inv.tipAmount ?? 0.0,
      if (inv.paymentMethod != null) 'paymentMethod': inv.paymentMethod,
      'paymentStatus': inv.paymentStatus ?? 'pending',
      if (inv.qrCodeUsed != null) 'qrCodeUsed': inv.qrCodeUsed,
      'promoActive': inv.promoActive,
      if (inv.completedAt != null)
        'completedAt': Timestamp.fromDate(inv.completedAt!),
      'createdAt': FieldValue.serverTimestamp(),
    };
  }

  static String? _normalizePaymentMethod(String? value) {
    if (value == null || value.isEmpty) return null;
    final v = value.trim().toLowerCase();
    if (v == 'wallet' || v == 'portefeuille') return 'wallet';
    if (v == 'cash' || v == 'especes' || v == 'espèces') return 'cash';
    if (v == 'nita') return 'nita';
    if (v == 'amana') return 'amana';
    return null;
  }

  /// Statut facture juste après clôture (wallet = payé ; cash/NITA/AMANA =
  /// pending puis confirmation auto via [PaymentConfirmationService]).
  static String paymentStatusForMethod(String paymentMethodNorm) {
    return paymentMethodNorm == 'wallet' ? 'paid' : 'pending';
  }

  /// Modes confirmés automatiquement à la fin de course (puis litige possible).
  static bool requiresDriverPaymentConfirmation(String paymentMethodNorm) {
    final m = paymentMethodNorm.toLowerCase();
    return m == 'cash' || m == 'nita' || m == 'amana';
  }

  static Future<void> _updateInvoicePaymentStatus(
    String bookingId,
    String status, {
    String? invoiceId,
  }) async {
    try {
      if (invoiceId != null && invoiceId.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection(_invoicesCollection)
            .doc(invoiceId)
            .update({
          'paymentStatus': status,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }
      final snap = await FirebaseFirestore.instance
          .collection(_invoicesCollection)
          .where('bookingId', isEqualTo: bookingId)
          .limit(1)
          .get();
      if (snap.docs.isNotEmpty) {
        await snap.docs.first.reference.update({
          'paymentStatus': status,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      debugPrint('RideCompletionService _updateInvoicePaymentStatus: $e');
    }
  }

  /// Alerte admin pour factures en échec (réconciliation / suivi).
  static const String _failedPaymentAlertsCollection = 'failedPaymentAlerts';

  static Future<void> _recordFailedPaymentAlert({
    required String bookingId,
    required String invoiceId,
    required String reason,
    String? detail,
  }) async {
    try {
      await FirebaseFirestore.instance
          .collection(_failedPaymentAlertsCollection)
          .add({
        'bookingId': bookingId,
        'invoiceId': invoiceId,
        'reason': reason,
        if (detail != null) 'detail': detail,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('RideCompletionService _recordFailedPaymentAlert: $e');
    }
  }

  static Future<void> _recordAdminCommission({
    required double commissionTotal,
    required double taxesAmount,
    required double drebaAmount,
    required String bookingId,
  }) async {
    try {
      final ref = FirebaseFirestore.instance.doc(_adminCommissionDoc);
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data() ?? {};
        final total = (data['totalCommission'] as num?)?.toDouble() ?? 0.0;
        final taxes = (data['taxesCollected'] as num?)?.toDouble() ?? 0.0;
        final dreba = (data['drebaEarnings'] as num?)?.toDouble() ?? 0.0;

        tx.set(
            ref,
            {
              'totalCommission': total + commissionTotal,
              'taxesCollected': taxes + taxesAmount,
              'drebaEarnings': dreba + drebaAmount,
              'lastBookingId': bookingId,
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true));
      });
    } catch (e) {
      debugPrint('RideCompletionService _recordAdminCommission: $e');
    }
  }

  /// Enregistre les traces rideLedger pour client, chauffeur et admin
  static Future<void> _recordRideLedger({
    required String bookingId,
    required String invoiceId,
    required String? clientId,
    required String driverId,
    required double finalPrice,
    required double driverEarnings,
    required double commissionTotal,
    required String paymentMethod,
  }) async {
    try {
      final col = FirebaseFirestore.instance.collection(_ledgerCollection);
      final batch = FirebaseFirestore.instance.batch();

      // CLIENT : débit (uniquement si wallet/nita/amana, pas cash)
      if (clientId != null &&
          paymentMethod != 'cash' &&
          (paymentMethod == 'wallet' ||
              paymentMethod == 'nita' ||
              paymentMethod == 'amana')) {
        batch.set(col.doc(), {
          'bookingId': bookingId,
          'invoiceId': invoiceId,
          'party': 'client',
          'partyId': clientId,
          'type': 'debit',
          'amount': finalPrice,
          'paymentMethod': paymentMethod,
          'description': 'Paiement course',
          'timestamp': FieldValue.serverTimestamp(),
        });
      }

      // CHAUFFEUR : crédit du montant NET (commission déjà déduite)
      // Cash : recettes en espèces (non créditées au wallet), commission due déduite sur prochains encaissements digitaux
      batch.set(col.doc(), {
        'bookingId': bookingId,
        'invoiceId': invoiceId,
        'party': 'driver',
        'partyId': driverId,
        'type': 'credit',
        'amount': driverEarnings,
        'paymentMethod': paymentMethod,
        'description': paymentMethod == 'cash'
            ? 'Recettes espèces (commission réglée à l\'acceptation)'
            : 'Recettes course (net après commission)',
        'commissionDeducted': commissionTotal,
        'timestamp': FieldValue.serverTimestamp(),
      });

      // ADMIN : commission
      batch.set(col.doc(), {
        'bookingId': bookingId,
        'invoiceId': invoiceId,
        'party': 'admin',
        'partyId': 'admin',
        'type': 'credit',
        'amount': commissionTotal,
        'paymentMethod': paymentMethod,
        'description': 'Commission course',
        'timestamp': FieldValue.serverTimestamp(),
      });

      await batch.commit();
    } catch (e) {
      debugPrint('RideCompletionService _recordRideLedger: $e');
    }
  }

  /// Rouvre la course si le débit wallet échoue après le verrou « completed ».
  /// N'écrase pas un chauffeur qui a déjà une autre course.
  static Future<void> _revertRideAfterFailedWalletDebit({
    required String bookingId,
    required String? driverId,
    required String restoreStatus,
  }) async {
    final safeStatus =
        restoreStatus == 'accepted' ? 'accepted' : 'in_progress';
    try {
      final firestore = FirebaseFirestore.instance;
      final bookingRef = firestore.collection('bookings').doc(bookingId);
      await firestore.runTransaction((tx) async {
        final snap = await tx.get(bookingRef);
        if (!snap.exists) return;
        final status = (snap.data()?['status'] ?? '').toString();
        if (status != 'completed' && status != 'completing') return;
        tx.update(bookingRef, {
          'status': safeStatus,
          'completedAt': FieldValue.delete(),
          'invoiceId': FieldValue.delete(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (driverId == null || driverId.isEmpty) return;
        final driverRef = firestore.collection('drivers').doc(driverId);
        final driverSnap = await tx.get(driverRef);
        if (!driverSnap.exists) return;
        final currentBookingId =
            driverSnap.data()?['currentBookingId']?.toString();
        if (currentBookingId != null &&
            currentBookingId.isNotEmpty &&
            currentBookingId != bookingId) {
          return;
        }
        tx.update(driverRef, {
          'isOccupied': true,
          'currentBookingId': bookingId,
          'currentBookingStatus': safeStatus,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
    } catch (e) {
      debugPrint('RideCompletionService revert wallet debit: $e');
    }
  }

  /// Met à jour le statut détaillé de la course
  static Future<void> updateRideStatus({
    required String bookingId,
    required String rideStatus,
  }) async {
    await FirestoreService().updateBooking(bookingId, {
      'rideStatus': rideStatus,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}

class RideCompletionResult {
  final bool success;
  final String? invoiceId;
  final double? finalPrice;
  final double? driverEarnings;
  final String? error;

  RideCompletionResult({
    this.success = false,
    this.invoiceId,
    this.finalPrice,
    this.driverEarnings,
    this.error,
  });
}
