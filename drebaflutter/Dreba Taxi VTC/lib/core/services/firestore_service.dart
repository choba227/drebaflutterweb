// ignore_for_file: unused_element

import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'client_account_guard_service.dart';
import 'driver_registration_verification_service.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import '../models/booking_model.dart';
import '../models/driver_model.dart';
import '../models/client_model.dart';
import '../models/transaction_model.dart' as models;
import '../models/wallet_transaction_model.dart';
import 'financial_security_service.dart';
import '../models/ride_invoice_model.dart';
import 'wallet_service.dart';
import 'pricing_service.dart';
import 'driver_account_guard_service.dart';
import '../utils/locked_price_helper.dart';
import '../utils/booking_route_guard.dart';
import '../utils/firestore_payload_helper.dart';
import 'driver_penalty_service.dart';
import 'matching_metrics_service.dart';
import 'account_identity_service.dart';

class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // S'assurer d'être authentifié avant toute opération Firestore
  Future<void> _ensureAuth() async {
    if (_auth.currentUser != null) return;

    const maxAttempts = 3;
    Object? lastError;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        await _auth.signInAnonymously();
        if (_auth.currentUser != null) return;
      } catch (e) {
        lastError = e;
        debugPrint(
          '⚠️ Échec Auth Anonyme FirestoreService (tentative $attempt): $e',
        );
        if (attempt < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 600 * attempt));
          continue;
        }
        if (kIsWeb) {
          throw Exception(
            'Connexion Firebase impossible sur le web. Vérifiez votre internet, '
            'ajoutez dreba.vercel.app dans Firebase Auth → domaines autorisés, '
            'puis rechargez la page.',
          );
        }
        rethrow;
      }
    }

    if (_auth.currentUser == null) {
      throw Exception(
        lastError ??
            'Authentification Firebase indisponible. Vérifiez la configuration Firebase de la version installée.',
      );
    }
  }

  /// À appeler avant inscription chauffeur (uploads Storage + Firestore).
  /// Connexion anonyme pour que Storage et Firestore acceptent les requêtes.
  Future<void> ensureAnonymousAuth() async {
    await _ensureAuth();
  }

  // Bookings — référence du type N°1-130125 (N° du jour + DDMMYY)
  Future<String> createBooking(Booking booking) async {
    await _ensureAuth();
    if (kIsWeb) {
      return _createBookingWeb(booking);
    }
    return _createBookingTransactional(booking);
  }

  Map<String, dynamic> _buildBookingCreatePayload(
    Booking booking,
    String referenceCode,
  ) {
    final raw = booking.toFirestore(isUpdate: false);
    raw['referenceCode'] = referenceCode;
    raw['rideMode'] = 'solo';
    raw['seatsRequested'] = 1;
    final est = raw['estimatedPrice'];
    if (est != null && est is num && est.toDouble() > 0) {
      raw['quotedPrice'] = est.toDouble();
      raw['lockedPrice'] = est.toDouble();
    }
    return FirestorePayloadHelper.prepareBookingCreatePayload(raw);
  }

  /// Web : écriture directe sans `runTransaction` (évite TypeError interop JS).
  Future<String> _createBookingWeb(Booking booking) async {
    final now = DateTime.now();
    final yyyy = now.year;
    final mm = now.month;
    final dd = now.day;
    final dateKey =
        '$yyyy${mm.toString().padLeft(2, '0')}${dd.toString().padLeft(2, '0')}';
    final ddMmYy =
        '${dd.toString().padLeft(2, '0')}${mm.toString().padLeft(2, '0')}${(yyyy % 100).toString().padLeft(2, '0')}';

    final refCounter = _firestore.collection('bookingCounters').doc(dateKey);
    final refBooking = _firestore.collection('bookings').doc();

    const maxAttempts = 3;
    Object? lastError;
    StackTrace? lastStack;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        var n = 1;
        try {
          final snap = await refCounter.get();
          n = ((snap.data()?['count'] as num?)?.toInt() ?? 0) + 1;
          await refCounter.set({
            'count': n,
            'updatedAt': Timestamp.now(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint(
            'createBooking web: compteur non mis à jour ($e), ref fallback',
          );
          n = (now.millisecondsSinceEpoch % 9000) + 1;
        }

        final referenceCode = 'N°$n-$ddMmYy';
        final data = _buildBookingCreatePayload(booking, referenceCode);
        await refBooking.set(data);
        return refBooking.id;
      } on FirebaseException catch (e, st) {
        lastError = e;
        lastStack = st;
        final retryable =
            attempt < maxAttempts && _isTransientFirestoreError(e);
        debugPrint(
          'createBooking web tentative $attempt/$maxAttempts échouée (${e.code}): ${e.message}',
        );
        if (!retryable) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 450 * attempt));
      } catch (e, st) {
        lastError = e;
        lastStack = st;
        rethrow;
      }
    }

    Error.throwWithStackTrace(
      lastError ?? Exception('Échec création réservation'),
      lastStack ?? StackTrace.current,
    );
  }

  Future<String> _createBookingTransactional(Booking booking) async {
    final now = DateTime.now();
    final yyyy = now.year;
    final mm = now.month;
    final dd = now.day;
    final dateKey =
        '$yyyy${mm.toString().padLeft(2, '0')}${dd.toString().padLeft(2, '0')}';
    final ddMmYy =
        '${dd.toString().padLeft(2, '0')}${mm.toString().padLeft(2, '0')}${(yyyy % 100).toString().padLeft(2, '0')}';

    final refCounter = _firestore.collection('bookingCounters').doc(dateKey);
    final refBooking = _firestore.collection('bookings').doc();

    const maxAttempts = 3;
    Object? lastError;
    StackTrace? lastStack;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        await _firestore.runTransaction((Transaction tx) async {
          final snap = await tx.get(refCounter);
          final current = (snap.data()?['count'] as num?)?.toInt() ?? 0;
          final n = current + 1;
          tx.set(refCounter, {
            'count': n,
            'updatedAt': FirestorePayloadHelper.counterUpdatedAt(),
          });
          final referenceCode = 'N°$n-$ddMmYy';
          final data = _buildBookingCreatePayload(booking, referenceCode);
          tx.set(refBooking, data);
        });
        return refBooking.id;
      } on FirebaseException catch (e, st) {
        lastError = e;
        lastStack = st;
        final retryable =
            attempt < maxAttempts && _isTransientFirestoreError(e);
        debugPrint(
          'createBooking tentative $attempt/$maxAttempts échouée (${e.code}): ${e.message}',
        );
        if (!retryable) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 450 * attempt));
      } catch (e, st) {
        lastError = e;
        lastStack = st;
        rethrow;
      }
    }

    Error.throwWithStackTrace(
      lastError ?? Exception('Échec création réservation'),
      lastStack ?? StackTrace.current,
    );
  }

  bool _isTransientFirestoreError(FirebaseException e) {
    const transient = {
      'unavailable',
      'deadline-exceeded',
      'aborted',
      'internal',
      'cancelled',
    };
    return transient.contains(e.code);
  }

  Future<void> updateBooking(
    String bookingId,
    Map<String, dynamic> data,
  ) async {
    await _ensureAuth();
    await _firestore.collection('bookings').doc(bookingId).update({
      ...FirestorePayloadHelper.sanitizeForWrite(data),
      'updatedAt': FirestorePayloadHelper.writeUpdatedAt(),
    });
  }

  Future<Booking?> getBooking(String bookingId) async {
    await _ensureAuth();
    final doc = await _firestore.collection('bookings').doc(bookingId).get();
    if (!doc.exists) return null;
    return Booking.fromFirestore(doc);
  }

  Stream<Booking?> watchBooking(String bookingId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('bookings')
          .doc(bookingId)
          .snapshots()
          .map((doc) => doc.exists ? Booking.fromFirestore(doc) : null);
    })();
  }

  Stream<List<Booking>> watchClientBookings(String clientId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('bookings')
          .where('clientId', isEqualTo: clientId)
          .orderBy('createdAt', descending: true)
          .snapshots()
          .map(
            (snapshot) =>
                snapshot.docs.map((doc) => Booking.fromFirestore(doc)).toList(),
          );
    })();
  }

  Stream<List<Booking>> watchClientBookingsByPhone(
    String clientPhoneE164, {
    int limit = 100,
  }) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('bookings')
          .where('clientPhone', isEqualTo: clientPhoneE164)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map(
            (snapshot) =>
                snapshot.docs.map((doc) => Booking.fromFirestore(doc)).toList(),
          );
    })();
  }

  /// Annule une course. Si [cancelledBy] == `client`, retourne le résultat
  /// de la pénalité (wallet ou report prochaine facture).
  Future<ClientCancellationPenaltyResult?> cancelBooking(
    String bookingId, {
    String? cancelReason,
    String? cancelReasonCustom,
    String? cancelledBy,
  }) async {
    await _ensureAuth();
    final booking = await getBooking(bookingId);
    await updateBooking(bookingId, {
      'status': 'cancelled',
      if (cancelReason != null) 'cancelReason': cancelReason,
      if (cancelReasonCustom != null && cancelReasonCustom.trim().isNotEmpty)
        'cancelReasonCustom': cancelReasonCustom.trim(),
      'cancelledAt': FieldValue.serverTimestamp(),
      if (cancelledBy != null) 'cancelledBy': cancelledBy,
    });

    final driverId = booking?.driverId;
    if (driverId != null) {
      await _firestore.collection('drivers').doc(driverId).update({
        'isOccupied': false,
        'currentBookingId': null,
        'currentBookingStatus': 'cancelled',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    ClientCancellationPenaltyResult? clientPenaltyResult;

    // Pénalité client (annulation par le client uniquement)
    final clientId = booking?.clientId;
    if (cancelledBy == 'client' && clientId != null && clientId.isNotEmpty) {
      // Utiliser commissionDeductedAt comme proxy pour acceptedAt (ils sont synchrones)
      final acceptedAt = booking?.commissionDeductedAt;
      final wasAcceptedByDriver =
          acceptedAt != null ||
          (booking?.driverId != null && booking!.driverId!.isNotEmpty) ||
          booking?.status == 'accepted' ||
          booking?.status == 'in_progress';

      // 1) Rembourser d'abord un éventuel prépaiement wallet afin que le
      // solde reflète la réalité avant prélèvement de la pénalité.
      try {
        await WalletService.refundPrepaidWalletIfNeeded(
          booking: booking,
          bookingId: bookingId,
        );
      } catch (e) {
        debugPrint('FirestoreService wallet refund on cancel: $e');
      }

      // 2) Pénalité : débit wallet si solde suffisant, sinon outstanding.
      clientPenaltyResult = await WalletService.applyClientCancellationPenalty(
        clientId: clientId,
        bookingId: bookingId,
        acceptedAt: acceptedAt,
        rideStatus: booking?.rideStatus,
        phoneE164: booking?.clientPhone,
      );

      if (wasAcceptedByDriver) {
        try {
          await ClientAccountGuardService().recordCancellationAndCheckBlock(
            clientId: clientId,
            bookingId: bookingId,
            cancelReason: cancelReason,
            cancelReasonCustom: cancelReasonCustom,
            rideStatus: booking?.rideStatus,
            pickupAddress: booking?.pickupAddress,
            destinationAddress: booking?.destinationAddress,
          );
        } catch (e) {
          debugPrint('FirestoreService client cancellation guard: $e');
        }
      }
    }

    // Rétablir la commission si le client annule après acceptation
    if (cancelledBy == 'client' && driverId != null) {
      await _refundDriverCommissionIfNeeded(
        bookingId: bookingId,
        driverId: driverId,
      );
    }

    // Pénalité chauffeur (annulation par le chauffeur uniquement)
    if (cancelledBy == 'driver' && driverId != null) {
      await _applyDriverCancellationPenalty(
        driverId: driverId,
        bookingId: bookingId,
        booking: booking,
        cancellationReason: cancelReasonCustom ?? cancelReason,
      );
    }

    return clientPenaltyResult;
  }

  /// Applique une pénalité d'annulation chauffeur
  Future<void> _applyDriverCancellationPenalty({
    required String driverId,
    required String bookingId,
    required Booking? booking,
    String? cancellationReason,
  }) async {
    try {
      final driverPenaltyService = DriverPenaltyService();

      // Préparer les données de la réservation pour le service de pénalités
      final bookingData = <String, dynamic>{
        'estimatedPrice': booking?.estimatedPrice,
        'ridePrice': booking?.estimatedPrice,
        'price': booking?.estimatedPrice,
        'acceptedAt': booking?.commissionDeductedAt != null
            ? Timestamp.fromDate(booking!.commissionDeductedAt!)
            : null,
        'rideStatus': booking?.rideStatus,
        'clientId': booking?.clientId,
      };

      // Appliquer la pénalité
      await driverPenaltyService.applyDriverCancellationPenalty(
        driverId: driverId,
        bookingId: bookingId,
        bookingData: bookingData,
        cancellationReason: cancellationReason,
      );
    } catch (e) {
      debugPrint('FirestoreService _applyDriverCancellationPenalty: $e');
      // Ne pas bloquer l'annulation même en cas d'erreur de pénalité
    }
  }

  /// Rembourse intégralement la commission débitée à l'acceptation lorsque
  /// le **client** annule (idempotent via `commissionRefunded`).
  ///
  /// Ne dépend d'aucune requête composite sur `transactions` : la répartition
  /// balance / gains retirables est déjà stockée sur le booking à l'acceptation
  /// (`commissionChargedFromWithdrawable`). Une requête indexée manquante
  /// faisait échouer tout le remboursement en silence.
  Future<void> _refundDriverCommissionIfNeeded({
    required String bookingId,
    required String driverId,
  }) async {
    try {
      final bookingRef = _firestore.collection('bookings').doc(bookingId);
      // Même doc portefeuille que [acceptBooking] (`driverCredits/{driverId}`).
      final creditRef = _firestore.collection('driverCredits').doc(driverId);

      await _firestore.runTransaction((tx) async {
        final bookingSnap = await tx.get(bookingRef);
        if (!bookingSnap.exists) return;
        final data = bookingSnap.data() ?? {};
        if (data['cancelledBy'] != 'client') return;

        final commissionDeducted =
            (data['commissionDeducted'] as num?)?.toDouble() ?? 0.0;
        final commissionRefunded = data['commissionRefunded'] == true;
        if (commissionDeducted <= 0 || commissionRefunded) return;

        final restore = WalletService.planCommissionRefundRestore(
          commissionDeducted: commissionDeducted,
          chargedFromWithdrawable:
              (data['commissionChargedFromWithdrawable'] as num?)?.toDouble() ??
              0.0,
        );
        final balanceToRestore = restore.balanceToRestore;
        final withdrawableToRestore = restore.withdrawableToRestore;

        final creditSnap = await tx.get(creditRef);
        final balance =
            (creditSnap.data()?['balance'] as num?)?.toDouble() ?? 0.0;
        final withdrawable =
            (creditSnap.data()?['withdrawableEarnings'] as num?)?.toDouble() ??
            0.0;
        final newBalance = balance + balanceToRestore;
        final newWithdrawable = withdrawable + withdrawableToRestore;

        tx.set(creditRef, {
          'driverId': driverId,
          'balance': newBalance,
          'withdrawableEarnings': newWithdrawable,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        final transactionRef = _firestore.collection('transactions').doc();
        tx.set(transactionRef, {
          'driverId': driverId,
          'bookingId': bookingId,
          'type': 'commission_refund',
          'amount': commissionDeducted,
          'status': 'completed',
          'description': 'Remboursement commission après annulation client',
          'balanceBefore': balance,
          'balanceAfter': newBalance,
          'withdrawableBefore': withdrawable,
          'withdrawableAfter': newWithdrawable,
          if (withdrawableToRestore > 0)
            'withdrawableRestored': withdrawableToRestore,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });

        tx.update(bookingRef, {
          'commissionRefunded': true,
          'commissionRefundedAt': FieldValue.serverTimestamp(),
          'commissionRefundedAmount': commissionDeducted,
          'commissionRetainedAmount': 0,
        });
      });
    } catch (e, st) {
      debugPrint('Erreur remboursement commission chauffeur: $e\n$st');
    }
  }

  Future<void> completeBooking(String bookingId, {String? completedBy}) async {
    await _ensureAuth();
    final booking = await getBooking(bookingId);

    await updateBooking(bookingId, {
      'status': 'completed',
      'completedAt': FieldValue.serverTimestamp(),
      if (completedBy != null) 'completedBy': completedBy,
    });

    final driverId = booking?.driverId;
    if (driverId != null) {
      await _firestore.collection('drivers').doc(driverId).update({
        'isOccupied': false,
        'currentBookingId': null,
        'currentBookingStatus': 'completed',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    try {
      await triggerReferralRewardForCompletedBooking(bookingId);
    } catch (e) {
      debugPrint('Erreur récompense parrainage: $e');
    }
  }

  /// À appeler après avoir marqué une course comme terminée (ex. depuis RideCompletionService).
  /// Re-fetch le booking et déclenche la récompense parrainage si éligible.
  Future<void> triggerReferralRewardForCompletedBooking(
    String bookingId,
  ) async {
    try {
      final booking = await getBooking(bookingId);
      if (booking == null || booking.status != 'completed') return;
      await _maybeRewardReferralForCompletedBooking(booking);
    } catch (e) {
      debugPrint('Erreur récompense parrainage: $e');
    }
  }

  double _completedRidePriceForReferral(Booking booking) {
    final contract = LockedPriceHelper.contractPrice(booking);
    if (contract != null && contract > 0) return contract;
    final finalP = booking.finalPrice;
    if (finalP != null && finalP > 0) return finalP;
    final estimated = booking.estimatedPrice;
    if (estimated != null && estimated > 0) return estimated;
    return 0.0;
  }

  Future<void> _maybeRewardReferralForCompletedBooking(Booking booking) async {
    final clientId = booking.clientId;
    if (clientId == null || clientId.isEmpty) return;
    final price = _completedRidePriceForReferral(booking);
    final config = await getReferralConfig();
    if (config['enabled'] != true) return;
    final minRidePrice = config['minRidePrice'] as double? ?? 0.0;
    if (price <= 0 || price < minRidePrice) return;

    // Chercher un parrainage en attente pour ce client.
    final referralsSnap = await _firestore
        .collection('referrals')
        .where('childClientId', isEqualTo: clientId)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();
    if (referralsSnap.docs.isEmpty) return;
    final referralDoc = referralsSnap.docs.first;
    final data = referralDoc.data() as Map<String, dynamic>? ?? {};
    final parentClientId = data['parentClientId']?.toString();
    if (parentClientId == null || parentClientId.isEmpty) return;

    final rawParrain = config['rewardParrainAmount'];
    final rawFilleul = config['rewardFilleulAmount'];
    final rewardParrain = (rawParrain is num ? rawParrain.toDouble() : 0.0)
        .clamp(0.0, 1000000.0);
    final rewardFilleul = (rawFilleul is num ? rawFilleul.toDouble() : 0.0)
        .clamp(0.0, 1000000.0);
    if (rewardParrain <= 0 && rewardFilleul <= 0) return;

    final rawMax = config['maxRewardsPerParrain'];
    final maxRewardsPerParrain = rawMax is num ? rawMax.toInt() : 0;
    if (maxRewardsPerParrain > 0) {
      final countSnap = await _firestore
          .collection('referrals')
          .where('parentClientId', isEqualTo: parentClientId)
          .where('status', isEqualTo: 'rewarded')
          .limit(maxRewardsPerParrain + 1)
          .get();
      if (countSnap.docs.length >= maxRewardsPerParrain) {
        return;
      }
    }

    await _firestore.runTransaction((tx) async {
      tx.update(referralDoc.reference, {
        'status': 'rewarded',
        'firstRideBookingId': booking.bookingId,
        'firstRideCompletedAt': FieldValue.serverTimestamp(),
        'rewardParrainAmount': rewardParrain,
        'rewardFilleulAmount': rewardFilleul,
      });

      final parentRef = _firestore.collection('clients').doc(parentClientId);
      tx.set(parentRef, {
        'referralConversions': FieldValue.increment(1),
        if (rewardParrain > 0)
          'referralRewardsTotal': FieldValue.increment(rewardParrain),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });

    if (rewardParrain > 0) {
      await WalletService.creditClientWallet(
        clientId: parentClientId,
        amount: rewardParrain,
        bookingId: booking.bookingId ?? '',
        description: 'Bonus parrainage Dreba (parrain)',
      );
    }
    if (rewardFilleul > 0) {
      await WalletService.creditClientWallet(
        clientId: clientId,
        amount: rewardFilleul,
        bookingId: booking.bookingId ?? '',
        description: 'Bonus parrainage Dreba (filleul)',
      );
    }
  }

  Stream<List<Booking>> watchDriverBookings(
    String driverId, {
    int limit = 100,
  }) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('bookings')
          .where('driverId', isEqualTo: driverId)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map(
            (snapshot) =>
                snapshot.docs.map((doc) => Booking.fromFirestore(doc)).toList(),
          );
    })();
  }

  Stream<List<Booking>> watchPendingBookings(String? serviceType) {
    return (() async* {
      await _ensureAuth();
      Query query = _firestore
          .collection('bookings')
          .where('status', isEqualTo: 'pending')
          .orderBy('createdAt', descending: true);

      if (serviceType != null && serviceType.trim().isNotEmpty) {
        final normalized = serviceType.trim().toUpperCase();
        query = query.where('serviceType', isEqualTo: normalized);
      }

      yield* query.snapshots().map(
        (snapshot) =>
            snapshot.docs.map((doc) => Booking.fromFirestore(doc)).toList(),
      );
    })();
  }

  /// Demandes en attente dans un rayon donné (ex. 10 km) autour du chauffeur.
  /// Seules les réservations vraiment en attente (status pending, sans chauffeur assigné) sont retournées.
  /// Évite d'afficher brièvement des courses déjà acceptées ou terminées (cache/sync).
  Stream<List<Booking>> watchPendingBookingsNearby({
    required double driverLat,
    required double driverLng,
    double radiusKm = 10.0,
    String? serviceType,
    String? excludeDriverId,
  }) {
    return watchPendingBookings(serviceType).map((list) {
      final nearby = <Booking>[];
      for (final b in list) {
        // Ne montrer que les vraies demandes : pending et pas encore acceptées (pas de driverId)
        if (b.status != 'pending') continue;
        if (b.driverId != null && b.driverId!.trim().isNotEmpty) continue;
        if (excludeDriverId != null &&
            excludeDriverId.isNotEmpty &&
            b.rejectedByDriverIds.contains(excludeDriverId)) {
          continue;
        }
        final pickup = b.pickupLocation;
        if (pickup.isEmpty) continue;
        final lat = pickup['lat'] ?? pickup['latitude'];
        final lng = pickup['lng'] ?? pickup['longitude'] ?? pickup['lon'];
        if (lat == null || lng == null) continue;
        final pickLat = (lat is num) ? lat.toDouble() : 0.0;
        final pickLng = (lng is num) ? lng.toDouble() : 0.0;
        if (_calculateDistance(driverLat, driverLng, pickLat, pickLng) <=
            radiusKm) {
          nearby.add(b);
        }
      }
      return nearby;
    });
  }

  Future<List<Driver>> _filterDriversWithCredits(List<Driver> drivers) async {
    if (drivers.isEmpty) return drivers;
    try {
      final futures = drivers.map((driver) async {
        try {
          final snap = await _firestore
              .collection('driverCredits')
              .doc(driver.driverId)
              .get();
          final balance = (snap.data()?['balance'] as num?)?.toDouble() ?? 0.0;
          return balance >= 0 ? driver : null;
        } catch (_) {
          return null;
        }
      }).toList();

      final filtered = await Future.wait(futures);
      return filtered.whereType<Driver>().toList();
    } catch (e) {
      debugPrint('Erreur filtrage crédits chauffeurs: $e');
      return [];
    }
  }

  /// Accepte une course. Un seul chauffeur peut l'accepter : transaction Firestore
  /// (lecture puis écriture atomique) garantit qu'en cas de double clic ou deux
  /// chauffeurs en même temps, une seule acceptation est enregistrée ; l'autre
  /// reçoit "Cette course a déjà été acceptée par un autre chauffeur."
  Future<void> acceptBooking({
    required String bookingId,
    required String driverId,
    required String driverName,
    required String driverPhoneE164,
  }) async {
    await _ensureAuth();

    final pricingConfig = await PricingService.getPricingConfig();
    String? businessError;

    await _firestore.runTransaction((transaction) async {
      final bookingRef = _firestore.collection('bookings').doc(bookingId);
      final bookingSnap = await transaction.get(bookingRef);
      if (!bookingSnap.exists) {
        businessError = 'Réservation introuvable';
        return;
      }
      final booking = Booking.fromFirestore(bookingSnap);
      if (booking.status != 'pending') {
        businessError =
            'Cette course a déjà été acceptée par un autre chauffeur.';
        return;
      }
      if (booking.driverId != null && booking.driverId!.trim().isNotEmpty) {
        businessError =
            'Cette course a déjà été acceptée par un autre chauffeur.';
        return;
      }

      final driverRef = _firestore.collection('drivers').doc(driverId);
      final driverSnap = await transaction.get(driverRef);
      if (!driverSnap.exists) {
        businessError =
            'Profil chauffeur introuvable. Déconnectez-vous puis reconnectez-vous.';
        return;
      }
      final driverData = driverSnap.data() ?? {};
      final currentBookingId = driverData['currentBookingId']
          ?.toString()
          .trim();
      if (driverData['isOccupied'] == true ||
          (currentBookingId != null && currentBookingId.isNotEmpty)) {
        var hasActiveRide = driverData['isOccupied'] == true;
        if (currentBookingId != null &&
            currentBookingId.isNotEmpty &&
            currentBookingId != bookingId) {
          final activeBookingRef = _firestore
              .collection('bookings')
              .doc(currentBookingId);
          final activeBookingSnap = await transaction.get(activeBookingRef);
          if (activeBookingSnap.exists) {
            final activeStatus =
                (activeBookingSnap.data()?['status'] as String?)
                    ?.toLowerCase()
                    .trim();
            hasActiveRide = const {
              'pending',
              'accepted',
              'driver_approaching',
              'driver_arrived',
              'in_progress',
            }.contains(activeStatus);
          } else {
            hasActiveRide = false;
          }
        }
        if (hasActiveRide) {
          businessError =
              'Vous avez déjà une course en cours. Terminez-la avant d\'en accepter une autre.';
          return;
        }
      }

      final ridePrice =
          LockedPriceHelper.contractPrice(booking) ??
          booking.estimatedPrice ??
          0.0;
      final commissionPercent = pricingConfig.commissionPercentForCategory(
        PricingService.categoryFromBookingFields(
          taxiCategory: booking.taxiCategory,
          serviceType: booking.serviceType,
        ),
      );
      final commission = PricingService.commissionOnAmountWithPercent(
        ridePrice,
        commissionPercent,
      );
      final driverEarnings = ridePrice - commission;
      var commissionChargedFromBalance = 0.0;
      var commissionChargedFromWithdrawable = 0.0;

      if (commission > 0) {
        final creditRef = _firestore.collection('driverCredits').doc(driverId);
        final creditSnap = await transaction.get(creditRef);
        final creditData = creditSnap.data() ?? {};
        final currentBalance =
            (creditData['balance'] as num?)?.toDouble() ?? 0.0;
        final withdrawableEarnings =
            (creditData['withdrawableEarnings'] as num?)?.toDouble() ?? 0.0;
        CommissionDeductionResult deduction;
        try {
          deduction = WalletService.planCommissionDeduction(
            balance: currentBalance,
            withdrawableEarnings: withdrawableEarnings,
            commission: commission,
          );
        } on StateError {
          throw Exception(
            'Solde crédit insuffisant pour prendre cette course. Rechargez votre compte.',
          );
        }
        transaction.set(creditRef, {
          'driverId': driverId,
          'balance': deduction.newBalance,
          'withdrawableEarnings': deduction.newWithdrawable,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        final txRef = _firestore.collection('transactions').doc();
        transaction.set(txRef, {
          'driverId': driverId,
          'bookingId': bookingId,
          'type': 'commission',
          'amount': commission,
          'status': 'completed',
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
          'balanceBefore': currentBalance,
          'balanceAfter': deduction.newBalance,
          if (deduction.fromWithdrawable > 0)
            'withdrawableUsed': deduction.fromWithdrawable,
          if (deduction.fromWithdrawable > 0)
            'withdrawableBefore': withdrawableEarnings,
          if (deduction.fromWithdrawable > 0)
            'withdrawableAfter': deduction.newWithdrawable,
        });
        commissionChargedFromBalance = deduction.fromBalance;
        commissionChargedFromWithdrawable = deduction.fromWithdrawable;
      }

      transaction.update(bookingRef, {
        'status': 'accepted',
        'driverId': driverId,
        'driverName': driverName,
        'driverPhone': driverPhoneE164,
        'acceptedAt': FieldValue.serverTimestamp(),
        'commission': commission,
        'driverEarnings': driverEarnings,
        'commissionPercent': commissionPercent,
        'commissionDeducted': commission,
        'commissionDeductedAt': FieldValue.serverTimestamp(),
        if (commission > 0)
          'commissionChargedFromBalance': commissionChargedFromBalance,
        if (commission > 0)
          'commissionChargedFromWithdrawable':
              commissionChargedFromWithdrawable,
        'commissionRefunded': false,
        'rideStatus': 'driver_approaching',
        'lockedPrice': ridePrice, // Prix verrouillé pour sécurité
        'priceLockedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      transaction.update(driverRef, {
        'isOccupied': true,
        'currentBookingId': bookingId,
        'currentBookingStatus': 'accepted',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
    if (businessError != null) {
      throw Exception(businessError!);
    }

    // Données booking/ridePrice hors transaction : relecture pour sécurité financière
    final bookingSnapAfter = await _firestore
        .collection('bookings')
        .doc(bookingId)
        .get();
    final bookingAfter = bookingSnapAfter.exists
        ? Booking.fromFirestore(bookingSnapAfter)
        : null;
    final clientId = bookingAfter?.clientId;
    final ridePrice = bookingAfter?.estimatedPrice ?? 0.0;

    // Créer le contrat financier électronique (sécurité)
    try {
      final financialSecurityService = FinancialSecurityService();
      if (clientId != null && clientId.isNotEmpty) {
        await financialSecurityService.createFinancialContract(
          bookingId: bookingId,
          clientId: clientId,
          driverId: driverId,
          agreedPrice: ridePrice,
        );
        // Créer garantie de paiement pour le chauffeur
        await financialSecurityService.createPaymentGuarantee(
          bookingId: bookingId,
          clientId: clientId,
          driverId: driverId,
          amount: ridePrice,
        );
      }
    } catch (securityError) {
      debugPrint('⚠️ Erreur création contrat financier: $securityError');
    }

    // Détecter annulations suspectes (sécurité)
    try {
      final financialSecurityService = FinancialSecurityService();
      if (clientId != null && clientId.isNotEmpty) {
        financialSecurityService
            .detectSuspiciousCancellation(
              bookingId: bookingId,
              driverId: driverId,
              clientId: clientId,
            )
            .catchError((err) => debugPrint('Erreur détection fraude: $err'));
      }
    } catch (detectionError) {
      debugPrint('⚠️ Erreur détection fraude: $detectionError');
    }

    // Commission prélevée à l'acceptation (crédit chauffeur)
    await MatchingMetricsService.recordAccepted(
      driverId: driverId,
      bookingId: bookingId,
    );
  }

  Future<void> rejectBooking({
    required String bookingId,
    required String driverId,
  }) async {
    await _ensureAuth();
    await _firestore.collection('bookings').doc(bookingId).update({
      'rejectedByDriverIds': FieldValue.arrayUnion([driverId]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    final driverRef = _firestore.collection('drivers').doc(driverId);
    final driverSnap = await driverRef.get();
    if (driverSnap.exists &&
        (driverSnap.data()?['currentBookingId'] == bookingId)) {
      await driverRef.update({
        'isOccupied': false,
        'currentBookingId': null,
        'currentBookingStatus': null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await MatchingMetricsService.recordRejected(
      driverId: driverId,
      bookingId: bookingId,
    );
  }

  /// Met à jour le statut détaillé de la course (driver_approaching, arrived, departed, en_route, arrived_destination).
  /// Lors du passage à 'departed', enregistre rideStartedAt pour le calcul de la durée réelle en fin de course.
  Future<void> updateRideStatus({
    required String bookingId,
    required String rideStatus,
  }) async {
    await _ensureAuth();
    final updates = <String, dynamic>{
      'rideStatus': rideStatus,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (rideStatus == 'arrived' || rideStatus == 'driver_arrived') {
      updates['arrivedAt'] = FieldValue.serverTimestamp();
    }
    if (rideStatus == 'departed' || rideStatus == 'en_route') {
      updates['rideStartedAt'] = FieldValue.serverTimestamp();
      if (rideStatus == 'en_route') {
        updates['status'] = 'in_progress';
      }
    }
    await updateBooking(bookingId, updates);
  }

  Future<void> updateDriverLocationOnBooking({
    required String bookingId,
    required double lat,
    required double lng,
    double? heading,
    double? speedKmh,
  }) async {
    await _ensureAuth();
    // Heading invalide (souvent -1) : ne pas polluer le lissage client.
    final safeHeading =
        (heading != null && heading.isFinite && heading >= 0) ? heading : null;
    final safeSpeed =
        (speedKmh != null && speedKmh.isFinite && speedKmh >= 0) ? speedKmh : null;
    final trailPoint = <String, dynamic>{
      'lat': lat,
      'lng': lng,
      'recordedAtMs': DateTime.now().millisecondsSinceEpoch,
      if (safeHeading != null) 'heading': safeHeading,
      if (safeSpeed != null) 'speedKmh': safeSpeed,
    };
    await updateBooking(bookingId, {
      'driverLocation': {
        'lat': lat,
        'lng': lng,
        if (safeHeading != null) 'heading': safeHeading,
        if (safeSpeed != null) 'speedKmh': safeSpeed,
      },
      'driverLocationUpdatedAt': FieldValue.serverTimestamp(),
      'rideLocationTrail': FieldValue.arrayUnion([trailPoint]),
    });
  }

  // Drivers
  Future<Driver?> getDriver(String driverId) async {
    await _ensureAuth();
    try {
      final identity = AccountIdentityService();
      return await identity.findDriver(driverId: driverId, phone: driverId);
    } catch (e) {
      debugPrint('Erreur récupération chauffeur: $e');
      return null;
    }
  }

  Stream<List<Driver>> watchAvailableDrivers(String? serviceType) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore.collection('drivers').snapshots().asyncMap((
        snapshot,
      ) async {
        final drivers = <Driver>[];
        for (final doc in snapshot.docs) {
          final d = Driver.fromFirestore(doc);
          if (d.status != 'approved') continue;
          if (d.isOnline != true) continue;
          if (d.isBlocked == true) continue;
          if (d.isOccupied == true) continue;
          if (serviceType != null && d.serviceType != null) {
            final st = (d.serviceType!).toUpperCase();
            final wanted = serviceType.toUpperCase();
            if (st != wanted) continue;
          }
          final loc = d.location;
          if (loc == null) continue;
          final lat = loc['lat'] ?? loc['latitude'];
          final lng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
          if (lat == null || lng == null) continue;
          drivers.add(d);
        }
        return _filterDriversWithCredits(drivers);
      });
    })();
  }

  Future<List<Driver>> getNearbyDrivers({
    required double latitude,
    required double longitude,
    double maxDistanceKm = 10.0,
    int limit = 10,
    String? serviceType,
  }) async {
    await _ensureAuth();
    try {
      final snapshot = await _firestore.collection('drivers').get();
      final drivers = <Driver>[];
      final distances = <String, double>{};

      for (final doc in snapshot.docs) {
        final driver = Driver.fromFirestore(doc);
        if (driver.status != 'approved') continue;
        if (driver.isOnline != true) continue;
        if (driver.isBlocked == true) continue;
        if (driver.isOccupied == true) continue;
        if (serviceType != null && driver.serviceType != null) {
          final st = (driver.serviceType!).toUpperCase();
          if (st != serviceType.toUpperCase()) continue;
        }
        if (driver.location == null) continue;
        final driverLoc = driver.location!;
        final driverLat = driverLoc['lat'] ?? driverLoc['latitude'];
        final driverLng =
            driverLoc['lng'] ?? driverLoc['longitude'] ?? driverLoc['lon'];
        if (driverLat == null || driverLng == null) continue;
        final lat = _locationValueToDouble(driverLat);
        final lng = _locationValueToDouble(driverLng);
        if (lat == null || lng == null) continue;
        final distance = _calculateDistance(latitude, longitude, lat, lng);
        if (distance <= maxDistanceKm) {
          drivers.add(driver);
          distances[driver.driverId] = distance;
        }
      }

      final filteredDrivers = await _filterDriversWithCredits(drivers);
      final indexed = List.generate(filteredDrivers.length, (i) => i);
      indexed.sort((a, b) {
        final d1 = distances[filteredDrivers[a].driverId] ?? double.infinity;
        final d2 = distances[filteredDrivers[b].driverId] ?? double.infinity;
        return d1.compareTo(d2);
      });

      return indexed.take(limit).map((i) => filteredDrivers[i]).toList();
    } catch (e) {
      debugPrint('Erreur récupération chauffeurs proches: $e');
      return [];
    }
  }

  /// Convertit une valeur Firestore (num, String, etc.) en double de façon robuste.
  static double? _locationValueToDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadius = 6371;
    final double dLat = _toRadians(lat2 - lat1);
    final double dLon = _toRadians(lon2 - lon1);

    final double a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  double _toRadians(double degrees) => degrees * (math.pi / 180);

  Future<bool> isDriverOccupied(String driverId) async {
    await _ensureAuth();
    try {
      final driverDoc = await _firestore
          .collection('drivers')
          .doc(driverId)
          .get();
      if (driverDoc.exists) {
        final data = driverDoc.data();
        if (data != null && data['isOccupied'] == true) return true;
      }

      final activeBookings = await _firestore
          .collection('bookings')
          .where('driverId', isEqualTo: driverId)
          .where('status', whereIn: ['accepted', 'in_progress'])
          .limit(1)
          .get();

      return activeBookings.docs.isNotEmpty;
    } catch (e) {
      debugPrint('Erreur vérification statut occupé: $e');
      return false;
    }
  }

  /// Met à jour la position (et optionnellement le cap GPS 0–360°) du chauffeur.
  Future<void> updateDriverLocation(
    String driverId,
    double latitude,
    double longitude, {
    double? heading,
  }) async {
    await _ensureAuth();
    final ref = _firestore.collection('drivers').doc(driverId);
    final locationData = {
      'lat': latitude,
      'lng': longitude,
      'latitude': latitude,
      'longitude': longitude,
      if (heading != null && heading >= 0 && heading <= 360) 'heading': heading,
    };
    try {
      await ref.set({
        'location': locationData,
        'locationUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('⚠️ updateDriverLocation erreur: $e');
      rethrow;
    }
  }

  Future<void> updateDriverOnlineStatus(String driverId, bool isOnline) async {
    await _ensureAuth();
    final ref = _firestore.collection('drivers').doc(driverId);
    try {
      await ref.set({
        'isOnline': isOnline,
        'statusUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('⚠️ updateDriverOnlineStatus erreur: $e');
      rethrow;
    }
  }

  /// Enregistre le token FCM du chauffeur pour recevoir les push notifications.
  Future<void> updateDriverFcmToken(String driverId, String token) async {
    await _ensureAuth();
    try {
      await _firestore.collection('drivers').doc(driverId).set({
        'fcmToken': token,
        'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('⚠️ updateDriverFcmToken erreur: $e');
      rethrow;
    }
  }

  /// Ajoute une notification pour un chauffeur (utilisé par l'app ou Cloud Functions).
  /// Pour type 'lost_item', passer lostItemReportId pour que le chauffeur puisse retrouver le signalement.
  Future<void> addDriverNotification({
    required String driverId,
    required String title,
    required String message,
    String? driverPhoneE164,
    String? bookingId,
    String type = 'new_booking',
    String? lostItemReportId,
    String? urgency,
    String? screen,
    String? notificationUid,
    /// Si true, la Cloud Function onCreate n’envoie pas de FCM (déjà poussé ailleurs).
    bool? pushDelivered,
  }) async {
    await _ensureAuth();
    final keys = notificationLookupKeysForDriver(
      driverId: driverId,
      driverPhoneE164: driverPhoneE164,
    );
    if (keys.isEmpty) return;
    final uid = _deriveNotificationUid(
      type: type,
      bookingId: bookingId,
      fallbackEntityId: lostItemReportId,
      explicitUid: notificationUid,
    );
    final resolvedUrgency = (urgency ?? '').trim().isEmpty
        ? _notificationUrgencyForType(type)
        : urgency!.trim().toLowerCase();
    final resolvedScreen = (screen ?? '').trim().isEmpty
        ? _defaultScreenForNotificationType(type: type, forDriver: true)
        : screen!.trim();
    final expiresAt = DateTime.now().add(_notificationTtlForType(type));
    final payload = <String, dynamic>{
      'title': title,
      'message': message,
      if (bookingId != null) 'bookingId': bookingId,
      'type': type,
      'urgency': resolvedUrgency,
      if (resolvedScreen != null && resolvedScreen.isNotEmpty)
        'screen': resolvedScreen,
      if (uid != null && uid.isNotEmpty) 'notificationUid': uid,
      if (lostItemReportId != null) 'lostItemReportId': lostItemReportId,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(expiresAt),
      if (pushDelivered != null) 'pushDelivered': pushDelivered,
      if (pushDelivered == true)
        'pushDeliveredAt': FieldValue.serverTimestamp(),
    };
    for (final key in keys) {
      final col = _firestore
          .collection('driverNotifications')
          .doc(key)
          .collection('items');
      if (uid != null && uid.isNotEmpty) {
        await col.doc(uid).set(payload, SetOptions(merge: true));
      } else {
        await col.add(payload);
      }
    }
  }

  /// Stream des notifications d'un chauffeur.
  Stream<List<Map<String, dynamic>>> watchDriverNotifications(String driverId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('driverNotifications')
          .doc(driverId)
          .collection('items')
          .orderBy('createdAt', descending: true)
          .limit(50)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map(
                  (doc) => {
                    'id': doc.id,
                    ...doc.data(),
                    'createdAt': (doc.data()['createdAt'] as Timestamp?)
                        ?.toDate(),
                  },
                )
                .toList(),
          );
    })();
  }

  Stream<List<Map<String, dynamic>>> watchDriverNotificationsForSession({
    String? driverId,
    String? driverPhoneE164,
  }) {
    return (() async* {
      await _ensureAuth();
      final keys = notificationLookupKeysForDriver(
        driverId: driverId,
        driverPhoneE164: driverPhoneE164,
      );
      if (keys.isEmpty) {
        yield const <Map<String, dynamic>>[];
        return;
      }

      final controller =
          StreamController<List<Map<String, dynamic>>>.broadcast();
      final latestByKey = <String, List<Map<String, dynamic>>>{};
      final subs = <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];

      void emitMerged() {
        final merged = <Map<String, dynamic>>[];
        final seen = <String>{};
        for (final list in latestByKey.values) {
          for (final item in list) {
            final dedupeKey =
                (item['notificationUid'] as String?) ??
                '${item['_recipientKey']}:${item['id']}';
            if (seen.add(dedupeKey)) merged.add(item);
          }
        }
        merged.removeWhere(_isInboxNotificationExpired);
        merged.sort(_compareNotificationsNewestFirst);
        if (!controller.isClosed) controller.add(merged);
      }

      for (final key in keys) {
        final sub = _firestore
            .collection('driverNotifications')
            .doc(key)
            .collection('items')
            .orderBy('createdAt', descending: true)
            .limit(50)
            .snapshots()
            .listen((snapshot) {
              latestByKey[key] = snapshot.docs
                  .map((doc) => _mapNotificationDoc(doc, recipientKey: key))
                  .toList();
              emitMerged();
            });
        subs.add(sub);
      }

      controller.onCancel = () async {
        for (final sub in subs) {
          await sub.cancel();
        }
      };

      emitMerged();
      yield* controller.stream;
    })();
  }

  Stream<int> watchDriverUnreadNotificationCountForSession({
    String? driverId,
    String? driverPhoneE164,
  }) {
    return watchDriverNotificationsForSession(
      driverId: driverId,
      driverPhoneE164: driverPhoneE164,
    ).map(
      (items) => items
          .where((n) => n['isRead'] != true && !_isInboxNotificationExpired(n))
          .length,
    );
  }

  /// Marque une notification comme lue.
  Future<void> markDriverNotificationRead(
    String driverId,
    String notificationId,
  ) async {
    await _ensureAuth();
    await _firestore
        .collection('driverNotifications')
        .doc(driverId)
        .collection('items')
        .doc(notificationId)
        .update({'isRead': true});
  }

  Future<void> markDriverNotificationReadForSession({
    required String notificationId,
    required String recipientKey,
  }) async {
    await _ensureAuth();
    if (notificationId.trim().isEmpty || recipientKey.trim().isEmpty) return;
    await _firestore
        .collection('driverNotifications')
        .doc(recipientKey)
        .collection('items')
        .doc(notificationId)
        .update({'isRead': true});
  }

  Future<void> markAllDriverNotificationsReadForSession({
    String? driverId,
    String? driverPhoneE164,
  }) async {
    await _ensureAuth();
    final keys = notificationLookupKeysForDriver(
      driverId: driverId,
      driverPhoneE164: driverPhoneE164,
    );
    await _batchMarkUnreadNotificationsRead(
      collectionRoot: 'driverNotifications',
      recipientKeys: keys,
    );
  }

  /// Supprime les notifications inbox expirées (TTL) pour la session chauffeur.
  Future<int> purgeExpiredDriverNotificationsForSession({
    String? driverId,
    String? driverPhoneE164,
  }) async {
    await _ensureAuth();
    final keys = notificationLookupKeysForDriver(
      driverId: driverId,
      driverPhoneE164: driverPhoneE164,
    );
    final now = DateTime.now();
    var deleted = 0;
    for (final key in keys) {
      final snap = await _firestore
          .collection('driverNotifications')
          .doc(key)
          .collection('items')
          .orderBy('createdAt', descending: true)
          .limit(80)
          .get();
      for (final doc in snap.docs) {
        final data = doc.data();
        final type = data['type']?.toString() ?? '';
        final createdAt = (data['createdAt'] as Timestamp?)?.toDate();
        final expiresAt = (data['expiresAt'] as Timestamp?)?.toDate() ??
            (createdAt?.add(_notificationTtlForType(type)));
        if (expiresAt != null && !expiresAt.isAfter(now)) {
          await doc.reference.delete();
          deleted++;
        }
      }
    }
    return deleted;
  }

  /// Enregistre le token FCM du client (téléphone E.164 + clés alternatives).
  Future<void> updateClientFcmToken(
    String clientPhoneE164,
    String token, {
    String? clientId,
  }) async {
    await _ensureAuth();
    try {
      final normalized = clientPhoneE164.replaceAll(RegExp(r'\s'), '');
      final digits = normalized.replaceAll(RegExp(r'\D'), '');
      final phone8 = digits.length >= 8
          ? digits.substring(digits.length - 8)
          : digits;

      final payload = {
        'fcmToken': token,
        'phoneE164': normalized,
        if (clientId != null && clientId.isNotEmpty) 'clientId': clientId,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final keys = <String>{
        normalized,
        if (phone8.isNotEmpty) phone8,
        if (clientId != null && clientId.isNotEmpty) clientId,
      };

      for (final key in keys) {
        await _firestore
            .collection('clientFcmTokens')
            .doc(key)
            .set(payload, SetOptions(merge: true));
      }

      if (clientId != null && clientId.isNotEmpty) {
        await _firestore.collection('clients').doc(clientId).set({
          'fcmToken': token,
          'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('⚠️ updateClientFcmToken erreur: $e');
      rethrow;
    }
  }

  static String normalizePhoneNotificationKey(String? phoneE164) {
    final normalized = (phoneE164 ?? '').replaceAll(RegExp(r'\s'), '').trim();
    if (normalized.isEmpty) return '';
    if (normalized.startsWith('+')) return normalized;
    final digits = normalized.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    if (digits.length == 8) return '+227$digits';
    return '+$digits';
  }

  static Set<String> notificationLookupKeysForClient({
    String? clientPhoneE164,
    String? clientId,
  }) {
    final keys = <String>{};
    final normalizedPhone = normalizePhoneNotificationKey(clientPhoneE164);
    final digits = normalizedPhone.replaceAll(RegExp(r'\D'), '');
    final phone8 = digits.length >= 8
        ? digits.substring(digits.length - 8)
        : '';
    final trimmedClientId = (clientId ?? '').trim();
    if (normalizedPhone.isNotEmpty) keys.add(normalizedPhone);
    if (phone8.isNotEmpty) keys.add(phone8);
    if (trimmedClientId.isNotEmpty) keys.add(trimmedClientId);
    return keys;
  }

  static Set<String> notificationLookupKeysForDriver({
    String? driverId,
    String? driverPhoneE164,
  }) {
    final keys = <String>{};
    final trimmedDriverId = (driverId ?? '').trim();
    final normalizedPhone = normalizePhoneNotificationKey(driverPhoneE164);
    final digits = normalizedPhone.replaceAll(RegExp(r'\D'), '');
    final phone8 = digits.length >= 8
        ? digits.substring(digits.length - 8)
        : '';
    if (trimmedDriverId.isNotEmpty) keys.add(trimmedDriverId);
    if (normalizedPhone.isNotEmpty) keys.add(normalizedPhone);
    if (phone8.isNotEmpty) keys.add(phone8);
    return keys;
  }

  /// Inbox : plus récent en premier (comme Uber / Bolt).
  static int _compareNotificationsNewestFirst(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
  ) {
    final aDt = a['createdAt'] as DateTime?;
    final bDt = b['createdAt'] as DateTime?;
    if (aDt == null && bDt == null) return 0;
    if (aDt == null) return 1;
    if (bDt == null) return -1;
    return bDt.compareTo(aDt);
  }

  static String _notificationUrgencyForType(String type) {
    switch (type.trim().toLowerCase()) {
      case 'new_booking':
      case 'account_blocked':
        return 'critical';
      case 'ride_chat':
      case 'support_chat':
      case 'driver_arrived':
      case 'driver_en_route':
      case 'ride_started':
      case 'arrived_destination':
      case 'booking_update':
      case 'lost_item':
      case 'payment_dispute':
      case 'ride_dispute':
      case 'cancellation_warning':
        return 'high';
      default:
        return 'normal';
    }
  }

  /// TTL inbox (jours/heures) — aligné Uber/Bolt : offres courtes, wallet plus long.
  static Duration _notificationTtlForType(String type) {
    switch (type.trim().toLowerCase()) {
      case 'new_booking':
        return const Duration(hours: 6);
      case 'driver_arrived':
      case 'driver_en_route':
      case 'ride_started':
      case 'arrived_destination':
      case 'booking_update':
        return const Duration(hours: 48);
      case 'ride_chat':
      case 'support_chat':
        return const Duration(days: 7);
      case 'promo':
      case 'favorite_driver_online':
      case 'announcement':
      case 'info':
      case 'alert':
      case 'admin_message':
        return const Duration(days: 14);
      case 'recharge_approved':
      case 'recharge_rejected':
      case 'recharge_status':
      case 'withdrawal_approved':
      case 'withdrawal_rejected':
      case 'withdrawal_update':
      case 'wallet_update':
      case 'payment_confirmed':
      case 'payment_dispute':
      case 'dispute_resolved':
      case 'ride_dispute':
      case 'account_blocked':
      case 'cancellation_warning':
      case 'lost_item':
        return const Duration(days: 30);
      default:
        return const Duration(days: 14);
    }
  }

  static bool _isInboxNotificationExpired(Map<String, dynamic> n) {
    final type = n['type']?.toString() ?? '';
    final createdAt = n['createdAt'] as DateTime?;
    final expiresAt = n['expiresAt'] as DateTime? ??
        createdAt?.add(_notificationTtlForType(type));
    if (expiresAt == null) return false;
    return !expiresAt.isAfter(DateTime.now());
  }

  static Map<String, dynamic> _mapNotificationDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    String? recipientKey,
  }) {
    final data = doc.data();
    return {
      'id': doc.id,
      ...data,
      if (recipientKey != null) '_recipientKey': recipientKey,
      'createdAt': (data['createdAt'] as Timestamp?)?.toDate(),
      'expiresAt': (data['expiresAt'] as Timestamp?)?.toDate(),
    };
  }

  static String? _defaultScreenForNotificationType({
    required String type,
    required bool forDriver,
  }) {
    final t = type.trim().toLowerCase();
    if (forDriver) {
      switch (t) {
        case 'new_booking':
          return 'driver_requests';
        case 'support_chat':
          return 'support';
        case 'ride_chat':
        case 'lost_item':
          return 'driver_active_ride';
        case 'withdrawal_approved':
        case 'withdrawal_rejected':
        case 'withdrawal_update':
        case 'recharge_approved':
        case 'recharge_rejected':
        case 'recharge_status':
        case 'wallet_update':
        case 'payment_dispute':
        case 'dispute_resolved':
        case 'payment_confirmed':
          return 'driver_wallet';
        case 'cancellation_warning':
        case 'account_blocked':
        case 'announcement':
        case 'info':
        case 'alert':
        case 'admin_message':
        case 'promo':
          return 'driver_home';
      }
      return null;
    }
    switch (t) {
      case 'support_chat':
        return 'support';
      case 'ride_chat':
      case 'driver_arrived':
      case 'driver_en_route':
      case 'ride_started':
      case 'arrived_destination':
      case 'booking_update':
        return 'client_active_ride';
      case 'recharge_approved':
      case 'recharge_rejected':
      case 'recharge_status':
      case 'wallet_update':
      case 'payment_confirmed':
      case 'payment_dispute':
      case 'dispute_resolved':
      case 'ride_dispute':
        return 'client_wallet';
      case 'promo':
      case 'favorite_driver_online':
      case 'announcement':
      case 'info':
      case 'alert':
      case 'admin_message':
        return 'client_home';
      case 'account_blocked':
        return 'client_home';
    }
    return null;
  }

  static String? _deriveNotificationUid({
    required String type,
    String? bookingId,
    String? fallbackEntityId,
    String? explicitUid,
  }) {
    final provided = (explicitUid ?? '').trim();
    if (provided.isNotEmpty) return provided;
    final t = type.trim().toLowerCase();
    if (t == 'ride_chat') return null;
    if (t == 'support_chat') {
      final entity = (fallbackEntityId ?? '').trim();
      if (entity.isNotEmpty) return 'support_chat:$entity';
      return null;
    }
    final booking = (bookingId ?? '').trim();
    if (booking.isNotEmpty) return '$t:$booking';
    final entity = (fallbackEntityId ?? '').trim();
    if (entity.isNotEmpty) return '$t:$entity';
    return null;
  }

  /// Ajoute une notification pour un client.
  Future<void> addClientNotification({
    required String clientPhoneE164,
    required String title,
    required String message,
    String? clientId,
    String? bookingId,
    String type = 'booking_update',
    String? urgency,
    String? screen,
    String? notificationUid,
  }) async {
    await _ensureAuth();
    final keys = notificationLookupKeysForClient(
      clientPhoneE164: clientPhoneE164,
      clientId: clientId,
    );
    if (keys.isEmpty) return;
    final uid = _deriveNotificationUid(
      type: type,
      bookingId: bookingId,
      explicitUid: notificationUid,
    );
    final resolvedUrgency = (urgency ?? '').trim().isEmpty
        ? _notificationUrgencyForType(type)
        : urgency!.trim().toLowerCase();
    final resolvedScreen = (screen ?? '').trim().isEmpty
        ? _defaultScreenForNotificationType(type: type, forDriver: false)
        : screen!.trim();
    final expiresAt = DateTime.now().add(_notificationTtlForType(type));
    final payload = <String, dynamic>{
      'title': title,
      'message': message,
      if (bookingId != null) 'bookingId': bookingId,
      'type': type,
      'urgency': resolvedUrgency,
      if (resolvedScreen != null && resolvedScreen.isNotEmpty)
        'screen': resolvedScreen,
      if (uid != null && uid.isNotEmpty) 'notificationUid': uid,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(expiresAt),
    };
    for (final key in keys) {
      final col = _firestore
          .collection('clientNotifications')
          .doc(key)
          .collection('items');
      if (uid != null && uid.isNotEmpty) {
        await col.doc(uid).set(payload, SetOptions(merge: true));
      } else {
        await col.add(payload);
      }
    }
  }

  /// Stream des notifications d'un client.
  Stream<List<Map<String, dynamic>>> watchClientNotifications(
    String clientPhoneE164,
  ) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('clientNotifications')
          .doc(clientPhoneE164)
          .collection('items')
          .orderBy('createdAt', descending: true)
          .limit(50)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map(
                  (doc) => {
                    'id': doc.id,
                    ...doc.data(),
                    'createdAt': (doc.data()['createdAt'] as Timestamp?)
                        ?.toDate(),
                  },
                )
                .toList(),
          );
    })();
  }

  Stream<List<Map<String, dynamic>>> watchClientNotificationsForSession({
    String? clientPhoneE164,
    String? clientId,
  }) {
    return (() async* {
      await _ensureAuth();
      final keys = notificationLookupKeysForClient(
        clientPhoneE164: clientPhoneE164,
        clientId: clientId,
      );
      if (keys.isEmpty) {
        yield const <Map<String, dynamic>>[];
        return;
      }

      final controller =
          StreamController<List<Map<String, dynamic>>>.broadcast();
      final latestByKey = <String, List<Map<String, dynamic>>>{};
      final subs = <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];

      void emitMerged() {
        final merged = <Map<String, dynamic>>[];
        final seen = <String>{};
        for (final list in latestByKey.values) {
          for (final item in list) {
            final dedupeKey =
                (item['notificationUid'] as String?) ??
                '${item['_recipientKey']}:${item['id']}';
            if (seen.add(dedupeKey)) merged.add(item);
          }
        }
        merged.removeWhere(_isInboxNotificationExpired);
        merged.sort(_compareNotificationsNewestFirst);
        if (!controller.isClosed) controller.add(merged);
      }

      for (final key in keys) {
        final sub = _firestore
            .collection('clientNotifications')
            .doc(key)
            .collection('items')
            .orderBy('createdAt', descending: true)
            .limit(50)
            .snapshots()
            .listen((snapshot) {
              latestByKey[key] = snapshot.docs
                  .map((doc) => _mapNotificationDoc(doc, recipientKey: key))
                  .toList();
              emitMerged();
            });
        subs.add(sub);
      }

      controller.onCancel = () async {
        for (final sub in subs) {
          await sub.cancel();
        }
      };

      emitMerged();
      yield* controller.stream;
    })();
  }

  Stream<int> watchClientUnreadNotificationCountForSession({
    String? clientPhoneE164,
    String? clientId,
  }) {
    return watchClientNotificationsForSession(
      clientPhoneE164: clientPhoneE164,
      clientId: clientId,
    ).map(
      (items) => items
          .where((n) => n['isRead'] != true && !_isInboxNotificationExpired(n))
          .length,
    );
  }

  /// Marque une notification client comme lue.
  Future<void> markClientNotificationRead(
    String clientPhoneE164,
    String notificationId,
  ) async {
    await _ensureAuth();
    await _firestore
        .collection('clientNotifications')
        .doc(clientPhoneE164)
        .collection('items')
        .doc(notificationId)
        .update({'isRead': true});
  }

  Future<void> markClientNotificationReadForSession({
    required String notificationId,
    required String recipientKey,
  }) async {
    await _ensureAuth();
    if (notificationId.trim().isEmpty || recipientKey.trim().isEmpty) return;
    await _firestore
        .collection('clientNotifications')
        .doc(recipientKey)
        .collection('items')
        .doc(notificationId)
        .update({'isRead': true});
  }

  Future<void> markAllClientNotificationsReadForSession({
    String? clientPhoneE164,
    String? clientId,
  }) async {
    await _ensureAuth();
    final keys = notificationLookupKeysForClient(
      clientPhoneE164: clientPhoneE164,
      clientId: clientId,
    );
    await _batchMarkUnreadNotificationsRead(
      collectionRoot: 'clientNotifications',
      recipientKeys: keys,
    );
  }

  /// Marque toutes les non-lues en **un (ou peu de) batch(es)** Firestore,
  /// pour que l’inbox bascule d’un coup (pas une par une).
  Future<void> _batchMarkUnreadNotificationsRead({
    required String collectionRoot,
    required Iterable<String> recipientKeys,
  }) async {
    if (recipientKeys.isEmpty) return;

    const maxOpsPerBatch = 450;
    WriteBatch? batch;
    var opCount = 0;

    Future<void> flush({bool force = false}) async {
      if (batch == null || opCount == 0) return;
      if (!force && opCount < maxOpsPerBatch) return;
      await batch!.commit();
      batch = null;
      opCount = 0;
    }

    for (final key in recipientKeys) {
      // Récents d’abord : couvre aussi les docs sans champ isRead.
      final snap = await _firestore
          .collection(collectionRoot)
          .doc(key)
          .collection('items')
          .orderBy('createdAt', descending: true)
          .limit(100)
          .get();

      for (final doc in snap.docs) {
        if (doc.data()['isRead'] == true) continue;
        batch ??= _firestore.batch();
        batch!.update(doc.reference, {'isRead': true});
        opCount++;
        await flush();
      }
    }
    await flush(force: true);
  }

  /// Supprime les notifications inbox expirées (TTL) pour la session client.
  Future<int> purgeExpiredClientNotificationsForSession({
    String? clientPhoneE164,
    String? clientId,
  }) async {
    await _ensureAuth();
    final keys = notificationLookupKeysForClient(
      clientPhoneE164: clientPhoneE164,
      clientId: clientId,
    );
    final now = DateTime.now();
    var deleted = 0;
    for (final key in keys) {
      final snap = await _firestore
          .collection('clientNotifications')
          .doc(key)
          .collection('items')
          .orderBy('createdAt', descending: true)
          .limit(80)
          .get();
      for (final doc in snap.docs) {
        final data = doc.data();
        final type = data['type']?.toString() ?? '';
        final createdAt = (data['createdAt'] as Timestamp?)?.toDate();
        final expiresAt = (data['expiresAt'] as Timestamp?)?.toDate() ??
            (createdAt?.add(_notificationTtlForType(type)));
        if (expiresAt != null && !expiresAt.isAfter(now)) {
          await doc.reference.delete();
          deleted++;
        }
      }
    }
    return deleted;
  }

  /// Signaler un objet perdu (avec ou sans course associée).
  /// Les champs optionnels pickupAddress, destinationAddress, rideDate, rideLabel
  /// permettent à l'admin d'avoir la course comme référence pour retrouver l'objet.
  Future<String> createLostItemReport({
    String? bookingId,
    required String clientPhone,
    required String clientName,
    String? driverId,
    String? driverName,
    String? driverPhone,
    required String category,
    required String description,
    required String lastSeen,
    required String contactPreference,
    String? contactValue,
    bool sharePhoneWithDriver = false,
    String? pickupAddress,
    String? destinationAddress,
    DateTime? rideDate,
    String? rideLabel,
  }) async {
    await _ensureAuth();
    final normalizedPhone = clientPhone.replaceAll(RegExp(r'\s'), '');
    final localPhone = normalizedPhone.replaceFirst(RegExp(r'^\+?227'), '');
    final doc = await _firestore.collection('lostItems').add({
      if (bookingId != null && bookingId.isNotEmpty) 'bookingId': bookingId,
      'clientPhone': normalizedPhone,
      if (localPhone.isNotEmpty) 'clientPhoneLocal': localPhone,
      'clientName': clientName,
      if (driverId != null) 'driverId': driverId,
      if (driverName != null) 'driverName': driverName,
      if (driverPhone != null) 'driverPhone': driverPhone,
      'category': category,
      'description': description,
      'lastSeen': lastSeen,
      'contactPreference': contactPreference,
      if (contactValue != null) 'contactValue': contactValue,
      'sharePhoneWithDriver': sharePhoneWithDriver,
      if (pickupAddress != null && pickupAddress.isNotEmpty)
        'pickupAddress': pickupAddress,
      if (destinationAddress != null && destinationAddress.isNotEmpty)
        'destinationAddress': destinationAddress,
      if (rideDate != null) 'rideDate': Timestamp.fromDate(rideDate),
      if (rideLabel != null && rideLabel.isNotEmpty) 'rideLabel': rideLabel,
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  /// Stream des signalements d'objets perdus pour un client.
  /// Retourne un nouveau stream à chaque appel pour éviter "Stream has already been listened to"
  /// lors de la navigation (tab Objets / autres pages).
  Stream<List<Map<String, dynamic>>> watchClientLostItems(
    String clientPhoneE164,
  ) {
    return Stream.fromFuture(_ensureAuth()).asyncExpand((_) {
      final normalizedPhone = clientPhoneE164.replaceAll(RegExp(r'\s'), '');
      final localPhone = normalizedPhone.replaceFirst(RegExp(r'^\+?227'), '');
      final phoneValues = <String>{
        normalizedPhone,
        if (localPhone.isNotEmpty) localPhone,
      }.toList();
      Query<Map<String, dynamic>> query = _firestore.collection('lostItems');
      if (phoneValues.length == 1) {
        query = query.where('clientPhone', isEqualTo: phoneValues.first);
      } else {
        query = query.where('clientPhone', whereIn: phoneValues);
      }
      return query
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs.map<Map<String, dynamic>>((doc) {
              final data = doc.data() as Map<String, dynamic>? ?? {};
              return <String, dynamic>{
                'id': doc.id,
                ...data,
                'createdAt': (data['createdAt'] as Timestamp?)?.toDate(),
              };
            }).toList(),
          );
    });
  }

  /// Créer une demande de recharge par reçu (photo/PDF)
  Future<String> createRechargeReceiptRequest({
    required String clientId,
    required String clientName,
    required String clientPhone,
    required String clientPhoneE164,
    required double amount,
    required String method,
    required String receiptUrl,
    required String receiptFileName,
    required String receiptType,
    String? receiptHash,
  }) async {
    await _ensureAuth();
    final data = <String, dynamic>{
      'clientId': clientId,
      'clientName': clientName,
      'clientPhone': clientPhone,
      'clientPhoneE164': clientPhoneE164,
      'amount': amount,
      'method': method,
      'receiptUrl': receiptUrl,
      'receiptFileName': receiptFileName,
      'receiptType': receiptType,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (receiptHash != null && receiptHash.isNotEmpty) {
      data['receiptHash'] = receiptHash;
    }
    final doc = await _firestore.collection('rechargeRequests').add(data);
    return doc.id;
  }

  /// Vérifie si un hash de reçu a déjà été utilisé (anti-réutilisation).
  Future<bool> isReceiptHashUsed(String receiptHash) async {
    await _ensureAuth();
    final snap = await _firestore
        .collection('usedReceiptHashes')
        .doc(receiptHash)
        .get();
    return snap.exists;
  }

  /// Enregistre un hash de reçu comme utilisé.
  Future<void> markReceiptHashUsed(String receiptHash, String requestId) async {
    await _ensureAuth();
    await _firestore.collection('usedReceiptHashes').doc(receiptHash).set({
      'requestId': requestId,
      'usedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Stream des demandes de recharge par reçu (client).
  Stream<List<Map<String, dynamic>>> watchClientRechargeRequests(
    String clientId,
  ) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('rechargeRequests')
          .where('clientId', isEqualTo: clientId)
          .orderBy('createdAt', descending: true)
          .limit(20)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map(
                  (doc) => {
                    'id': doc.id,
                    ...doc.data(),
                    'createdAt': (doc.data()['createdAt'] as Timestamp?)
                        ?.toDate(),
                    'updatedAt': (doc.data()['updatedAt'] as Timestamp?)
                        ?.toDate(),
                  },
                )
                .toList(),
          );
    })();
  }

  /// Approuver automatiquement une recharge par reçu.
  /// Vérifie que le hash n'a pas déjà été utilisé (sécurité anti-réutilisation).
  Future<bool> autoApproveRechargeReceipt({
    required String requestId,
    required String clientId,
    required double amount,
    required String method,
    String? receiptHash,
  }) async {
    await _ensureAuth();
    final firestore = _firestore;
    try {
      await firestore.runTransaction((tx) async {
        if (receiptHash != null && receiptHash.isNotEmpty) {
          final hashDoc = await tx.get(
            firestore.collection('usedReceiptHashes').doc(receiptHash),
          );
          if (hashDoc.exists) {
            throw StateError('RECEIPT_ALREADY_USED');
          }
        }
        final walletRef = firestore.collection('clientWallets').doc(clientId);
        final walletSnap = await tx.get(walletRef);
        final balance =
            (walletSnap.data()?['balance'] as num?)?.toDouble() ?? 0.0;
        tx.set(walletRef, {
          'balance': balance + amount,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        final walletTxRef = firestore.collection('walletTransactions').doc();
        tx.set(walletTxRef, {
          'clientId': clientId,
          'type': 'credit',
          'amount': amount,
          'description': 'Recharge $method - reçu',
          'source': 'receipt',
          'requestId': requestId,
          'timestamp': FieldValue.serverTimestamp(),
        });

        final clientTxRef = firestore.collection('clientTransactions').doc();
        tx.set(clientTxRef, {
          'clientId': clientId,
          'type': 'recharge',
          'amount': amount,
          'status': 'completed',
          'paymentMethod': method,
          'requestId': requestId,
          'timestamp': FieldValue.serverTimestamp(),
        });

        final txRef = firestore.collection('transactions').doc();
        tx.set(txRef, {
          'clientId': clientId,
          'type': 'recharge',
          'amount': amount,
          'status': 'completed',
          'paymentMethod': method,
          'requestId': requestId,
          'autoValidated': true,
          'source': 'receipt',
          'balanceBefore': balance,
          'balanceAfter': balance + amount,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });

        tx.update(firestore.collection('rechargeRequests').doc(requestId), {
          'status': 'approved',
          'autoApproved': true,
          'approvedBy': 'auto',
          'approvedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (receiptHash != null && receiptHash.isNotEmpty) {
          tx.set(firestore.collection('usedReceiptHashes').doc(receiptHash), {
            'requestId': requestId,
            'usedAt': FieldValue.serverTimestamp(),
          });
        }
      });

      // Notification push au client
      await _notifyClientRechargeApproved(clientId, amount, method, requestId);

      return true;
    } on StateError catch (e) {
      if (e.message == 'RECEIPT_ALREADY_USED') return false;
      rethrow;
    }
  }

  /// Créer une demande de recharge par reçu (chauffeur).
  Future<String> createDriverRechargeReceiptRequest({
    required String driverId,
    required String driverName,
    required String driverPhone,
    required String driverPhoneE164,
    required double amount,
    required String method,
    required String receiptUrl,
    required String receiptFileName,
    required String receiptType,
    String? receiptHash,
  }) async {
    await _ensureAuth();
    final data = <String, dynamic>{
      'driverId': driverId,
      'driverName': driverName,
      'driverPhone': driverPhone,
      'driverPhoneE164': driverPhoneE164,
      'amount': amount,
      'method': method,
      'receiptUrl': receiptUrl,
      'receiptFileName': receiptFileName,
      'receiptType': receiptType,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (receiptHash != null && receiptHash.isNotEmpty) {
      data['receiptHash'] = receiptHash;
    }
    final doc = await _firestore.collection('driverRechargeRequests').add(data);
    return doc.id;
  }

  /// Stream des demandes de recharge par reçu (chauffeur).
  Stream<List<Map<String, dynamic>>> watchDriverRechargeRequests(
    String driverId,
  ) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('driverRechargeRequests')
          .where('driverId', isEqualTo: driverId)
          .orderBy('createdAt', descending: true)
          .limit(20)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map(
                  (doc) => {
                    'id': doc.id,
                    ...doc.data(),
                    'createdAt': (doc.data()['createdAt'] as Timestamp?)
                        ?.toDate(),
                    'updatedAt': (doc.data()['updatedAt'] as Timestamp?)
                        ?.toDate(),
                  },
                )
                .toList(),
          );
    })();
  }

  /// Approuver automatiquement une recharge par reçu (chauffeur).
  /// Vérifie que le hash n'a pas déjà été utilisé (anti-réutilisation), comme pour le client.
  Future<bool> autoApproveDriverRechargeReceipt({
    required String requestId,
    required String driverId,
    required double amount,
    required String method,
    String? receiptHash,
  }) async {
    await _ensureAuth();
    final firestore = _firestore;
    try {
      await firestore.runTransaction((tx) async {
        if (receiptHash != null && receiptHash.isNotEmpty) {
          final hashDoc = await tx.get(
            firestore.collection('usedReceiptHashes').doc(receiptHash),
          );
          if (hashDoc.exists) {
            throw StateError('RECEIPT_ALREADY_USED');
          }
        }
        final creditRef = firestore.collection('driverCredits').doc(driverId);
        final creditSnap = await tx.get(creditRef);
        final balance =
            (creditSnap.data()?['balance'] as num?)?.toDouble() ?? 0.0;
        final newBalance = balance + amount;
        tx.set(creditRef, {
          'driverId': driverId,
          'balance': newBalance,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        final transactionRef = firestore.collection('transactions').doc();
        tx.set(transactionRef, {
          'driverId': driverId,
          'type': 'recharge',
          'amount': amount,
          'status': 'completed',
          'paymentMethod': method,
          'requestId': requestId,
          'autoValidated': true,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
          'balanceBefore': balance,
          'balanceAfter': newBalance,
        });

        tx.update(
          firestore.collection('driverRechargeRequests').doc(requestId),
          {
            'status': 'approved',
            'autoApproved': true,
            'approvedBy': 'auto',
            'approvedAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          },
        );
        if (receiptHash != null && receiptHash.isNotEmpty) {
          tx.set(firestore.collection('usedReceiptHashes').doc(receiptHash), {
            'requestId': requestId,
            'usedAt': FieldValue.serverTimestamp(),
          });
        }
      });

      // Notification push au chauffeur
      await _notifyDriverRechargeApproved(driverId, amount, method, requestId);

      return true;
    } on StateError catch (e) {
      if (e.message == 'RECEIPT_ALREADY_USED') return false;
      rethrow;
    }
  }

  // Clients
  Future<Client?> getClient(String clientId) async {
    await _ensureAuth();
    final identity = AccountIdentityService();
    return identity.findClient(clientId: clientId, phone: clientId);
  }

  Stream<Client?> watchClient(String clientId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('clients')
          .doc(clientId)
          .snapshots()
          .map((doc) => doc.exists ? Client.fromFirestore(doc) : null);
    })();
  }

  /// Génère ou récupère le code de parrainage d'un client.
  Future<String> getOrCreateClientReferralCode(String clientId) async {
    await _ensureAuth();
    final safeId = clientId.trim();
    if (safeId.isEmpty || safeId.length > 128) {
      throw Exception('Identifiant client invalide.');
    }
    final ref = _firestore.collection('clients').doc(safeId);
    final snap = await ref.get();
    String? existing;
    if (snap.exists && snap.data() != null) {
      final data = snap.data()!;
      existing = data['referralCode']?.toString();
      if (existing != null && existing.trim().isNotEmpty) {
        return existing.trim();
      }
    }
    final base = safeId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final suffix = base.length >= 6
        ? base.substring(base.length - 6)
        : base.padLeft(6, '0');
    final code = 'DRE$suffix';
    await ref.set({
      'referralCode': code,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    return code;
  }

  /// Configuration globale du parrainage (referralConfig/global).
  Future<Map<String, dynamic>> getReferralConfig() async {
    await _ensureAuth();
    final doc = await _firestore
        .collection('referralConfig')
        .doc('global')
        .get();
    final data = doc.data() ?? <String, dynamic>{};
    return {
      'enabled': data['enabled'] == true,
      'rewardParrainAmount':
          (data['rewardParrainAmount'] as num?)?.toDouble() ?? 0.0,
      'rewardFilleulAmount':
          (data['rewardFilleulAmount'] as num?)?.toDouble() ?? 0.0,
      'minRidePrice': (data['minRidePrice'] as num?)?.toDouble() ?? 0.0,
      'maxRewardsPerParrain':
          (data['maxRewardsPerParrain'] as num?)?.toInt() ?? 0,
      'maxPendingPerParrain':
          (data['maxPendingPerParrain'] as num?)?.toInt() ?? 200,
    };
  }

  /// Enregistre une tentative d'abus parrainage dans fraudAttempts (anti-fraude).
  Future<void> _logReferralAbuse({
    required String clientId,
    required String referralCodeUsed,
    required String reason,
    String? parentClientId,
  }) async {
    try {
      await _firestore.collection('fraudAttempts').add({
        'type': 'referral_abuse',
        'clientId': clientId,
        'referralCodeUsed': referralCodeUsed.length > 12
            ? '${referralCodeUsed.substring(0, 12)}***'
            : referralCodeUsed,
        'reason': reason,
        if (parentClientId != null) 'parentClientId': parentClientId,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Ne pas faire échouer le flux principal
    }
  }

  /// Associe un client à un parrain via un code (création d'une entrée referrals).
  Future<void> applyReferralCodeForClient({
    required String clientId,
    required String code,
  }) async {
    await _ensureAuth();
    final safeClientId = clientId.trim();
    if (safeClientId.isEmpty || safeClientId.length > 128) {
      throw Exception('Identifiant client invalide.');
    }
    final trimmedCode = code.trim().toUpperCase();
    if (trimmedCode.isEmpty) {
      throw Exception('Code de parrainage vide.');
    }
    if (trimmedCode.length > 32) {
      throw Exception('Code de parrainage trop long.');
    }
    // Format attendu : DRE + alphanumerics (évite injection de caractères bizarres)
    if (!RegExp(r'^DRE[A-Z0-9]{4,20}$').hasMatch(trimmedCode)) {
      throw Exception('Format du code invalide.');
    }

    final config = await getReferralConfig();
    if (config['enabled'] != true) {
      throw Exception(
        'Le programme de parrainage est momentanément désactivé.',
      );
    }

    final clientRef = _firestore.collection('clients').doc(safeClientId);
    final clientSnap = await clientRef.get();
    if (!clientSnap.exists) {
      throw Exception('Client introuvable.');
    }
    final clientData = clientSnap.data() ?? <String, dynamic>{};
    if ((clientData['referredByClientId'] as String?) != null) {
      throw Exception('Un parrain est déjà associé à ce compte.');
    }

    // Retrouver le parrain via son code.
    final parentSnap = await _firestore
        .collection('clients')
        .where('referralCode', isEqualTo: trimmedCode)
        .limit(1)
        .get();
    if (parentSnap.docs.isEmpty) {
      await _logReferralAbuse(
        clientId: safeClientId,
        referralCodeUsed: trimmedCode,
        reason: 'invalid_code',
      );
      throw Exception('Code parrainage invalide.');
    }
    final parentDoc = parentSnap.docs.first;
    final parentData = parentDoc.data() as Map<String, dynamic>? ?? {};
    final parentId =
        (parentData['clientId']?.toString().trim().isNotEmpty ?? false)
        ? parentData['clientId'].toString().trim()
        : parentDoc.id;
    if (parentId == safeClientId) {
      await _logReferralAbuse(
        clientId: safeClientId,
        referralCodeUsed: trimmedCode,
        reason: 'self_referral',
        parentClientId: parentId,
      );
      throw Exception('Vous ne pouvez pas vous parrainer vous‑même.');
    }

    // Plafond anti-fraude : nombre max de filleuls en attente par parrain.
    final maxPending = (config['maxPendingPerParrain'] as int?) ?? 200;
    if (maxPending > 0) {
      final pendingSnap = await _firestore
          .collection('referrals')
          .where('parentClientId', isEqualTo: parentId)
          .where('status', isEqualTo: 'pending')
          .limit(maxPending + 1)
          .get();
      if (pendingSnap.docs.length >= maxPending) {
        await _logReferralAbuse(
          clientId: safeClientId,
          referralCodeUsed: trimmedCode,
          reason: 'max_pending_exceeded',
          parentClientId: parentId,
        );
        throw Exception(
          'Ce parrain a atteint la limite de parrainages en attente.',
        );
      }
    }

    // Vérifier qu'il n'existe pas déjà une entrée de parrainage pour ce client.
    final existingReferrals = await _firestore
        .collection('referrals')
        .where('childClientId', isEqualTo: safeClientId)
        .limit(1)
        .get();
    if (existingReferrals.docs.isNotEmpty) {
      await _logReferralAbuse(
        clientId: safeClientId,
        referralCodeUsed: trimmedCode,
        reason: 'already_referred',
      );
      throw Exception('Un parrainage est déjà enregistré pour ce client.');
    }

    await _firestore.runTransaction((tx) async {
      tx.set(clientRef, {
        'referredByClientId': parentId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      final referralRef = _firestore.collection('referrals').doc();
      tx.set(referralRef, {
        'parentClientId': parentId,
        'childClientId': safeClientId,
        'referralCodeUsed': trimmedCode,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.set(_firestore.collection('clients').doc(parentId), {
        'referralInvites': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  static const _activeClientStatuses = ['pending', 'accepted', 'in_progress'];

  void _addActiveBookingCandidate(
    List<Booking> candidates,
    Set<String> seenIds,
    Booking booking,
  ) {
    final id = booking.bookingId;
    if (id == null || id.isEmpty || seenIds.contains(id)) return;
    seenIds.add(id);
    candidates.add(booking);
  }

  Future<List<Booking>> _fetchActiveBookingsByField(
    String field,
    String value,
  ) async {
    final snapshot = await _firestore
        .collection('bookings')
        .where(field, isEqualTo: value)
        .where('status', whereIn: _activeClientStatuses)
        .limit(20)
        .get();
    final bookings = <Booking>[];
    for (final doc in snapshot.docs) {
      try {
        bookings.add(Booking.fromFirestore(doc));
      } catch (e, st) {
        debugPrint('Booking actif ignoré (${doc.id}): $e\n$st');
      }
    }
    return bookings;
  }

  /// Courses actives payées pour un proche (payeur = [payerPhoneE164]).
  Future<List<Booking>> findActivePayerBookings(String payerPhoneE164) async {
    await _ensureAuth();
    if (payerPhoneE164.isEmpty) return const [];
    return _fetchActiveBookingsByField('payerPhone', payerPhoneE164);
  }

  Future<Booking?> getActiveClientBooking(String clientId) async {
    await _ensureAuth();
    final bookings = await _fetchActiveBookingsByField('clientId', clientId);
    if (bookings.isEmpty) return null;
    return BookingRouteGuard.pickMostRecentActive(bookings);
  }

  /// Course active client (téléphone, identifiant, ou payeur « pour un proche »).
  Future<Booking?> findActiveClientBooking({
    String? clientPhoneE164,
    String? clientId,
  }) async {
    await _ensureAuth();
    final candidates = <Booking>[];
    final seenIds = <String>{};

    if (clientId != null && clientId.isNotEmpty) {
      for (final b in await _fetchActiveBookingsByField('clientId', clientId)) {
        _addActiveBookingCandidate(candidates, seenIds, b);
      }
    }

    if (clientPhoneE164 != null && clientPhoneE164.isNotEmpty) {
      for (final b in await _fetchActiveBookingsByField(
        'clientPhone',
        clientPhoneE164,
      )) {
        if (b.isPaidForSomeoneElse != true) {
          _addActiveBookingCandidate(candidates, seenIds, b);
        }
      }
      for (final b in await findActivePayerBookings(clientPhoneE164)) {
        _addActiveBookingCandidate(candidates, seenIds, b);
      }
    }

    return BookingRouteGuard.pickMostRecentActive(candidates);
  }

  /// Flux guard client : courses par clientId + payeur « pour un proche ».
  Stream<List<Booking>> watchClientActiveBookingsGuard({
    required String? clientId,
    required String? clientPhoneE164,
  }) {
    return (() async* {
      await _ensureAuth();
      final controller = StreamController<List<Booking>>.broadcast();
      var latestByClientId = <Booking>[];
      var latestByPhone = <Booking>[];
      var latestPayer = <Booking>[];

      void emitMerged() {
        final merged = <Booking>[];
        final ids = <String>{};
        for (final list in [latestByClientId, latestByPhone, latestPayer]) {
          for (final b in list) {
            _addActiveBookingCandidate(merged, ids, b);
          }
        }
        if (!controller.isClosed) controller.add(merged);
      }

      StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subClient;
      StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subPhone;
      StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subPayer;

      if (clientId != null && clientId.isNotEmpty) {
        subClient = _firestore
            .collection('bookings')
            .where('clientId', isEqualTo: clientId)
            .where('status', whereIn: _activeClientStatuses)
            .limit(20)
            .snapshots()
            .listen((snap) {
              latestByClientId = snap.docs.map(Booking.fromFirestore).toList();
              emitMerged();
            });
      }

      if (clientPhoneE164 != null && clientPhoneE164.isNotEmpty) {
        subPhone = _firestore
            .collection('bookings')
            .where('clientPhone', isEqualTo: clientPhoneE164)
            .where('status', whereIn: _activeClientStatuses)
            .limit(20)
            .snapshots()
            .listen((snap) {
              latestByPhone = snap.docs
                  .map(Booking.fromFirestore)
                  .where((b) => b.isPaidForSomeoneElse != true)
                  .toList();
              emitMerged();
            });
        subPayer = _firestore
            .collection('bookings')
            .where('payerPhone', isEqualTo: clientPhoneE164)
            .where('status', whereIn: _activeClientStatuses)
            .limit(20)
            .snapshots()
            .listen((snap) {
              latestPayer = snap.docs.map(Booking.fromFirestore).toList();
              emitMerged();
            });
      }

      controller.onCancel = () async {
        await subClient?.cancel();
        await subPhone?.cancel();
        await subPayer?.cancel();
      };

      emitMerged();
      yield* controller.stream;
    })();
  }

  /// Course active chauffeur (acceptée ou en cours).
  Future<Booking?> findActiveDriverBooking(String driverId) async {
    await _ensureAuth();
    final snapshot = await _firestore
        .collection('bookings')
        .where('driverId', isEqualTo: driverId)
        .where('status', whereIn: ['accepted', 'in_progress'])
        .limit(20)
        .get();
    if (snapshot.docs.isEmpty) return null;
    final bookings = snapshot.docs.map(Booking.fromFirestore).toList();
    return BookingRouteGuard.pickMostRecentActive(bookings);
  }

  // Bus Bookings
  Future<String> createBusBooking(Map<String, dynamic> bookingData) async {
    await _ensureAuth();
    final docRef = await _firestore.collection('busBookings').add({
      ...bookingData,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return docRef.id;
  }

  /// Réservations bus du client (pour stats et liste côté client).
  /// Utilise le champ [clientPhone] renseigné à la création depuis l'app.
  Stream<List<Map<String, dynamic>>> watchClientBusBookings(
    String clientPhoneE164,
  ) {
    return _firestore
        .collection('busBookings')
        .where('clientPhone', isEqualTo: clientPhoneE164)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map(
          (snap) => snap.docs.map((d) => {'id': d.id, ...d.data()}).toList(),
        );
  }

  /// Toutes les réservations bus (admin) — liste limitée pour tableau de bord.
  Stream<List<Map<String, dynamic>>> watchAllBusBookings({int limit = 300}) {
    return _firestore
        .collection('busBookings')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs.map((d) => {'id': d.id, ...d.data()}).toList(),
        );
  }

  /// Statistiques agrégées des réservations bus (admin).
  Future<Map<String, dynamic>> getBusBookingStats() async {
    await _ensureAuth();
    final snap = await _firestore
        .collection('busBookings')
        .orderBy('createdAt', descending: true)
        .limit(2000)
        .get();
    int total = 0;
    final byStatus = <String, int>{};
    final byCompanyId = <String, int>{};
    for (final doc in snap.docs) {
      total++;
      final d = doc.data();
      final status = d['status']?.toString() ?? 'pending';
      byStatus[status] = (byStatus[status] ?? 0) + 1;
      final companyId = d['companyId']?.toString() ?? '';
      if (companyId.isNotEmpty) {
        byCompanyId[companyId] = (byCompanyId[companyId] ?? 0) + 1;
      }
    }
    return {'total': total, 'byStatus': byStatus, 'byCompanyId': byCompanyId};
  }

  // Food Orders (Dreba Eats)
  Future<String> createFoodOrder(Map<String, dynamic> data) async {
    await _ensureAuth();
    final docRef = await _firestore.collection('foodOrders').add({
      ...data,
      'createdAt': FieldValue.serverTimestamp(),
      'status': data['status'] ?? 'created',
    });
    return docRef.id;
  }

  // Transactions
  Future<String> createTransaction(models.Transaction transaction) async {
    await _ensureAuth();
    final docRef = await _firestore
        .collection('transactions')
        .add(transaction.toFirestore());
    return docRef.id;
  }

  /// Dernières transactions du chauffeur (flux d'argent). Limité à 150 pour perf et stabilité.
  Stream<List<models.Transaction>> watchDriverTransactions(String driverId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('transactions')
          .where('driverId', isEqualTo: driverId)
          .orderBy('timestamp', descending: true)
          .limit(150)
          .snapshots()
          .map((snapshot) {
            final list = <models.Transaction>[];
            for (final doc in snapshot.docs) {
              try {
                list.add(models.Transaction.fromFirestore(doc));
              } catch (e) {
                debugPrint('watchDriverTransactions: skip doc ${doc.id} — $e');
              }
            }
            return list;
          });
    })();
  }

  /// Dernières transactions portefeuille client (tous les IDs session connus).
  Stream<List<WalletTransaction>> watchClientWalletTransactionsForSession({
    String? clientId,
    String? phoneE164,
  }) {
    final ids = WalletService.clientWalletLookupIds(
      clientId: clientId,
      phoneE164: phoneE164,
    ).where((id) => id.isNotEmpty).toList();
    if (ids.isEmpty) {
      return Stream.value(const []);
    }
    if (ids.length == 1) {
      return watchClientWalletTransactions(ids.first);
    }
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('walletTransactions')
          .where('clientId', whereIn: ids.take(10).toList())
          .orderBy('timestamp', descending: true)
          .limit(150)
          .snapshots()
          .map((snapshot) {
            final list = <WalletTransaction>[];
            for (final doc in snapshot.docs) {
              try {
                list.add(WalletTransaction.fromFirestore(doc));
              } catch (e) {
                debugPrint(
                  'watchClientWalletTransactionsForSession: skip ${doc.id} — $e',
                );
              }
            }
            return list;
          });
    })();
  }

  /// Dernières transactions portefeuille client (flux monétaire). Limité à 150 pour perf.
  Stream<List<WalletTransaction>> watchClientWalletTransactions(
    String clientId,
  ) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('walletTransactions')
          .where('clientId', isEqualTo: clientId)
          .orderBy('timestamp', descending: true)
          .limit(150)
          .snapshots()
          .map((snapshot) {
            final list = <WalletTransaction>[];
            for (final doc in snapshot.docs) {
              try {
                list.add(WalletTransaction.fromFirestore(doc));
              } catch (e) {
                debugPrint(
                  'watchClientWalletTransactions: skip doc ${doc.id} — $e',
                );
              }
            }
            return list;
          });
    })();
  }

  // Driver Credits
  Future<double> getDriverCredits(String driverId) async {
    await _ensureAuth();
    final doc = await _firestore
        .collection('driverCredits')
        .doc(driverId)
        .get();
    if (!doc.exists) return 0.0;
    final data = doc.data();
    return (data?['balance'] as num?)?.toDouble() ?? 0.0;
  }

  Stream<double> watchDriverCredits(String driverId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('driverCredits')
          .doc(driverId)
          .snapshots()
          .map((doc) {
            if (!doc.exists) return 0.0;
            final data = doc.data();
            return (data?['balance'] as num?)?.toDouble() ?? 0.0;
          });
    })();
  }

  /// Crédit rechargé (distinct des gains de courses) — non retirable.
  Stream<double> watchDriverRechargeCredit(String driverId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('driverCredits')
          .doc(driverId)
          .snapshots()
          .map((doc) {
            if (!doc.exists) return 0.0;
            final data = doc.data();
            return (data?['rechargeCredit'] as num?)?.toDouble() ?? 0.0;
          });
    })();
  }

  /// Gains retirable du chauffeur (uniquement paiements par portefeuille/credit client).
  Stream<double> watchDriverWithdrawableEarnings(String driverId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('driverCredits')
          .doc(driverId)
          .snapshots()
          .map((doc) {
            if (!doc.exists) return 0.0;
            final data = doc.data();
            return (data?['withdrawableEarnings'] as num?)?.toDouble() ?? 0.0;
          });
    })();
  }

  /// Retrait autorisé uniquement sur les gains éligibles (paiements via crédit client).
  /// Hold immédiat sur `withdrawableEarnings` (anti double retrait) ; l'admin finalise.
  /// [withdrawalMethod] : 'nita', 'amana', 'whatsapp' ou null.
  Future<bool> withdrawDriverEligibleEarnings({
    required String driverId,
    required double amount,
    String? description,
    String? withdrawalMethod,
  }) async {
    await _ensureAuth();
    try {
      final ref = _firestore.collection('driverCredits').doc(driverId);
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data() ?? {};
        final balance = (data['balance'] as num?)?.toDouble() ?? 0.0;
        final withdrawableEarnings =
            (data['withdrawableEarnings'] as num?)?.toDouble() ?? 0.0;
        if (amount <= 0 || amount > withdrawableEarnings + 0.001) {
          throw StateError('INSUFFICIENT_CREDIT');
        }
        final newWithdrawable = withdrawableEarnings - amount;
        final withdrawalRef = _firestore.collection('driverWithdrawals').doc();
        final transactionRef = _firestore.collection('transactions').doc();

        tx.set(ref, {
          'driverId': driverId,
          'withdrawableEarnings': newWithdrawable,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        tx.set(withdrawalRef, {
          'driverId': driverId,
          'amount': amount,
          'eligibleEarningsRequested': amount,
          'eligibleEarningsDeducted': amount,
          'rechargeCreditDeducted': 0.0, // compat historique admin
          'type': 'earnings_credit_only',
          'withdrawalScope': 'wallet_earnings_only',
          'description': description ?? 'Retrait gains éligibles',
          'withdrawalMethod': withdrawalMethod,
          'status': 'pending',
          'walletHoldApplied': true,
          'transactionId': transactionRef.id,
          'timestamp': FieldValue.serverTimestamp(),
        });
        tx.set(transactionRef, {
          'driverId': driverId,
          'type': 'withdrawal',
          'amount': amount,
          'status': 'pending',
          'paymentMethod': withdrawalMethod ?? 'manual',
          'description':
              description ??
              'Demande de retrait en attente d\'approbation admin',
          'withdrawalMethod': withdrawalMethod,
          'withdrawalScope': 'wallet_earnings_only',
          'withdrawalId': withdrawalRef.id,
          'balanceBefore': balance,
          'balanceAfter': balance,
          'withdrawableBefore': withdrawableEarnings,
          'withdrawableAfter': newWithdrawable,
          'createdAt': FieldValue.serverTimestamp(),
          'timestamp': FieldValue.serverTimestamp(),
        });
      });
      return true;
    } catch (e) {
      debugPrint('Erreur retrait gains éligibles chauffeur: $e');
      return false;
    }
  }

  /// Alias de compatibilité (ancien nom).
  Future<bool> withdrawDriverRechargeCredit({
    required String driverId,
    required double amount,
    String? description,
    String? withdrawalMethod,
  }) {
    return withdrawDriverEligibleEarnings(
      driverId: driverId,
      amount: amount,
      description: description,
      withdrawalMethod: withdrawalMethod,
    );
  }

  /// Annule un retrait : uniquement si statut 'pending'. Jamais si déjà approuvé/complété.
  /// Restaure les gains retirables (hold). Ne touche pas au solde opérationnel
  /// pour les retraits `wallet_earnings_only`.
  Future<bool> cancelDriverWithdrawal({
    required String driverId,
    required String withdrawalId,
  }) async {
    await _ensureAuth();
    try {
      final withdrawalRef = _firestore
          .collection('driverWithdrawals')
          .doc(withdrawalId);
      final creditRef = _firestore.collection('driverCredits').doc(driverId);
      await _firestore.runTransaction((tx) async {
        final withdrawalSnap = await tx.get(withdrawalRef);
        if (!withdrawalSnap.exists) throw StateError('WITHDRAWAL_NOT_FOUND');
        final w = withdrawalSnap.data()!;
        final status = w['status'] as String? ?? 'pending';
        if (status != 'pending') {
          throw StateError('WITHDRAWAL_NOT_PENDING');
        }
        if (w['walletSettled'] == true || w['walletRestored'] == true) {
          throw StateError('WITHDRAWAL_ALREADY_SETTLED');
        }
        final legacyRechargeDeducted = (w['rechargeCreditDeducted'] as num?)
            ?.toDouble();
        final eligibleEarningsDeducted =
            (w['eligibleEarningsDeducted'] as num?)?.toDouble() ??
            legacyRechargeDeducted ??
            0.0;
        final withdrawalScope = (w['withdrawalScope'] as String?) ?? '';
        final withdrawalType = (w['type'] as String?) ?? '';
        final isLegacyRechargeWithdrawal =
            withdrawalScope != 'wallet_earnings_only' &&
            withdrawalType == 'credit_only' &&
            legacyRechargeDeducted != null &&
            legacyRechargeDeducted > 0;
        final legacyRechargeAmount = isLegacyRechargeWithdrawal
            ? legacyRechargeDeducted
            : 0.0;
        if ((w['driverId'] as String?) != driverId) {
          throw StateError('UNAUTHORIZED');
        }
        final creditSnap = await tx.get(creditRef);
        final data = creditSnap.data() ?? {};
        final balance = (data['balance'] as num?)?.toDouble() ?? 0.0;
        final rechargeCredit =
            (data['rechargeCredit'] as num?)?.toDouble() ?? 0.0;
        final withdrawableEarnings =
            (data['withdrawableEarnings'] as num?)?.toDouble() ?? 0.0;

        tx.update(withdrawalRef, {
          'status': 'cancelled',
          'cancelledAt': FieldValue.serverTimestamp(),
          'walletRestored': true,
          'walletSettled': true,
        });

        if (isLegacyRechargeWithdrawal) {
          tx.set(creditRef, {
            'driverId': driverId,
            'balance': balance + legacyRechargeAmount,
            'rechargeCredit': rechargeCredit + legacyRechargeAmount,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } else if (eligibleEarningsDeducted > 0) {
          // Retrait gains : restaure uniquement withdrawable (pas le solde ops).
          tx.set(creditRef, {
            'driverId': driverId,
            'withdrawableEarnings':
                withdrawableEarnings + eligibleEarningsDeducted,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }

        final linkedTxId = w['transactionId'] as String?;
        if (linkedTxId != null && linkedTxId.isNotEmpty) {
          tx.set(
            _firestore.collection('transactions').doc(linkedTxId),
            {
              'status': 'cancelled',
              'cancelledAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
        }
      });
      return true;
    } catch (e) {
      debugPrint('Erreur annulation retrait: $e');
      return false;
    }
  }

  /// Résout l'id de retrait depuis une transaction, puis annule si pending.
  Future<bool> cancelDriverWithdrawalForTransaction({
    required String driverId,
    required String transactionId,
    String? withdrawalId,
  }) async {
    await _ensureAuth();
    var resolvedId = withdrawalId?.trim() ?? '';
    if (resolvedId.isEmpty) {
      try {
        final byField = await _firestore
            .collection('driverWithdrawals')
            .where('driverId', isEqualTo: driverId)
            .where('transactionId', isEqualTo: transactionId)
            .limit(1)
            .get();
        if (byField.docs.isNotEmpty) {
          resolvedId = byField.docs.first.id;
        }
      } catch (e) {
        debugPrint('cancelDriverWithdrawalForTransaction lookup: $e');
      }
    }
    if (resolvedId.isEmpty) return false;
    return cancelDriverWithdrawal(
      driverId: driverId,
      withdrawalId: resolvedId,
    );
  }

  /// Stream des retraits de crédit d'un chauffeur.
  Stream<List<Map<String, dynamic>>> watchDriverWithdrawals(String driverId) {
    return Stream.fromFuture(_ensureAuth()).asyncExpand((_) {
      return _firestore
          .collection('driverWithdrawals')
          .where('driverId', isEqualTo: driverId)
          .orderBy('timestamp', descending: true)
          .limit(50)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs.map((doc) {
              final data = doc.data();
              return <String, dynamic>{
                'id': doc.id,
                ...data,
                'timestamp': (data['timestamp'] as Timestamp?)?.toDate(),
              };
            }).toList(),
          );
    });
  }

  /// Stream des factures de courses d'un chauffeur (encaissements).
  Stream<List<RideInvoice>> watchDriverRideInvoices(String driverId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('rideInvoices')
          .where('driverId', isEqualTo: driverId)
          .orderBy('completedAt', descending: true)
          .limit(100)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map((doc) => RideInvoice.fromFirestore(doc))
                .toList(),
          );
    })();
  }

  /// Stream des factures de courses d'un client.
  Stream<List<RideInvoice>> watchClientRideInvoices(String clientId) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('rideInvoices')
          .where('clientId', isEqualTo: clientId)
          .orderBy('completedAt', descending: true)
          .limit(100)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map((doc) => RideInvoice.fromFirestore(doc))
                .toList(),
          );
    })();
  }

  /// Récupère une facture par son ID
  Future<RideInvoice?> getRideInvoice(String invoiceId) async {
    try {
      await _ensureAuth();
      final doc = await _firestore
          .collection('rideInvoices')
          .doc(invoiceId)
          .get();
      if (!doc.exists) return null;
      return RideInvoice.fromFirestore(doc);
    } catch (e) {
      debugPrint('Erreur récupération facture: $e');
      return null;
    }
  }

  /// Récupère une facture par bookingId
  Future<RideInvoice?> getRideInvoiceByBookingId(String bookingId) async {
    try {
      await _ensureAuth();
      final snap = await _firestore
          .collection('rideInvoices')
          .where('bookingId', isEqualTo: bookingId)
          .limit(1)
          .get();
      if (snap.docs.isEmpty) return null;
      return RideInvoice.fromFirestore(snap.docs.first);
    } catch (e) {
      debugPrint('Erreur récupération facture par bookingId: $e');
      return null;
    }
  }

  // Admin section
  Stream<List<Driver>> watchAllDrivers() {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('drivers')
          .orderBy('createdAt', descending: true)
          .snapshots()
          .map(
            (snapshot) =>
                snapshot.docs.map((doc) => Driver.fromFirestore(doc)).toList(),
          );
    })();
  }

  Stream<List<Client>> watchAllClients() {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('clients')
          .orderBy('createdAt', descending: true)
          .snapshots()
          .map(
            (snapshot) =>
                snapshot.docs.map((doc) => Client.fromFirestore(doc)).toList(),
          );
    })();
  }

  Stream<List<Booking>> watchAllBookings() {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('bookings')
          .orderBy('createdAt', descending: true)
          .snapshots()
          .map(
            (snapshot) =>
                snapshot.docs.map((doc) => Booking.fromFirestore(doc)).toList(),
          );
    })();
  }

  Stream<List<Booking>> watchBookingsByStatus(String status) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('bookings')
          .where('status', isEqualTo: status)
          .orderBy('createdAt', descending: true)
          .snapshots()
          .map(
            (snapshot) =>
                snapshot.docs.map((doc) => Booking.fromFirestore(doc)).toList(),
          );
    })();
  }

  /// Met à jour un chauffeur. Utilise set(merge) pour éviter l'erreur "document not found"
  /// si le document n'existe pas encore.
  Future<void> updateDriver(String driverId, Map<String, dynamic> data) async {
    await _ensureAuth();
    await _firestore.collection('drivers').doc(driverId).set({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteDriver(String driverId) async {
    await _ensureAuth();
    await _firestore.collection('drivers').doc(driverId).delete();
  }

  /// Met à jour un client. Utilise set(merge) pour éviter l'erreur "document not found"
  /// si le document n'existe pas encore (ex: synchronisation retardée).
  Future<void> updateClient(String clientId, Map<String, dynamic> data) async {
    await _ensureAuth();
    await _firestore.collection('clients').doc(clientId).set({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteClient(String clientId) async {
    await _ensureAuth();
    await _firestore.collection('clients').doc(clientId).delete();
  }

  Future<void> approveDriverApplication(String driverId) async {
    await updateDriver(driverId, {
      'status': 'approved',
      'approvedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> rejectDriverApplication(String driverId) async {
    await updateDriver(driverId, {
      'status': 'rejected',
      'rejectedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> toggleDriverBlock(String driverId, bool isBlocked) async {
    if (isBlocked) {
      await updateDriver(driverId, {
        'isBlocked': true,
        'isOnline': false,
        'blockedAt': FieldValue.serverTimestamp(),
        'blockReason': 'admin',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await updateDriver(driverId, {
        'isBlocked': false,
        'unblockedAt': FieldValue.serverTimestamp(),
        'blockReason': FieldValue.delete(),
        'blockMessage': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  /// Signalement client → chauffeur (blocage auto après 5 signalements).
  Future<void> reportDriver({
    required String driverId,
    required String clientId,
    required String bookingId,
    required String reason,
    String? comment,
  }) async {
    await _ensureAuth();
    final guard = DriverAccountGuardService();
    await guard.reportDriver(
      driverId: driverId,
      clientId: clientId,
      bookingId: bookingId,
      reason: reason,
      comment: comment,
    );
  }

  /// Enregistre une évaluation de course (client → chauffeur)
  Future<void> saveRideRating({
    required String bookingId,
    required String driverId,
    required String clientId,
    required String clientPhone,
    required int stars,
    String? comment,
  }) async {
    await _ensureAuth();
    await _firestore.collection('rideRatings').add({
      'bookingId': bookingId,
      'driverId': driverId,
      'clientId': clientId,
      'clientPhone': clientPhone,
      'stars': stars,
      if (comment != null && comment.isNotEmpty) 'comment': comment,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Envoie un message au support et met à jour le fil (métadonnées + notif admin).
  Future<void> sendSupportMessage({
    required String userId,
    required String userRole,
    required String text,
    String? userName,
    String? userPhone,
    String? clientId,
    String? driverId,
  }) async {
    await _ensureAuth();
    final cleanText = text.trim();
    if (cleanText.isEmpty || userId.trim().isEmpty) return;

    final threadRef = _firestore.collection('supportThreads').doc(userId);
    final messageRef = threadRef.collection('messages').doc();
    final excerpt = cleanText.length > 160
        ? '${cleanText.substring(0, 157)}...'
        : cleanText;
    final resolvedName = (userName ?? '').trim();
    final resolvedPhone = (userPhone ?? '').trim();
    final resolvedClientId = (clientId ?? '').trim();
    final resolvedDriverId = (driverId ?? '').trim();

    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(threadRef);
      tx.set(messageRef, {
        'text': cleanText,
        'isFromUser': true,
        'senderRole': 'user',
        'userRole': userRole,
        if (resolvedName.isNotEmpty) 'senderName': resolvedName,
        'createdAt': FieldValue.serverTimestamp(),
      });
      final data = <String, dynamic>{
        'userId': userId,
        'userRole': userRole,
        if (resolvedName.isNotEmpty) 'userName': resolvedName,
        if (resolvedPhone.isNotEmpty) 'userPhone': resolvedPhone,
        if (resolvedClientId.isNotEmpty) 'clientId': resolvedClientId,
        if (resolvedDriverId.isNotEmpty) 'driverId': resolvedDriverId,
        'status': 'open',
        'lastMessage': excerpt,
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderRole': 'user',
        'unreadAdmin': FieldValue.increment(1),
        'unreadUser': 0,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (!snap.exists) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }
      tx.set(threadRef, data, SetOptions(merge: true));
    });

    try {
      await _firestore.collection('adminNotifications').add({
        'type': 'support_chat',
        'priority': 'high',
        'title': userRole == 'driver'
            ? 'Message support chauffeur'
            : 'Message support client',
        'message': resolvedName.isNotEmpty ? '$resolvedName: $excerpt' : excerpt,
        'threadId': userId,
        'userId': userId,
        'userRole': userRole,
        if (resolvedName.isNotEmpty) 'userName': resolvedName,
        if (resolvedPhone.isNotEmpty) 'userPhone': resolvedPhone,
        if (resolvedClientId.isNotEmpty) 'clientId': resolvedClientId,
        if (resolvedDriverId.isNotEmpty) 'driverId': resolvedDriverId,
        'isRead': false,
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('⚠️ sendSupportMessage adminNotifications: $e');
    }
  }

  /// Marque le fil comme lu côté utilisateur (réponses admin déjà vues).
  Future<void> markSupportThreadReadByUser(String userId) async {
    await _ensureAuth();
    if (userId.trim().isEmpty) return;
    final ref = _firestore.collection('supportThreads').doc(userId);
    final snap = await ref.get();
    if (!snap.exists) return;
    await ref.set({
      'unreadUser': 0,
      'userLastReadAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Stream du document fil (statut, non-lus, dernier message).
  Stream<Map<String, dynamic>?> watchSupportThread(String userId) {
    return Stream.fromFuture(_ensureAuth()).asyncExpand((_) {
      return _firestore
          .collection('supportThreads')
          .doc(userId)
          .snapshots()
          .map((snap) {
            if (!snap.exists) return null;
            final data = snap.data() ?? <String, dynamic>{};
            return {
              'id': snap.id,
              ...data,
              'lastMessageAt': (data['lastMessageAt'] as Timestamp?)?.toDate(),
              'createdAt': (data['createdAt'] as Timestamp?)?.toDate(),
              'updatedAt': (data['updatedAt'] as Timestamp?)?.toDate(),
            };
          });
    });
  }

  /// Stream des messages du support pour un utilisateur
  Stream<List<Map<String, dynamic>>> watchSupportMessages(String userId) {
    return Stream.fromFuture(_ensureAuth()).asyncExpand((_) {
      return _firestore
          .collection('supportThreads')
          .doc(userId)
          .collection('messages')
          .orderBy('createdAt', descending: false)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs.map<Map<String, dynamic>>((doc) {
              final data = doc.data();
              return {
                'id': doc.id,
                ...data,
                'createdAt': (data['createdAt'] as Timestamp?)?.toDate(),
              };
            }).toList(),
          );
    });
  }

  /// Envoie un message de chat lié à une course (client ↔ chauffeur).
  Future<void> sendRideChatMessage({
    required String bookingId,
    required String senderRole,
    required String senderId,
    required String senderName,
    String? senderPhone,
    required String text,
  }) async {
    await _ensureAuth();
    final cleanText = text.trim();
    if (cleanText.isEmpty) return;
    await _firestore
        .collection('bookings')
        .doc(bookingId)
        .collection('chatMessages')
        .add({
          'text': cleanText,
          'senderRole': senderRole,
          'senderId': senderId,
          'senderName': senderName,
          if (senderPhone != null && senderPhone.trim().isNotEmpty)
            'senderPhone': senderPhone.trim(),
          'createdAt': FieldValue.serverTimestamp(),
        });

    await _firestore.collection('bookings').doc(bookingId).set({
      'lastChatMessage': cleanText,
      'lastChatSenderRole': senderRole,
      'lastChatAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Notification applicative vers l'autre partie de la course.
    try {
      final bookingDoc = await _firestore
          .collection('bookings')
          .doc(bookingId)
          .get();
      final bookingData = bookingDoc.data() ?? const <String, dynamic>{};
      final driverId = (bookingData['driverId'] as String?)?.trim();
      final clientPhone = (bookingData['clientPhone'] as String?)?.trim();
      final clientId = (bookingData['clientId'] as String?)?.trim();
      final excerpt = cleanText.length > 120
          ? '${cleanText.substring(0, 117)}...'
          : cleanText;

      if (senderRole == 'client') {
        if (driverId != null && driverId.isNotEmpty) {
          await addDriverNotification(
            driverId: driverId,
            title: 'Nouveau message client',
            message: '$senderName: $excerpt',
            bookingId: bookingId,
            type: 'ride_chat',
            urgency: 'normal',
            screen: 'driver_active_ride',
          );
        }
      } else if (senderRole == 'driver') {
        final primaryRecipient = (clientPhone != null && clientPhone.isNotEmpty)
            ? clientPhone.replaceAll(RegExp(r'\s'), '')
            : (clientId ?? '');
        if (primaryRecipient.isNotEmpty) {
          await addClientNotification(
            clientPhoneE164: primaryRecipient,
            clientId: clientId,
            title: 'Nouveau message chauffeur',
            message: '$senderName: $excerpt',
            bookingId: bookingId,
            type: 'ride_chat',
            urgency: 'normal',
            screen: 'client_active_ride',
          );
        }
      }
    } catch (e) {
      debugPrint('⚠️ sendRideChatMessage notification erreur: $e');
    }
  }

  /// Stream des messages de chat d'une course (ordre chronologique).
  Stream<List<Map<String, dynamic>>> watchRideChatMessages(String bookingId) {
    return Stream.fromFuture(_ensureAuth()).asyncExpand((_) {
      return _firestore
          .collection('bookings')
          .doc(bookingId)
          .collection('chatMessages')
          .orderBy('createdAt', descending: false)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs.map<Map<String, dynamic>>((doc) {
              final data = doc.data();
              return {
                'id': doc.id,
                ...data,
                'createdAt': (data['createdAt'] as Timestamp?)?.toDate(),
              };
            }).toList(),
          );
    });
  }

  /// Vérifie si une course a déjà été évaluée
  Future<bool> hasRideRating(String bookingId) async {
    await _ensureAuth();
    final snap = await _firestore
        .collection('rideRatings')
        .where('bookingId', isEqualTo: bookingId)
        .limit(1)
        .get();
    return snap.docs.isNotEmpty;
  }

  Future<void> sendContactMessage({
    required String name,
    required String firstName,
    required String subject,
    required String message,
    String? email,
    String? phone,
  }) async {
    await _ensureAuth();
    await _firestore.collection('contactMessages').add({
      'name': name,
      'firstName': firstName,
      'subject': subject,
      'message': message,
      'email': email,
      'phone': phone,
      'status': 'new',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // Fraud & Security
  Stream<List<Map<String, dynamic>>> watchFraudAttempts({int limit = 100}) {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('fraudAttempts')
          .orderBy('timestamp', descending: true)
          .limit(limit)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map((doc) => {'id': doc.id, ...doc.data()})
                .toList(),
          );
    })();
  }

  Stream<List<Map<String, dynamic>>> watchBlacklist() {
    return (() async* {
      await _ensureAuth();
      yield* _firestore
          .collection('securityBlacklist')
          .where('active', isEqualTo: true)
          .orderBy('addedAt', descending: true)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map((doc) => {'id': doc.id, ...doc.data()})
                .toList(),
          );
    })();
  }

  /// Inscription chauffeur (dossier en attente d'approbation admin).
  /// Pas d'authentification requise : les règles Firestore autorisent la création sans auth.
  Future<String> registerDriver({
    required String firstName,
    required String lastName,
    required String phone,
    required String license,
    required String plate,
    required String serviceType,
    required String vehicleBrand,
    required String pinHash,
    required bool locationSharingAccepted,
    required String profilePhotoUrl,
    required String vehiclePhotoUrl,
    required String licensePhotoUrl,
    required String identityCardPhotoUrl,
    String? email,
    String? vehicleColor,
    Map<String, dynamic>? photoAnalysisReport,
    bool smsOtpVerified = false,
    String? firebaseUid,
  }) async {
    final verifier = DriverRegistrationVerificationService(
      firestore: _firestore,
    );
    final normalizedPhone = verifier.normalizePhone(phone);
    final normalizedLicense = verifier.normalizeLicense(license);
    final normalizedPlate = verifier.normalizePlate(plate);

    void requirePhoto(String label, String? url) {
      if (url == null || url.trim().isEmpty) {
        throw Exception('$label obligatoire pour l\'inscription chauffeur.');
      }
    }

    requirePhoto('Photo du chauffeur', profilePhotoUrl);
    requirePhoto('Photo du véhicule', vehiclePhotoUrl);
    requirePhoto('Photo du permis', licensePhotoUrl);
    requirePhoto('Photo de la carte d\'identité', identityCardPhotoUrl);

    final phoneCheck = await verifier.verifyPhone(normalizedPhone);
    if (!phoneCheck.isValid) {
      throw Exception(phoneCheck.message);
    }
    final licenseCheck = await verifier.verifyLicense(normalizedLicense);
    if (!licenseCheck.isValid) {
      throw Exception(licenseCheck.message);
    }
    final plateCheck = await verifier.verifyPlate(normalizedPlate);
    if (!plateCheck.isValid) {
      throw Exception(plateCheck.message);
    }

    final driverId =
        'DR${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';

    final data = <String, dynamic>{
      'driverId': driverId,
      'firstName': firstName.trim(),
      'lastName': lastName.trim(),
      'phone': normalizedPhone,
      'status': 'pending',
      'license': normalizedLicense,
      'plate': normalizedPlate,
      'serviceType': serviceType,
      'vehicleBrand': vehicleBrand.trim(),
      // `pinHash` = hash SHA-256 du mot de passe local (connexion par numéro).
      'pinHash': pinHash,
      'locationSharingAccepted': locationSharingAccepted,
      'email': email != null && email.trim().isNotEmpty
          ? email.trim().toLowerCase()
          : null,
      'vehicleColor': vehicleColor != null && vehicleColor.trim().isNotEmpty
          ? vehicleColor.trim()
          : null,
      'profilePhotoUrl': profilePhotoUrl.trim(),
      'vehiclePhotoUrl': vehiclePhotoUrl.trim(),
      'licensePhotoUrl': licensePhotoUrl.trim(),
      'identityCardPhotoUrl': identityCardPhotoUrl.trim(),
      'registrationVerification': {
        'phoneVerified': true,
        'licenseUnique': true,
        'plateUnique': true,
        'photosComplete': true,
        'verifiedAt': FieldValue.serverTimestamp(),
        if (smsOtpVerified) ...{
          'smsOtpVerified': true,
          'smsOtpVerifiedAt': FieldValue.serverTimestamp(),
        },
        if (photoAnalysisReport != null) 'photoAnalysis': photoAnalysisReport,
      },
      if (smsOtpVerified) ...{
        'phoneVerified': true,
        'phoneVerifiedAt': FieldValue.serverTimestamp(),
      },
      'isOnline': false,
      'isBlocked': false,
      if (firebaseUid != null && firebaseUid.trim().isNotEmpty)
        'firebaseUid': firebaseUid.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    await _firestore.collection('drivers').doc(driverId).set(data);

    return driverId;
  }

  void removeFromBlacklist(String item) {}

  void markFraudAttemptAsReviewed(String attempt, bool bool) {}

  Stream<List<Map<String, dynamic>>>? watchFlaggedAccounts() {
    return null;
  }

  void unflagDriverAccount(String flag) {}

  /// Notifie le client qu'une recharge a été approuvée
  Future<void> _notifyClientRechargeApproved(
    String clientId,
    double amount,
    String method,
    String requestId,
  ) async {
    try {
      // Récupérer le téléphone du client
      final clientDoc = await _firestore
          .collection('clients')
          .doc(clientId)
          .get();
      if (!clientDoc.exists) return;

      final clientData = clientDoc.data();
      final clientPhone = clientData?['phone'] as String?;
      if (clientPhone == null || clientPhone.isEmpty) return;

      final normalizedPhone = clientPhone.replaceAll(RegExp(r'\s'), '');
      final phoneE164 = normalizedPhone.startsWith('+')
          ? normalizedPhone
          : (normalizedPhone.startsWith('227')
                ? '+$normalizedPhone'
                : '+227$normalizedPhone');

      await addClientNotification(
        clientPhoneE164: phoneE164,
        clientId: clientId,
        title: 'Recharge approuvée',
        message:
            'Votre recharge de ${amount.toStringAsFixed(0)} FCFA par $method a été approuvée. Votre portefeuille a été crédité.',
        type: 'recharge_approved',
        screen: 'client_bookings',
        notificationUid: 'recharge_approved:$requestId',
      );
    } catch (e) {
      debugPrint('Erreur notification recharge approuvée client: $e');
    }
  }

  /// Notifie le chauffeur qu'une recharge a été approuvée
  Future<void> _notifyDriverRechargeApproved(
    String driverId,
    double amount,
    String method,
    String requestId,
  ) async {
    try {
      await addDriverNotification(
        driverId: driverId,
        title: 'Recharge approuvée',
        message:
            'Votre recharge de ${amount.toStringAsFixed(0)} FCFA par $method a été approuvée. Votre compte a été crédité.',
        type: 'recharge_approved',
        screen: 'driver_history',
        notificationUid: 'recharge_approved:$requestId',
      );
    } catch (e) {
      debugPrint('Erreur notification recharge approuvée chauffeur: $e');
    }
  }

  /// Notifie le client qu'une recharge a été rejetée
  Future<void> _notifyClientRechargeRejected(
    String clientId,
    double amount,
    String method,
    String requestId,
    String? reason,
  ) async {
    try {
      final clientDoc = await _firestore
          .collection('clients')
          .doc(clientId)
          .get();
      if (!clientDoc.exists) return;

      final clientData = clientDoc.data();
      final clientPhone = clientData?['phone'] as String?;
      if (clientPhone == null || clientPhone.isEmpty) return;

      final normalizedPhone = clientPhone.replaceAll(RegExp(r'\s'), '');
      final phoneE164 = normalizedPhone.startsWith('+')
          ? normalizedPhone
          : (normalizedPhone.startsWith('227')
                ? '+$normalizedPhone'
                : '+227$normalizedPhone');

      await addClientNotification(
        clientPhoneE164: phoneE164,
        clientId: clientId,
        title: 'Recharge rejetée',
        message:
            'Votre recharge de ${amount.toStringAsFixed(0)} FCFA par $method a été rejetée.${reason != null ? ' Raison: $reason' : ''}',
        type: 'recharge_rejected',
        screen: 'client_bookings',
        notificationUid: 'recharge_rejected:$requestId',
      );
    } catch (e) {
      debugPrint('Erreur notification recharge rejetée client: $e');
    }
  }

  /// Notifie le chauffeur qu'une recharge a été rejetée
  Future<void> _notifyDriverRechargeRejected(
    String driverId,
    double amount,
    String method,
    String requestId,
    String? reason,
  ) async {
    try {
      await addDriverNotification(
        driverId: driverId,
        title: 'Recharge rejetée',
        message:
            'Votre recharge de ${amount.toStringAsFixed(0)} FCFA par $method a été rejetée.${reason != null ? ' Raison: $reason' : ''}',
        type: 'recharge_rejected',
        screen: 'driver_history',
        notificationUid: 'recharge_rejected:$requestId',
      );
    } catch (e) {
      debugPrint('Erreur notification recharge rejetée chauffeur: $e');
    }
  }

  /// Notifie le chauffeur qu'un retrait a été approuvé
  Future<void> _notifyDriverWithdrawalApproved(
    String driverId,
    double amount,
    String withdrawalId,
  ) async {
    try {
      await addDriverNotification(
        driverId: driverId,
        title: 'Retrait approuvé',
        message:
            'Votre demande de retrait de ${amount.toStringAsFixed(0)} FCFA a été approuvée. Le montant sera transféré sous peu.',
        type: 'withdrawal_approved',
        screen: 'driver_history',
        notificationUid: 'withdrawal_approved:$withdrawalId',
      );
    } catch (e) {
      debugPrint('Erreur notification retrait approuvé: $e');
    }
  }

  /// Notifie le chauffeur qu'un retrait a été rejeté
  Future<void> _notifyDriverWithdrawalRejected(
    String driverId,
    double amount,
    String withdrawalId,
    String? reason,
  ) async {
    try {
      await addDriverNotification(
        driverId: driverId,
        title: 'Retrait rejeté',
        message:
            'Votre demande de retrait de ${amount.toStringAsFixed(0)} FCFA a été rejetée.${reason != null ? ' Raison: $reason' : ''}',
        type: 'withdrawal_rejected',
        screen: 'driver_history',
        notificationUid: 'withdrawal_rejected:$withdrawalId',
      );
    } catch (e) {
      debugPrint('Erreur notification retrait rejeté: $e');
    }
  }
}
