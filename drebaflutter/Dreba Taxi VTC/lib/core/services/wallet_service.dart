import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'growth_config_service.dart';

import '../models/booking_model.dart';
import '../models/client_wallet_snapshot.dart';
import 'client_outstanding_service.dart';

/// Mode de règlement d'une pénalité d'annulation client.
enum ClientPenaltyBillingMode {
  /// Aucun frais (ex. avant acceptation / fenêtre gratuite).
  none,

  /// Débit immédiat du portefeuille.
  walletDebit,

  /// Report sur la prochaine facture (solde insuffisant).
  outstandingOnNextRide,
}

/// Résultat de l'application d'une pénalité d'annulation client.
class ClientCancellationPenaltyResult {
  const ClientCancellationPenaltyResult({
    required this.amount,
    required this.billingMode,
  });

  final double amount;
  final ClientPenaltyBillingMode billingMode;

  bool get hasPenalty => amount > 0;

  /// Message utilisateur cohérent après annulation.
  String get userMessage {
    if (!hasPenalty) return 'Aucune pénalité appliquée.';
    final fcfa = amount.toStringAsFixed(0);
    switch (billingMode) {
      case ClientPenaltyBillingMode.walletDebit:
        return 'Pénalité de $fcfa FCFA prélevée sur votre portefeuille.';
      case ClientPenaltyBillingMode.outstandingOnNextRide:
        return 'Pénalité de $fcfa FCFA : solde insuffisant — à régulariser sur la prochaine facture.';
      case ClientPenaltyBillingMode.none:
        return 'Aucune pénalité appliquée.';
    }
  }
}

/// Décide le mode de facturation : wallet si solde suffisant, sinon outstanding.
ClientPenaltyBillingMode resolveClientPenaltyBillingMode({
  required double balance,
  required double penaltyAmount,
}) {
  if (penaltyAmount <= 0) return ClientPenaltyBillingMode.none;
  if (balance >= penaltyAmount) return ClientPenaltyBillingMode.walletDebit;
  return ClientPenaltyBillingMode.outstandingOnNextRide;
}

/// Service de gestion des portefeuilles (client, chauffeur).
/// Admin: côté web (commission perçue).
class WalletService {
  static const String _clientWalletsCollection = 'clientWallets';
  static const String _driverCreditsCollection = 'driverCredits';
  static const String _transactionsCollection = 'transactions';

  /// Solde minimum pour passer en ligne et recevoir des demandes de course (chauffeur).
  static const double defaultMinBalanceToOperateFCFA = 2000.0;

  static double get minBalanceToOperateFCFA =>
      GrowthConfigService.config.driverMinBalanceFcfa;

  /// Conservé pour compatibilité chauffeur : solde très négatif (legacy).
  static const double debtLimitFCFA = 2000.0;

  /// Clients : plus de blocage « dette » — frais reportés sur la prochaine facture.
  @Deprecated('Utiliser ClientOutstandingService')
  static bool isServiceBlockedByDebt(double balance) => false;

  /// True si le solde permet de recevoir des courses (chauffeur).
  static bool canOperateWithBalance(double balance) =>
      balance >= minBalanceToOperateFCFA;

  static double _balanceFromData(Map<String, dynamic>? data) {
    if (data == null || !data.containsKey('balance')) return 0.0;
    final v = data['balance'];
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  /// Solde portefeuille client (un seul document — préférer [getClientWalletMerged]).
  static Future<double> getClientBalance(String clientId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection(_clientWalletsCollection)
          .doc(clientId)
          .get();
      return _balanceFromData(doc.data());
    } catch (e) {
      debugPrint('WalletService getClientBalance: $e');
      return 0.0;
    }
  }

  /// Solde portefeuille sur l'ID canonique de session.
  static Future<double> getClientBalanceForSession({
    String? clientId,
    String? phoneE164,
  }) async {
    final snapshot = await getClientWalletMerged(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    return snapshot.balance;
  }

  /// Identifiants possibles du portefeuille client (UID Firebase + téléphone 8 chiffres).
  static Set<String> clientWalletLookupIds({
    String? clientId,
    String? phoneE164,
  }) {
    final ids = <String>{};
    if (clientId != null && clientId.trim().isNotEmpty) {
      ids.add(clientId.trim());
    }
    final digits = phoneE164?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length >= 8) {
      ids.add(digits.substring(digits.length - 8));
    } else if (digits.isNotEmpty) {
      ids.add(digits);
    }
    return ids;
  }

  /// ID unique du portefeuille (comme [driverId] côté chauffeur).
  /// Priorité : identifiant session Firestore, sinon téléphone 8 chiffres.
  static String? canonicalClientWalletId({
    String? clientId,
    String? phoneE164,
  }) {
    final trimmed = clientId?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    final digits = phoneE164?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length >= 8) return digits.substring(digits.length - 8);
    if (digits.isNotEmpty) return digits;
    return null;
  }

  static final Set<String> _clientWalletConsolidationAttempted = {};

  static double _outstandingFromData(Map<String, dynamic>? data) {
    return (data?['outstandingAmount'] as num?)?.toDouble() ?? 0.0;
  }

  /// Prépare le portefeuille client à la connexion : création + fusion des doublons.
  static Future<void> prepareClientWalletSession({
    String? clientId,
    String? phoneE164,
  }) async {
    final canonical = canonicalClientWalletId(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    if (canonical == null || canonical.isEmpty) return;

    await ensureClientWallet(canonical);

    final lookupIds = clientWalletLookupIds(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    if (lookupIds.length <= 1) return;

    final consolidationKey = lookupIds.join('|');
    if (_clientWalletConsolidationAttempted.contains(consolidationKey)) return;
    _clientWalletConsolidationAttempted.add(consolidationKey);

    try {
      await _consolidateClientWallets(
        canonicalId: canonical,
        lookupIds: lookupIds,
      );
    } catch (e) {
      debugPrint('WalletService prepareClientWalletSession: $e');
    }
  }

  /// Fusionne les soldes éparpillés (ex. recharge sur phone8, débit sur UID) vers l'ID canonique.
  static Future<void> _consolidateClientWallets({
    required String canonicalId,
    required Set<String> lookupIds,
  }) async {
    final others = lookupIds.where((id) => id != canonicalId).toList();
    if (others.isEmpty) return;

    final firestore = FirebaseFirestore.instance;
    final canonicalRef = firestore
        .collection(_clientWalletsCollection)
        .doc(canonicalId);

    await firestore.runTransaction((tx) async {
      final canonicalSnap = await tx.get(canonicalRef);
      var balance = _balanceFromData(canonicalSnap.data());
      var outstanding = _outstandingFromData(canonicalSnap.data());
      var moved = false;

      for (final otherId in others) {
        final otherRef = firestore
            .collection(_clientWalletsCollection)
            .doc(otherId);
        final otherSnap = await tx.get(otherRef);
        if (!otherSnap.exists) continue;

        final otherBalance = _balanceFromData(otherSnap.data());
        final otherOutstanding = _outstandingFromData(otherSnap.data());
        if (otherBalance == 0 && otherOutstanding == 0) continue;

        balance += otherBalance;
        outstanding += otherOutstanding;
        moved = true;

        tx.set(otherRef, {
          'balance': 0.0,
          'outstandingAmount': 0.0,
          'mergedInto': canonicalId,
          'mergedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      if (!moved && canonicalSnap.exists) return;

      tx.set(canonicalRef, {
        'balance': balance,
        'outstandingAmount': outstanding,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  /// Solde agrégé (tous les documents portefeuille connus pour cette session).
  static Future<ClientWalletSnapshot> getClientWalletMerged({
    String? clientId,
    String? phoneE164,
  }) async {
    await prepareClientWalletSession(clientId: clientId, phoneE164: phoneE164);
    final ids = clientWalletLookupIds(clientId: clientId, phoneE164: phoneE164);
    if (ids.isEmpty) return const ClientWalletSnapshot();

    if (ids.length == 1) {
      final id = ids.first;
      try {
        final doc = await FirebaseFirestore.instance
            .collection(_clientWalletsCollection)
            .doc(id)
            .get();
        final data = doc.data();
        return ClientWalletSnapshot(
          balance: _balanceFromData(data),
          outstandingAmount: _outstandingFromData(data),
        );
      } catch (e) {
        debugPrint('WalletService getClientWalletMerged: $e');
        return const ClientWalletSnapshot();
      }
    }

    try {
      final snap = await FirebaseFirestore.instance
          .collection(_clientWalletsCollection)
          .where(FieldPath.documentId, whereIn: ids.take(10).toList())
          .get();
      double balance = 0;
      double outstanding = 0;
      for (final doc in snap.docs) {
        final data = doc.data();
        balance += _balanceFromData(data);
        outstanding += _outstandingFromData(data);
      }
      return ClientWalletSnapshot(
        balance: balance,
        outstandingAmount: outstanding,
      );
    } catch (e) {
      debugPrint('WalletService getClientWalletMerged: $e');
      return const ClientWalletSnapshot();
    }
  }

  /// Agrège les soldes si plusieurs documents portefeuille existent (ex. admin vs app).
  static Stream<ClientWalletSnapshot> watchClientWalletMerged(Set<String> ids) {
    final list = ids.where((e) => e.isNotEmpty).toList();
    if (list.isEmpty) {
      return Stream.value(const ClientWalletSnapshot());
    }
    if (list.length == 1) {
      return watchClientWalletSnapshot(list.first);
    }
    return FirebaseFirestore.instance
        .collection(_clientWalletsCollection)
        .where(FieldPath.documentId, whereIn: list.take(10).toList())
        .snapshots()
        .map((snap) {
          double balance = 0;
          double outstanding = 0;
          for (final doc in snap.docs) {
            final data = doc.data();
            balance += _balanceFromData(data);
            outstanding +=
                (data['outstandingAmount'] as num?)?.toDouble() ?? 0.0;
          }
          return ClientWalletSnapshot(
            balance: balance,
            outstandingAmount: outstanding,
          );
        });
  }

  /// Stream solde + montant à régulariser (un seul listener Firestore par client).
  static Stream<ClientWalletSnapshot> watchClientWalletSnapshot(
    String clientId,
  ) {
    if (clientId.isEmpty) {
      return Stream.value(const ClientWalletSnapshot());
    }
    return FirebaseFirestore.instance
        .collection(_clientWalletsCollection)
        .doc(clientId)
        .snapshots()
        .map((doc) {
          final data = doc.data();
          return ClientWalletSnapshot(
            balance: _balanceFromData(data),
            outstandingAmount: _outstandingFromData(data),
          );
        });
  }

  /// Temps réel sur l'ID canonique (modèle chauffeur : un doc, un stream).
  static Stream<ClientWalletSnapshot> watchClientWalletForSession({
    String? clientId,
    String? phoneE164,
  }) {
    final canonical = canonicalClientWalletId(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    if (canonical == null || canonical.isEmpty) {
      return Stream.value(const ClientWalletSnapshot());
    }
    unawaited(
      prepareClientWalletSession(clientId: clientId, phoneE164: phoneE164),
    );
    return watchClientWalletSnapshot(canonical);
  }

  /// Stream solde client (temps réel)
  static Stream<double> watchClientBalance(String clientId) {
    return watchClientWalletSnapshot(clientId).map((s) => s.balance);
  }

  /// Créer le portefeuille client s'il n'existe pas encore.
  /// Ne modifie jamais un solde existant (évite d'écraser les recharges).
  static Future<void> ensureClientWallet(String clientId) async {
    if (clientId.trim().isEmpty) return;
    if (clientId.trim() == '00000000') return;
    if (FirebaseAuth.instance.currentUser == null) return;
    try {
      final ref = FirebaseFirestore.instance
          .collection(_clientWalletsCollection)
          .doc(clientId.trim());
      final snap = await ref.get();
      if (snap.exists) return;
      await ref.set({
        'balance': 0.0,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('WalletService ensureClientWallet: $e');
    }
  }

  /// Créer/mettre à jour portefeuille chauffeur
  static Future<void> ensureDriverWallet(String driverId) async {
    try {
      final ref = FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(driverId);
      final snap = await ref.get();
      if (snap.exists) {
        await ref.set({
          'driverId': driverId,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        return;
      }
      await ref.set({
        'driverId': driverId,
        'balance': 0.0,
        'commissionDue': 0.0,
        'rechargeCredit': 0.0,
        'withdrawableEarnings': 0.0,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('WalletService ensureDriverWallet: $e');
    }
  }

  static double _commissionDueFromData(Map<String, dynamic>? data) {
    return (data?['commissionDue'] as num?)?.toDouble() ?? 0.0;
  }

  static double _rechargeCreditFromData(Map<String, dynamic>? data) {
    return (data?['rechargeCredit'] as num?)?.toDouble() ?? 0.0;
  }

  /// Identifiants possibles du portefeuille chauffeur (UID Firebase + téléphone 8 chiffres).
  static Set<String> driverWalletLookupIds({
    String? driverId,
    String? phoneE164,
  }) {
    final ids = <String>{};
    if (driverId != null && driverId.trim().isNotEmpty) {
      ids.add(driverId.trim());
    }
    final digits = phoneE164?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length >= 8) {
      ids.add(digits.substring(digits.length - 8));
    } else if (digits.isNotEmpty) {
      ids.add(digits);
    }
    return ids;
  }

  /// ID canonique du portefeuille chauffeur.
  /// Priorité : identifiant session Firestore, sinon téléphone 8 chiffres.
  static String? canonicalDriverWalletId({
    String? driverId,
    String? phoneE164,
  }) {
    final trimmed = driverId?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    final digits = phoneE164?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length >= 8) return digits.substring(digits.length - 8);
    if (digits.isNotEmpty) return digits;
    return null;
  }

  static final Set<String> _driverWalletConsolidationAttempted = {};

  /// Prépare le portefeuille chauffeur à la connexion : création + fusion des doublons.
  static Future<void> prepareDriverWalletSession({
    String? driverId,
    String? phoneE164,
    bool forceConsolidation = false,
  }) async {
    final canonical = canonicalDriverWalletId(
      driverId: driverId,
      phoneE164: phoneE164,
    );
    if (canonical == null || canonical.isEmpty) return;

    await ensureDriverWallet(canonical);

    final lookupIds = driverWalletLookupIds(
      driverId: driverId,
      phoneE164: phoneE164,
    );
    if (lookupIds.length <= 1) return;

    final consolidationKey = lookupIds.join('|');
    if (!forceConsolidation &&
        _driverWalletConsolidationAttempted.contains(consolidationKey)) {
      return;
    }
    _driverWalletConsolidationAttempted.add(consolidationKey);

    try {
      await _consolidateDriverWallets(
        canonicalId: canonical,
        lookupIds: lookupIds,
      );
    } catch (e) {
      debugPrint('WalletService prepareDriverWalletSession: $e');
    }
  }

  /// Fusionne les soldes éparpillés (ex. wallet alimenté sur phone8, session sur UID).
  static Future<void> _consolidateDriverWallets({
    required String canonicalId,
    required Set<String> lookupIds,
  }) async {
    final others = lookupIds.where((id) => id != canonicalId).toList();
    if (others.isEmpty) return;

    final firestore = FirebaseFirestore.instance;
    final canonicalRef = firestore
        .collection(_driverCreditsCollection)
        .doc(canonicalId);

    await firestore.runTransaction((tx) async {
      final canonicalSnap = await tx.get(canonicalRef);
      var balance = _balanceFromData(canonicalSnap.data());
      var commissionDue = _commissionDueFromData(canonicalSnap.data());
      var rechargeCredit = _rechargeCreditFromData(canonicalSnap.data());
      var withdrawable = _withdrawableFromData(canonicalSnap.data());
      var moved = false;

      for (final otherId in others) {
        final otherRef = firestore
            .collection(_driverCreditsCollection)
            .doc(otherId);
        final otherSnap = await tx.get(otherRef);
        if (!otherSnap.exists) continue;

        final otherData = otherSnap.data();
        final otherBalance = _balanceFromData(otherData);
        final otherCommissionDue = _commissionDueFromData(otherData);
        final otherRechargeCredit = _rechargeCreditFromData(otherData);
        final otherWithdrawable = _withdrawableFromData(otherData);
        if (otherBalance == 0 &&
            otherCommissionDue == 0 &&
            otherRechargeCredit == 0 &&
            otherWithdrawable == 0) {
          continue;
        }

        balance += otherBalance;
        commissionDue += otherCommissionDue;
        rechargeCredit += otherRechargeCredit;
        withdrawable += otherWithdrawable;
        moved = true;

        tx.set(otherRef, {
          'balance': 0.0,
          'commissionDue': 0.0,
          'rechargeCredit': 0.0,
          'withdrawableEarnings': 0.0,
          'mergedInto': canonicalId,
          'mergedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      if (!moved && canonicalSnap.exists) return;

      tx.set(canonicalRef, {
        'driverId': canonicalId,
        'balance': balance,
        'commissionDue': commissionDue,
        'rechargeCredit': rechargeCredit,
        'withdrawableEarnings': withdrawable,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  /// Débiter portefeuille client (paiement course)
  static Future<bool> debitClientWallet({
    required String clientId,
    required double amount,
    required String bookingId,
    String? description,
  }) async {
    if (amount <= 0) return true;
    try {
      final ref = FirebaseFirestore.instance
          .collection(_clientWalletsCollection)
          .doc(clientId);

      return await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final balance = (snap.data()?['balance'] as num?)?.toDouble() ?? 0.0;
        if (balance < amount) return false;

        tx.set(ref, {
          'balance': balance - amount,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        await _recordWalletTransaction(
          tx: tx,
          clientId: clientId,
          type: 'debit',
          amount: -amount,
          bookingId: bookingId,
          description: description ?? 'Paiement course',
        );
        return true;
      });
    } catch (e) {
      debugPrint('WalletService debitClientWallet: $e');
      return false;
    }
  }

  /// Créditer portefeuille client (recharge, promo, remboursement)
  static Future<void> creditClientWallet({
    required String clientId,
    required double amount,
    String? bookingId,
    String? description,
  }) async {
    if (amount <= 0) return;
    try {
      final ref = FirebaseFirestore.instance
          .collection(_clientWalletsCollection)
          .doc(clientId);

      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final balance = (snap.data()?['balance'] as num?)?.toDouble() ?? 0.0;

        tx.set(ref, {
          'balance': balance + amount,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        await _recordWalletTransaction(
          tx: tx,
          clientId: clientId,
          type: 'credit',
          amount: amount,
          bookingId: bookingId,
          description: description ?? 'Crédit',
        );
      });
    } catch (e) {
      debugPrint('WalletService creditClientWallet: $e');
    }
  }

  /// Calcule le montant de la pénalité selon les règles :
  /// - Annulation avant acceptation : 0 FCFA
  /// - Annulation dans la fenêtre gratuite après acceptation : 0 FCFA
  /// - Annulation après acceptation (hors fenêtre) : [clientCancelPenaltyFcfa]
  /// - Annulation après arrivée du chauffeur : [clientArrivedCancelPenaltyFcfa]
  static double calculateClientPenaltyAmount({
    required DateTime? acceptedAt,
    required String? rideStatus,
    DateTime? now,
  }) {
    final cfg = GrowthConfigService.config;
    if (acceptedAt == null) {
      return 0.0;
    }

    if (rideStatus == 'arrived' || rideStatus == 'driver_arrived') {
      return cfg.clientArrivedCancelPenaltyFcfa;
    }

    final minutesSinceAcceptance = (now ?? DateTime.now())
        .difference(acceptedAt)
        .inMinutes;
    if (minutesSinceAcceptance < cfg.clientFreeCancelMinutes) {
      return 0.0;
    }

    return cfg.clientCancelPenaltyFcfa;
  }

  /// Rembourse le prépaiement portefeuille si la course est annulée avant exécution.
  static Future<void> refundPrepaidWalletIfNeeded({
    required Booking? booking,
    required String bookingId,
  }) async {
    try {
      if (booking == null) return;
      if (booking.paymentTiming != 'now' || booking.paymentMethod != 'wallet') {
        return;
      }
      final clientId = booking.clientId;
      if (clientId == null || clientId.isEmpty) return;

      final bookingRef = FirebaseFirestore.instance
          .collection('bookings')
          .doc(bookingId);
      final bookingSnap = await bookingRef.get();
      if (!bookingSnap.exists) return;
      if (bookingSnap.data()?['walletRefunded'] == true) return;

      final prepaid = (bookingSnap.data()?['walletPrepaidAmount'] as num?)
          ?.toDouble();
      if (prepaid == null || prepaid <= 0) return;

      await creditClientWallet(
        clientId: clientId,
        amount: prepaid,
        bookingId: bookingId,
        description: 'Remboursement annulation (prépaiement portefeuille)',
      );

      final outstandingPortion =
          (bookingSnap.data()?['walletPrepaidOutstandingAmount'] as num?)
              ?.toDouble() ??
          0.0;
      if (outstandingPortion > 0) {
        await ClientOutstandingService.reopenChargesSettledByBooking(
          clientId: clientId,
          settlementBookingId: bookingId,
          phoneE164: booking.clientPhone,
        );
      }

      await bookingRef.set({
        'walletRefunded': true,
        'walletRefundedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('WalletService refundPrepaidWalletIfNeeded: $e');
    }
  }

  /// Frais d'annulation client :
  /// 1) prélèvement automatique sur le portefeuille si solde suffisant ;
  /// 2) sinon report « à régulariser » sur la prochaine facture.
  static Future<ClientCancellationPenaltyResult> applyClientCancellationPenalty({
    required String clientId,
    required String bookingId,
    DateTime? acceptedAt,
    String? rideStatus,
    String? description,
    String? phoneE164,
  }) async {
    const noPenalty = ClientCancellationPenaltyResult(
      amount: 0,
      billingMode: ClientPenaltyBillingMode.none,
    );
    try {
      final amount = calculateClientPenaltyAmount(
        acceptedAt: acceptedAt,
        rideStatus: rideStatus,
      );

      if (amount <= 0) {
        debugPrint('WalletService: Aucun frais d\'annulation client');
        return noPenalty;
      }

      var penaltyLabel = description ?? 'Frais annulation course';
      if (rideStatus == 'arrived' || rideStatus == 'driver_arrived') {
        penaltyLabel = 'Frais annulation après arrivée du chauffeur';
      } else if (acceptedAt != null) {
        final minutesSinceAcceptance = DateTime.now()
            .difference(acceptedAt)
            .inMinutes;
        penaltyLabel =
            'Frais annulation après acceptation ($minutesSinceAcceptance min)';
      }

      final penaltyType =
          rideStatus == 'arrived' || rideStatus == 'driver_arrived'
          ? 'cancellation_after_arrival'
          : 'cancellation_after_acceptance';

      await prepareClientWalletSession(
        clientId: clientId,
        phoneE164: phoneE164,
      );
      final canonicalId =
          canonicalClientWalletId(clientId: clientId, phoneE164: phoneE164) ??
          clientId;

      // 1) Tentative de débit portefeuille (atomique, refuse si solde < amount).
      final debited = await debitClientWallet(
        clientId: canonicalId,
        amount: amount,
        bookingId: bookingId,
        description: penaltyLabel,
      );

      if (debited) {
        await FirebaseFirestore.instance.collection('clientPenalties').add({
          'clientId': canonicalId,
          'bookingId': bookingId,
          'amount': amount,
          'billingMode': 'wallet_debit',
          'type': penaltyType,
          'description': penaltyLabel,
          'acceptedAt': acceptedAt,
          'rideStatus': rideStatus,
          'status': 'paid',
          'settledAt': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });
        return ClientCancellationPenaltyResult(
          amount: amount,
          billingMode: ClientPenaltyBillingMode.walletDebit,
        );
      }

      // 2) Solde insuffisant → régularisation sur la prochaine facture.
      await ClientOutstandingService.addOutstandingCharge(
        clientId: clientId,
        phoneE164: phoneE164,
        amount: amount,
        label: penaltyLabel,
        sourceBookingId: bookingId,
        type: penaltyType,
      );

      await FirebaseFirestore.instance.collection('clientPenalties').add({
        'clientId': canonicalId,
        'bookingId': bookingId,
        'amount': amount,
        'billingMode': 'outstanding_on_next_ride',
        'type': penaltyType,
        'description': penaltyLabel,
        'acceptedAt': acceptedAt,
        'rideStatus': rideStatus,
        'status': 'pending_settlement',
        'createdAt': FieldValue.serverTimestamp(),
      });
      return ClientCancellationPenaltyResult(
        amount: amount,
        billingMode: ClientPenaltyBillingMode.outstandingOnNextRide,
      );
    } catch (e) {
      debugPrint('WalletService applyClientCancellationPenalty: $e');
      return noPenalty;
    }
  }

  static Future<void> _recordWalletTransaction({
    required Transaction tx,
    required String clientId,
    required String type,
    required double amount,
    String? bookingId,
    required String description,
  }) async {
    final col = FirebaseFirestore.instance.collection('walletTransactions');
    tx.set(col.doc(), {
      'clientId': clientId,
      'type': type,
      'amount': amount,
      if (bookingId != null) 'bookingId': bookingId,
      'description': description,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  /// Stream solde chauffeur (recettes après commission, temps réel)
  static Stream<double> watchDriverBalance(String driverId) {
    return FirebaseFirestore.instance
        .collection(_driverCreditsCollection)
        .doc(driverId)
        .snapshots()
        .map((doc) => _balanceFromData(doc.data()));
  }

  /// Solde chauffeur (alias driverCredits)
  static Future<double> getDriverBalance(String driverId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(driverId)
          .get();
      return _balanceFromData(doc.data());
    } catch (e) {
      debugPrint('WalletService getDriverBalance: $e');
      return 0.0;
    }
  }

  static double _withdrawableFromData(Map<String, dynamic>? data) {
    return (data?['withdrawableEarnings'] as num?)?.toDouble() ?? 0.0;
  }

  static final Set<String> _withdrawableRepairAttempted = {};
  static final Set<String> _withdrawableRepairInProgress = {};

  static bool _isWithdrawablePaymentMethod(String? paymentMethod) {
    final pm = (paymentMethod ?? '').toLowerCase();
    return pm == 'wallet' || pm == 'nita' || pm == 'amana';
  }

  /// Reconstitue les gains retirables à partir des transactions chauffeur.
  /// Les retraits `pending` / `approved` / `completed` réduisent le disponible
  /// (garde-fou anti double demande). `cancelled` / `rejected` n'y figurent pas.
  static double computeWithdrawableFromTransactions(
    Iterable<Map<String, dynamic>> transactions,
  ) {
    double computed = 0;
    for (final data in transactions) {
      final type = data['type']?.toString() ?? '';
      final amount = (data['amount'] as num?)?.toDouble() ?? 0;
      if (type == 'ride_credit') {
        if (data['reversed'] == true) continue;
        final pm = (data['paymentMethod'] ?? '').toString().toLowerCase();
        final eligible =
            data['withdrawalEligible'] == true ||
            _isWithdrawablePaymentMethod(pm);
        if (eligible) computed += amount;
      } else if (type == 'withdrawal') {
        final status = (data['status'] ?? 'completed').toString().toLowerCase();
        if (status == 'cancelled' ||
            status == 'rejected' ||
            status == 'failed') {
          continue;
        }
        computed -= amount.abs();
      } else if (type == 'commission') {
        computed -= (data['withdrawableUsed'] as num?)?.toDouble() ?? 0;
      } else if (type == 'withdrawal_refund' || type == 'withdrawal_cancel') {
        computed += amount.abs();
      } else if (type == 'ride_debit') {
        // Contestation : inverse un crédit gains si applicable.
        final pm = (data['paymentMethod'] ?? '').toString().toLowerCase();
        if (_isWithdrawablePaymentMethod(pm) ||
            data['withdrawalEligible'] == true) {
          computed += amount; // amount déjà négatif
        }
      }
    }
    return computed < 0 ? 0 : computed;
  }

  /// Corrige les gains retirables sous-comptés (courses wallet créditées en balance seule).
  static Future<void> repairWithdrawableEarningsIfUndershot(
    String driverId, {
    bool force = false,
    Set<String>? lookupIds,
  }) async {
    if (driverId.trim().isEmpty) return;
    if (!force && _withdrawableRepairAttempted.contains(driverId)) return;
    if (_withdrawableRepairInProgress.contains(driverId)) return;
    if (!force) _withdrawableRepairAttempted.add(driverId);
    _withdrawableRepairInProgress.add(driverId);
    try {
      final ref = FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(driverId);
      final doc = await ref.get();
      if (!doc.exists) return;
      final stored = _withdrawableFromData(doc.data());

      final targetIds = (lookupIds == null || lookupIds.isEmpty)
          ? <String>{driverId}
          : lookupIds;
      final txSnaps = await Future.wait(
        targetIds.map(
          (id) => FirebaseFirestore.instance
              .collection(_transactionsCollection)
              .where('driverId', isEqualTo: id)
              .where('status', isEqualTo: 'completed')
              .limit(500)
              .get(),
        ),
      );
      // Inclure les retraits encore pending (hold) pour ne pas ré-enfler le solde.
      final pendingWithdrawalSnaps = await Future.wait(
        targetIds.map(
          (id) => FirebaseFirestore.instance
              .collection(_transactionsCollection)
              .where('driverId', isEqualTo: id)
              .where('type', isEqualTo: 'withdrawal')
              .where('status', isEqualTo: 'pending')
              .limit(100)
              .get(),
        ),
      );

      final allTxData = [
        ...txSnaps.expand((snap) => snap.docs.map((d) => d.data())),
        ...pendingWithdrawalSnaps.expand(
          (snap) => snap.docs.map((d) => d.data()),
        ),
      ];
      final computed = computeWithdrawableFromTransactions(allTxData);

      if (computed > stored + 0.5) {
        await ref.set({
          'withdrawableEarnings': computed,
          'withdrawableRepairedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        debugPrint(
          'WalletService: withdrawable réparé $stored → $computed ($driverId)',
        );
      }
    } catch (e) {
      debugPrint('WalletService repairWithdrawable: $e');
    } finally {
      _withdrawableRepairInProgress.remove(driverId);
    }
  }

  /// Une fois : retire du solde opérationnel les gains course digitaux
  /// historiquement double-crédités (balance + withdrawable).
  static Future<void> repairInflatedOperationalFromRideCredits(
    String driverId, {
    Set<String>? lookupIds,
  }) async {
    if (driverId.trim().isEmpty) return;
    try {
      final ref = FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(driverId);
      final doc = await ref.get();
      if (!doc.exists) return;
      final data = doc.data() ?? {};
      if (data['operationalRideCreditsStripped'] == true) return;

      final targetIds = (lookupIds == null || lookupIds.isEmpty)
          ? <String>{driverId}
          : lookupIds;
      final txSnaps = await Future.wait(
        targetIds.map(
          (id) => FirebaseFirestore.instance
              .collection(_transactionsCollection)
              .where('driverId', isEqualTo: id)
              .where('type', isEqualTo: 'ride_credit')
              .where('status', isEqualTo: 'completed')
              .limit(500)
              .get(),
        ),
      );

      double inflatedOps = 0;
      for (final d in txSnaps.expand((s) => s.docs)) {
        final tx = d.data();
        if (tx['reversed'] == true) continue;
        final pm = (tx['paymentMethod'] ?? '').toString();
        final eligible = tx['withdrawalEligible'] == true ||
            _isWithdrawablePaymentMethod(pm);
        if (!eligible) continue;
        final bb = (tx['balanceBefore'] as num?)?.toDouble();
        final ba = (tx['balanceAfter'] as num?)?.toDouble();
        if (bb != null && ba != null && ba > bb + 0.01) {
          inflatedOps += ba - bb;
        } else if (bb == null && ba == null) {
          // Ancien flux payment_confirmation sans snapshots : créditait aussi balance.
          inflatedOps += (tx['amount'] as num?)?.toDouble() ?? 0;
        }
      }
      if (inflatedOps <= 0.5) {
        await ref.set({
          'operationalRideCreditsStripped': true,
          'operationalRideCreditsStrippedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        return;
      }

      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final cur = snap.data() ?? {};
        if (cur['operationalRideCreditsStripped'] == true) return;
        final balance = (cur['balance'] as num?)?.toDouble() ?? 0.0;
        tx.set(ref, {
          'balance': balance - inflatedOps,
          'operationalRideCreditsStripped': true,
          'operationalRideCreditsStrippedAt': FieldValue.serverTimestamp(),
          'operationalRideCreditsStrippedAmount': inflatedOps,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });
      debugPrint(
        'WalletService: ops retiré des gains digitaux -$inflatedOps ($driverId)',
      );
    } catch (e) {
      debugPrint('WalletService repairInflatedOperational: $e');
    }
  }

  /// Snapshot solde opérationnel + gains retirables (séparés).
  static Future<DriverWalletFunds> getDriverWalletFunds(String driverId) async {
    try {
      await repairInflatedOperationalFromRideCredits(driverId);
      await repairWithdrawableEarningsIfUndershot(driverId);
      final doc = await FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(driverId)
          .get();
      final data = doc.data();
      return DriverWalletFunds(
        balance: _balanceFromData(data),
        withdrawableEarnings: _withdrawableFromData(data),
      );
    } catch (e) {
      debugPrint('WalletService getDriverWalletFunds: $e');
      return const DriverWalletFunds(balance: 0, withdrawableEarnings: 0);
    }
  }

  /// Snapshot agrégé pour la session chauffeur (UID + téléphone éventuel).
  static Future<DriverWalletFunds> getDriverWalletFundsForSession({
    String? driverId,
    String? phoneE164,
  }) async {
    final canonical = canonicalDriverWalletId(
      driverId: driverId,
      phoneE164: phoneE164,
    );
    if (canonical == null || canonical.isEmpty) {
      return const DriverWalletFunds(balance: 0, withdrawableEarnings: 0);
    }

    final ids = driverWalletLookupIds(driverId: driverId, phoneE164: phoneE164);
    await prepareDriverWalletSession(driverId: driverId, phoneE164: phoneE164);
    await repairInflatedOperationalFromRideCredits(canonical, lookupIds: ids);
    await repairWithdrawableEarningsIfUndershot(canonical, lookupIds: ids);

    double balance = 0;
    double withdrawable = 0;
    for (final id in ids) {
      final doc = await FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(id)
          .get();
      final data = doc.data();
      balance += _balanceFromData(data);
      withdrawable += _withdrawableFromData(data);
    }
    return DriverWalletFunds(
      balance: balance,
      withdrawableEarnings: withdrawable,
    );
  }

  /// Retrait session-aware : consolide UID+téléphone avant de débiter.
  static Future<bool> withdrawDriverEligibleEarningsForSession({
    required String driverId,
    required double amount,
    String? phoneE164,
    String? description,
    String? withdrawalMethod,
  }) async {
    return requestDriverWithdrawalForSession(
      driverId: driverId,
      amount: amount,
      phoneE164: phoneE164,
      description: description,
      withdrawalMethod: withdrawalMethod,
    );
  }

  /// Demande de retrait session-aware : crée une demande en attente sans
  /// débiter le wallet avant approbation admin.
  static Future<bool> requestDriverWithdrawalForSession({
    required String driverId,
    required double amount,
    String? phoneE164,
    String? description,
    String? withdrawalMethod,
  }) async {
    if (driverId.trim().isEmpty || amount <= 0) return false;
    try {
      final canonical = canonicalDriverWalletId(
        driverId: driverId,
        phoneE164: phoneE164,
      );
      if (canonical == null || canonical.isEmpty) return false;
      final lookupIds = driverWalletLookupIds(
        driverId: driverId,
        phoneE164: phoneE164,
      );

      await prepareDriverWalletSession(
        driverId: canonical,
        phoneE164: phoneE164,
        forceConsolidation: true,
      );
      await repairInflatedOperationalFromRideCredits(
        canonical,
        lookupIds: lookupIds,
      );
      await repairWithdrawableEarningsIfUndershot(
        canonical,
        force: true,
        lookupIds: lookupIds,
      );

      final ref = FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(canonical);
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data() ?? {};
        final balance = (data['balance'] as num?)?.toDouble() ?? 0.0;
        final withdrawableEarnings =
            (data['withdrawableEarnings'] as num?)?.toDouble() ?? 0.0;
        if (amount > withdrawableEarnings + 0.001) {
          throw StateError('INSUFFICIENT_CREDIT');
        }

        final newWithdrawable = withdrawableEarnings - amount;
        final withdrawalRef = FirebaseFirestore.instance
            .collection('driverWithdrawals')
            .doc();
        final transactionRef = FirebaseFirestore.instance
            .collection('transactions')
            .doc();

        // Hold immédiat sur les gains : la carte « Argent retirables » baisse tout de suite.
        // L’approbation admin finalise sans re-débiter ; rejet/annulation restaure.
        tx.set(ref, {
          'driverId': canonical,
          'withdrawableEarnings': newWithdrawable,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        tx.set(withdrawalRef, {
          'driverId': canonical,
          'amount': amount,
          'eligibleEarningsRequested': amount,
          'eligibleEarningsDeducted': amount,
          'rechargeCreditDeducted': 0.0,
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
          'driverId': canonical,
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
      debugPrint('WalletService requestDriverWithdrawalForSession: $e');
      return false;
    }
  }

  static Stream<DriverWalletFunds> watchDriverWalletFunds(String driverId) {
    if (driverId.trim().isEmpty) {
      return Stream.value(
        const DriverWalletFunds(balance: 0, withdrawableEarnings: 0),
      );
    }
    // Répare en tâche de fond les comptes legacy sous-comptés.
    unawaited(repairWithdrawableEarningsIfUndershot(driverId));
    return FirebaseFirestore.instance
        .collection(_driverCreditsCollection)
        .doc(driverId)
        .snapshots()
        .map((doc) {
          final data = doc.data();
          final funds = DriverWalletFunds(
            balance: _balanceFromData(data),
            withdrawableEarnings: _withdrawableFromData(data),
          );
          if (funds.withdrawableEarnings <= 0 && funds.balance > 0) {
            // Tentative de rattrapage opportuniste si la carte affiche 0 à tort.
            unawaited(
              repairWithdrawableEarningsIfUndershot(driverId, force: true),
            );
          }
          return funds;
        });
  }

  /// Stream agrégé pour la session chauffeur (UID + téléphone éventuel).
  static Stream<DriverWalletFunds> watchDriverWalletFundsForSession({
    String? driverId,
    String? phoneE164,
  }) {
    final canonical = canonicalDriverWalletId(
      driverId: driverId,
      phoneE164: phoneE164,
    );
    final ids = driverWalletLookupIds(driverId: driverId, phoneE164: phoneE164);
    if (canonical == null || canonical.isEmpty || ids.isEmpty) {
      return Stream.value(
        const DriverWalletFunds(balance: 0, withdrawableEarnings: 0),
      );
    }

    unawaited(
      prepareDriverWalletSession(driverId: driverId, phoneE164: phoneE164),
    );
    unawaited(repairWithdrawableEarningsIfUndershot(canonical, lookupIds: ids));

    if (ids.length == 1) {
      return watchDriverWalletFunds(canonical);
    }

    final whereInIds = ids.take(10).toList(growable: false);
    return FirebaseFirestore.instance
        .collection(_driverCreditsCollection)
        .where(FieldPath.documentId, whereIn: whereInIds)
        .snapshots()
        .map((snap) {
          var balance = 0.0;
          var withdrawable = 0.0;
          for (final doc in snap.docs) {
            final data = doc.data();
            balance += _balanceFromData(data);
            withdrawable += _withdrawableFromData(data);
          }

          final funds = DriverWalletFunds(
            balance: balance,
            withdrawableEarnings: withdrawable,
          );
          if (funds.withdrawableEarnings <= 0 && funds.balance > 0) {
            unawaited(
              repairWithdrawableEarningsIfUndershot(
                canonical,
                force: true,
                lookupIds: ids,
              ),
            );
          }
          return funds;
        });
  }

  /// Fonds utilisables pour payer la commission à l'acceptation.
  /// Règle stricte: uniquement le solde opérationnel (balance), sans gains retirables.
  static Future<double> getDriverOperationalFunds(String driverId) async {
    final funds = await getDriverWalletFunds(driverId);
    return funds.operationalTotal;
  }

  /// Déduit la commission uniquement sur le solde opérationnel (balance).
  static CommissionDeductionResult planCommissionDeduction({
    required double balance,
    required double withdrawableEarnings,
    required double commission,
  }) {
    if (commission <= 0) {
      return CommissionDeductionResult(
        fromBalance: 0,
        fromWithdrawable: 0,
        newBalance: balance,
        newWithdrawable: withdrawableEarnings,
      );
    }
    final total = balance;
    if (total < commission) {
      throw StateError('INSUFFICIENT_OPERATIONAL_FUNDS');
    }
    final fromBalance = commission;
    const fromWithdrawable = 0.0;
    return CommissionDeductionResult(
      fromBalance: fromBalance,
      fromWithdrawable: fromWithdrawable,
      newBalance: balance - fromBalance,
      newWithdrawable: withdrawableEarnings,
    );
  }

  /// Calcule combien créditer sur balance vs gains retirables lors d'un
  /// remboursement de commission (miroir de [planCommissionDeduction] /
  /// des champs stockés à l'acceptation).
  static ({double balanceToRestore, double withdrawableToRestore})
  planCommissionRefundRestore({
    required double commissionDeducted,
    double chargedFromWithdrawable = 0,
  }) {
    if (commissionDeducted <= 0) {
      return (balanceToRestore: 0, withdrawableToRestore: 0);
    }
    final withdrawableToRestore = chargedFromWithdrawable
        .clamp(0.0, commissionDeducted)
        .toDouble();
    return (
      balanceToRestore: commissionDeducted - withdrawableToRestore,
      withdrawableToRestore: withdrawableToRestore,
    );
  }

  /// Ajoute la commission due (courses cash) - sera déduite sur prochains encaissements digitaux
  static Future<void> addDriverCommissionDue({
    required String driverId,
    required double commissionAmount,
    required String bookingId,
  }) async {
    if (commissionAmount <= 0) return;
    try {
      final ref = FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(driverId);

      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data() ?? {};
        final currentDue = (data['commissionDue'] as num?)?.toDouble() ?? 0.0;
        final newDue = currentDue + commissionAmount;

        tx.set(ref, {
          'driverId': driverId,
          'balance': (data['balance'] as num?)?.toDouble() ?? 0.0,
          'commissionDue': newDue,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });
    } catch (e) {
      debugPrint('WalletService addDriverCommissionDue: $e');
    }
  }

  /// Stream commission due (cash) - déduite sur prochains encaissements digitaux
  static Stream<double> watchDriverCommissionDue(String driverId) {
    return FirebaseFirestore.instance
        .collection(_driverCreditsCollection)
        .doc(driverId)
        .snapshots()
        .map(
          (doc) => (doc.data()?['commissionDue'] as num?)?.toDouble() ?? 0.0,
        );
  }

  /// Récupère la commission due d'un chauffeur (courses cash non encore récupérées)
  static Future<double> getDriverCommissionDue(String driverId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(driverId)
          .get();
      if (doc.exists && doc.data() != null) {
        return (doc.data()?['commissionDue'] as num?)?.toDouble() ?? 0.0;
      }
      return 0.0;
    } catch (e) {
      debugPrint('WalletService getDriverCommissionDue: $e');
      return 0.0;
    }
  }

  /// Créditer chauffeur (gains course - montant NET après commission).
  ///
  /// Comptabilité :
  /// - Paiements digitaux (wallet / NITA / AMANA) → **gains retirables uniquement**
  /// - Le solde opérationnel n'est pas touché (commissions, recharges, pénalités ops)
  /// - `commissionDue` (cash) est d'abord compensée sur le montant crédité
  static Future<void> creditDriverWallet({
    required String driverId,
    required double amount,
    required String bookingId,
    String? paymentMethod,
  }) async {
    if (amount <= 0) return;
    try {
      // Idempotence : un seul ride_credit non inversé par booking.
      final existing = await FirebaseFirestore.instance
          .collection(_transactionsCollection)
          .where('driverId', isEqualTo: driverId)
          .where('bookingId', isEqualTo: bookingId)
          .where('type', isEqualTo: 'ride_credit')
          .where('status', isEqualTo: 'completed')
          .limit(5)
          .get();
      for (final d in existing.docs) {
        if (d.data()['reversed'] != true) {
          debugPrint(
            'WalletService creditDriverWallet: déjà crédité ($bookingId)',
          );
          return;
        }
      }

      final ref = FirebaseFirestore.instance
          .collection(_driverCreditsCollection)
          .doc(driverId);

      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data() ?? {};
        final balance = (data['balance'] as num?)?.toDouble() ?? 0.0;
        final commissionDue =
            (data['commissionDue'] as num?)?.toDouble() ?? 0.0;
        final withdrawableEarnings =
            (data['withdrawableEarnings'] as num?)?.toDouble() ?? 0.0;

        // Déduire commission due (cash) du montant à créditer
        final deduction = commissionDue > 0 && amount > 0
            ? (commissionDue < amount ? commissionDue : amount)
            : 0.0;
        final creditAmount = amount - deduction;
        final newCommissionDue = commissionDue - deduction;
        final isWithdrawablePayment = _isWithdrawablePaymentMethod(
          paymentMethod,
        );

        // Gains digitaux → withdrawable seulement. Ops inchangé.
        final newBalance = isWithdrawablePayment ? balance : (balance + creditAmount);
        final newWithdrawableEarnings = isWithdrawablePayment
            ? (withdrawableEarnings + creditAmount)
            : withdrawableEarnings;

        tx.set(ref, {
          'driverId': driverId,
          'balance': newBalance,
          'commissionDue': newCommissionDue > 0 ? newCommissionDue : 0.0,
          'withdrawableEarnings': newWithdrawableEarnings,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        final txRef = FirebaseFirestore.instance
            .collection(_transactionsCollection)
            .doc();
        tx.set(txRef, {
          'driverId': driverId,
          'type': 'ride_credit',
          'status': 'completed',
          'amount': creditAmount,
          'grossAmount': amount,
          'commissionDeducted': deduction,
          'bookingId': bookingId,
          if (paymentMethod != null) 'paymentMethod': paymentMethod,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
          'source': 'wallet_service',
          'balanceBefore': balance,
          'balanceAfter': newBalance,
          'withdrawableEarningsBefore': withdrawableEarnings,
          'withdrawableEarningsAfter': newWithdrawableEarnings,
          'withdrawalEligible': isWithdrawablePayment,
        });
      });
    } catch (e) {
      debugPrint('WalletService creditDriverWallet: $e');
    }
  }

  /// Débite le chauffeur suite à une contestation acceptée (client_wins),
  /// en inversant un `ride_credit` existant pour ce booking (idempotent).
  static Future<bool> debitDriverWalletForDispute({
    required String driverId,
    required String bookingId,
    required String disputeId,
  }) async {
    try {
      final firestore = FirebaseFirestore.instance;

      final creditSnap = await firestore
          .collection(_transactionsCollection)
          .where('driverId', isEqualTo: driverId)
          .where('bookingId', isEqualTo: bookingId)
          .where('type', isEqualTo: 'ride_credit')
          .where('status', isEqualTo: 'completed')
          .limit(5)
          .get();

      if (creditSnap.docs.isEmpty) return false;

      DocumentSnapshot? creditDoc;
      Map<String, dynamic>? creditData;
      for (final d in creditSnap.docs) {
        final data = d.data();
        final reversed = data['reversed'] == true;
        if (!reversed) {
          creditDoc = d;
          creditData = data;
          break;
        }
      }
      if (creditDoc == null || creditData == null) return false;

      final creditedAmount = (creditData['amount'] as num?)?.toDouble() ?? 0.0;
      final commissionDeducted =
          (creditData['commissionDeducted'] as num?)?.toDouble() ?? 0.0;

      if (creditedAmount <= 0 && commissionDeducted <= 0) {
        await creditDoc.reference.set({
          'reversed': true,
          'reversedAt': FieldValue.serverTimestamp(),
          'reversalReason': 'dispute_client_wins',
          'disputeId': disputeId,
        }, SetOptions(merge: true));
        return true;
      }

      final bb = (creditData['balanceBefore'] as num?)?.toDouble();
      final ba = (creditData['balanceAfter'] as num?)?.toDouble();
      final wb = (creditData['withdrawableEarningsBefore'] as num?)?.toDouble();
      final wa = (creditData['withdrawableEarningsAfter'] as num?)?.toDouble();
      final pm = creditData['paymentMethod']?.toString();
      final wasWithdrawable = creditData['withdrawalEligible'] == true ||
          _isWithdrawablePaymentMethod(pm);

      double reverseBalance = 0;
      double reverseWithdrawable = 0;
      if (bb != null && ba != null) reverseBalance = ba - bb;
      if (wb != null && wa != null) reverseWithdrawable = wa - wb;
      if (reverseBalance == 0 && reverseWithdrawable == 0) {
        if (wasWithdrawable) {
          reverseWithdrawable = creditedAmount;
        } else {
          reverseBalance = creditedAmount;
        }
      }

      final creditsRef = firestore
          .collection(_driverCreditsCollection)
          .doc(driverId);

      await firestore.runTransaction((tx) async {
        final snap = await tx.get(creditsRef);
        final data = snap.data() ?? {};
        final balance = (data['balance'] as num?)?.toDouble() ?? 0.0;
        final commissionDue =
            (data['commissionDue'] as num?)?.toDouble() ?? 0.0;
        final withdrawable =
            (data['withdrawableEarnings'] as num?)?.toDouble() ?? 0.0;

        final nextWithdrawable = withdrawable - reverseWithdrawable;

        tx.set(creditsRef, {
          'driverId': driverId,
          'balance': balance - reverseBalance,
          'withdrawableEarnings':
              nextWithdrawable < 0 ? 0.0 : nextWithdrawable,
          'commissionDue': commissionDue + commissionDeducted,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        tx.set(creditDoc!.reference, {
          'reversed': true,
          'reversedAt': FieldValue.serverTimestamp(),
          'reversalReason': 'dispute_client_wins',
          'disputeId': disputeId,
        }, SetOptions(merge: true));

        final reversalRef = firestore.collection(_transactionsCollection).doc();
        tx.set(reversalRef, {
          'driverId': driverId,
          'type': 'ride_debit',
          'status': 'completed',
          'amount': -creditedAmount,
          'commissionRestored': commissionDeducted,
          'bookingId': bookingId,
          if (pm != null) 'paymentMethod': pm,
          'withdrawalEligible': wasWithdrawable,
          'linkedTransactionId': creditDoc.id,
          'disputeId': disputeId,
          'balanceReversed': reverseBalance,
          'withdrawableReversed': reverseWithdrawable,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
          'source': 'wallet_service',
        });
      });

      return true;
    } catch (e) {
      debugPrint('WalletService debitDriverWalletForDispute: $e');
      return false;
    }
  }
}

/// Solde opérationnel et gains retirables (champs distincts dans driverCredits).
class DriverWalletFunds {
  final double balance;
  final double withdrawableEarnings;

  const DriverWalletFunds({
    required this.balance,
    required this.withdrawableEarnings,
  });

  /// Total utilisable pour payer une commission à l'acceptation.
  /// Solde opérationnel strict: ne tient pas compte des gains retirables.
  double get operationalTotal => balance;
}

class CommissionDeductionResult {
  final double fromBalance;
  final double fromWithdrawable;
  final double newBalance;
  final double newWithdrawable;

  const CommissionDeductionResult({
    required this.fromBalance,
    required this.fromWithdrawable,
    required this.newBalance,
    required this.newWithdrawable,
  });
}
