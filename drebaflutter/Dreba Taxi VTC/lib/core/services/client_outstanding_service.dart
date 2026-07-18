import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'wallet_service.dart';

/// Résultat d'un paiement anticipé de régularisation via portefeuille.
class OutstandingWalletPayResult {
  const OutstandingWalletPayResult({
    required this.success,
    required this.amount,
    this.errorMessage,
    this.insufficientBalance = false,
  });

  final bool success;
  final double amount;
  final String? errorMessage;
  final bool insufficientBalance;

  factory OutstandingWalletPayResult.none() =>
      const OutstandingWalletPayResult(success: true, amount: 0);

  factory OutstandingWalletPayResult.paid(double amount) =>
      OutstandingWalletPayResult(success: true, amount: amount);

  factory OutstandingWalletPayResult.insufficient({
    required double amount,
    required double balance,
  }) =>
      OutstandingWalletPayResult(
        success: false,
        amount: amount,
        insufficientBalance: true,
        errorMessage:
            'Solde insuffisant (${balance.toStringAsFixed(0)} FCFA) pour régler '
            '${amount.toStringAsFixed(0)} FCFA. Le montant restera ajouté '
            'automatiquement à la facture de votre prochaine course.',
      );

  factory OutstandingWalletPayResult.failed(String message) =>
      OutstandingWalletPayResult(
        success: false,
        amount: 0,
        errorMessage: message,
      );
}

/// Montants à régulariser (ex. frais d'annulation) — réglés sur la prochaine
/// facture course, ou immédiatement via portefeuille (bouton Payer).
class ClientOutstandingService {
  ClientOutstandingService._();

  static const String _walletsCollection = 'clientWallets';
  static const String _chargesCollection = 'clientOutstandingCharges';

  static Future<double> getOutstandingAmount(String clientId) async {
    if (clientId.isEmpty) return 0.0;
    try {
      final doc = await FirebaseFirestore.instance
          .collection(_walletsCollection)
          .doc(clientId)
          .get();
      return (doc.data()?['outstandingAmount'] as num?)?.toDouble() ?? 0.0;
    } catch (e) {
      debugPrint('ClientOutstandingService getOutstandingAmount: $e');
      return 0.0;
    }
  }

  /// Outstanding agrégé (UID + téléphone) — aligné sur le bandeau client.
  static Future<double> getOutstandingForSession({
    String? clientId,
    String? phoneE164,
  }) async {
    final snap = await WalletService.getClientWalletMerged(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    return snap.outstandingAmount;
  }

  static Stream<double> watchOutstandingAmount(String clientId) {
    if (clientId.isEmpty) return Stream.value(0.0);
    return FirebaseFirestore.instance
        .collection(_walletsCollection)
        .doc(clientId)
        .snapshots()
        .map(
          (d) => (d.data()?['outstandingAmount'] as num?)?.toDouble() ?? 0.0,
        );
  }

  /// Lignes en attente pour un seul clientId.
  static Future<List<Map<String, dynamic>>> getPendingCharges(
    String clientId,
  ) async {
    if (clientId.isEmpty) return [];
    try {
      final snap = await FirebaseFirestore.instance
          .collection(_chargesCollection)
          .where('clientId', isEqualTo: clientId)
          .where('status', isEqualTo: 'pending')
          .limit(50)
          .get();
      return _mapChargeDocs(snap.docs);
    } catch (e) {
      debugPrint('ClientOutstandingService getPendingCharges: $e');
      return [];
    }
  }

  /// Lignes pending sur tous les IDs connus de la session client.
  static Future<List<Map<String, dynamic>>> getPendingChargesForSession({
    String? clientId,
    String? phoneE164,
  }) async {
    await WalletService.prepareClientWalletSession(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    await reassignPendingChargesToCanonical(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    final ids = WalletService.clientWalletLookupIds(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    if (ids.isEmpty) return [];

    final rows = <Map<String, dynamic>>[];
    for (final id in ids) {
      rows.addAll(await getPendingCharges(id));
    }
    // Dédupliquer par id document.
    final byId = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      final id = row['id']?.toString();
      if (id == null || id.isEmpty) continue;
      byId[id] = row;
    }
    final deduped = byId.values.toList()
      ..sort((a, b) {
        final la = a['label']?.toString() ?? '';
        final lb = b['label']?.toString() ?? '';
        return la.compareTo(lb);
      });
    return deduped;
  }

  /// Charges déjà soldées par une réservation (ex. prépaiement wallet).
  static Future<List<Map<String, dynamic>>> getChargesSettledByBooking({
    required String settlementBookingId,
    String? clientId,
    String? phoneE164,
  }) async {
    if (settlementBookingId.isEmpty) return [];
    final ids = WalletService.clientWalletLookupIds(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    if (ids.isEmpty && clientId != null) ids.add(clientId);
    final rows = <Map<String, dynamic>>[];
    try {
      for (final id in ids) {
        final snap = await FirebaseFirestore.instance
            .collection(_chargesCollection)
            .where('clientId', isEqualTo: id)
            .where('settlementBookingId', isEqualTo: settlementBookingId)
            .where('status', isEqualTo: 'settled')
            .limit(50)
            .get();
        rows.addAll(_mapChargeDocs(snap.docs));
      }
    } catch (e) {
      debugPrint('ClientOutstandingService getChargesSettledByBooking: $e');
    }
    return rows;
  }

  static List<Map<String, dynamic>> _mapChargeDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    return docs.map((d) {
      final data = d.data();
      return {
        'id': d.id,
        'label': data['label']?.toString() ?? 'Montant à régulariser',
        'amount': (data['amount'] as num?)?.toDouble() ?? 0.0,
        'type': data['type']?.toString(),
        'sourceBookingId': data['sourceBookingId']?.toString(),
      };
    }).toList();
  }

  /// Réassigne les charges pending vers l'ID portefeuille canonique.
  static Future<void> reassignPendingChargesToCanonical({
    String? clientId,
    String? phoneE164,
  }) async {
    final canonical = WalletService.canonicalClientWalletId(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    if (canonical == null || canonical.isEmpty) return;
    final ids = WalletService.clientWalletLookupIds(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    final others = ids.where((id) => id != canonical).toList();
    if (others.isEmpty) return;

    try {
      final batch = FirebaseFirestore.instance.batch();
      var ops = 0;
      for (final otherId in others) {
        final snap = await FirebaseFirestore.instance
            .collection(_chargesCollection)
            .where('clientId', isEqualTo: otherId)
            .where('status', isEqualTo: 'pending')
            .limit(50)
            .get();
        for (final doc in snap.docs) {
          batch.update(doc.reference, {
            'clientId': canonical,
            'reassignedFrom': otherId,
            'reassignedAt': FieldValue.serverTimestamp(),
          });
          ops++;
        }
      }
      if (ops > 0) await batch.commit();
    } catch (e) {
      debugPrint(
        'ClientOutstandingService reassignPendingChargesToCanonical: $e',
      );
    }
  }

  /// Ajoute un montant à régulariser (utilisé quand le solde wallet est insuffisant).
  static Future<void> addOutstandingCharge({
    required String clientId,
    required double amount,
    required String label,
    String? sourceBookingId,
    String type = 'cancellation_fee',
    String? phoneE164,
  }) async {
    if (clientId.isEmpty || amount <= 0) return;
    try {
      await WalletService.prepareClientWalletSession(
        clientId: clientId,
        phoneE164: phoneE164,
      );
      final canonical =
          WalletService.canonicalClientWalletId(
            clientId: clientId,
            phoneE164: phoneE164,
          ) ??
          clientId;

      await FirebaseFirestore.instance.runTransaction((tx) async {
        final walletRef = FirebaseFirestore.instance
            .collection(_walletsCollection)
            .doc(canonical);
        final walletSnap = await tx.get(walletRef);
        final current =
            (walletSnap.data()?['outstandingAmount'] as num?)?.toDouble() ??
            0.0;
        tx.set(walletRef, {
          'outstandingAmount': current + amount,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        final chargeRef = FirebaseFirestore.instance
            .collection(_chargesCollection)
            .doc();
        tx.set(chargeRef, {
          'clientId': canonical,
          'amount': amount,
          'label': label,
          'type': type,
          if (sourceBookingId != null) 'sourceBookingId': sourceBookingId,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
        });
      });
    } catch (e) {
      debugPrint('ClientOutstandingService addOutstandingCharge: $e');
    }
  }

  /// Marque les lignes en attente comme réglées (un clientId).
  static Future<void> settleAllPendingForClient({
    required String clientId,
    required String settlementBookingId,
    String? invoiceId,
  }) async {
    await settleAllPendingForSession(
      clientId: clientId,
      settlementBookingId: settlementBookingId,
      invoiceId: invoiceId,
    );
  }

  /// Règle les outstanding sur tous les IDs session + remet les compteurs à 0.
  static Future<void> settleAllPendingForSession({
    String? clientId,
    String? phoneE164,
    required String settlementBookingId,
    String? invoiceId,
  }) async {
    if ((clientId == null || clientId.isEmpty) &&
        (phoneE164 == null || phoneE164.isEmpty)) {
      return;
    }
    try {
      await WalletService.prepareClientWalletSession(
        clientId: clientId,
        phoneE164: phoneE164,
      );
      await reassignPendingChargesToCanonical(
        clientId: clientId,
        phoneE164: phoneE164,
      );

      final ids = WalletService.clientWalletLookupIds(
        clientId: clientId,
        phoneE164: phoneE164,
      );
      if (ids.isEmpty) return;

      final batch = FirebaseFirestore.instance.batch();
      var hasChargeUpdates = false;
      for (final id in ids) {
        final pending = await FirebaseFirestore.instance
            .collection(_chargesCollection)
            .where('clientId', isEqualTo: id)
            .where('status', isEqualTo: 'pending')
            .get();
        for (final doc in pending.docs) {
          batch.update(doc.reference, {
            'status': 'settled',
            'settledAt': FieldValue.serverTimestamp(),
            'settlementBookingId': settlementBookingId,
            if (invoiceId != null) 'settlementInvoiceId': invoiceId,
          });
          hasChargeUpdates = true;
        }
        batch.set(
          FirebaseFirestore.instance.collection(_walletsCollection).doc(id),
          {
            'outstandingAmount': 0.0,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
      await batch.commit();
      if (!hasChargeUpdates) {
        debugPrint(
          'ClientOutstandingService: outstanding remis à 0 sans lignes pending '
          '(clientId=$clientId)',
        );
      }
    } catch (e) {
      debugPrint('ClientOutstandingService settleAllPendingForSession: $e');
    }
  }

  /// Paiement immédiat de la régularisation via portefeuille (bandeau « Payer »).
  static Future<OutstandingWalletPayResult> payOutstandingFromWallet({
    String? clientId,
    String? phoneE164,
  }) async {
    try {
      await WalletService.prepareClientWalletSession(
        clientId: clientId,
        phoneE164: phoneE164,
      );
      await reassignPendingChargesToCanonical(
        clientId: clientId,
        phoneE164: phoneE164,
      );

      final wallet = await WalletService.getClientWalletMerged(
        clientId: clientId,
        phoneE164: phoneE164,
      );
      final amount = wallet.outstandingAmount;
      if (amount <= 0) return OutstandingWalletPayResult.none();

      if (wallet.balance < amount) {
        return OutstandingWalletPayResult.insufficient(
          amount: amount,
          balance: wallet.balance,
        );
      }

      final canonical =
          WalletService.canonicalClientWalletId(
            clientId: clientId,
            phoneE164: phoneE164,
          ) ??
          clientId;
      if (canonical == null || canonical.isEmpty) {
        return OutstandingWalletPayResult.failed(
          'Compte portefeuille introuvable.',
        );
      }

      final settlementId =
          'outstanding_pay_${DateTime.now().millisecondsSinceEpoch}';
      final debited = await WalletService.debitClientWallet(
        clientId: canonical,
        amount: amount,
        bookingId: settlementId,
        description:
            'Régularisation annulation (${amount.toStringAsFixed(0)} F)',
      );
      if (!debited) {
        return OutstandingWalletPayResult.insufficient(
          amount: amount,
          balance: wallet.balance,
        );
      }

      await settleAllPendingForSession(
        clientId: clientId,
        phoneE164: phoneE164,
        settlementBookingId: settlementId,
      );
      return OutstandingWalletPayResult.paid(amount);
    } catch (e) {
      debugPrint('ClientOutstandingService payOutstandingFromWallet: $e');
      return OutstandingWalletPayResult.failed(
        'Impossible de payer la régularisation. Réessayez.',
      );
    }
  }

  /// Réouvre les lignes soldées par une réservation (ex. annulation après prépaiement).
  static Future<void> reopenChargesSettledByBooking({
    required String clientId,
    required String settlementBookingId,
    String? phoneE164,
  }) async {
    if (clientId.isEmpty || settlementBookingId.isEmpty) return;
    try {
      final ids = WalletService.clientWalletLookupIds(
        clientId: clientId,
        phoneE164: phoneE164,
      );
      if (ids.isEmpty) ids.add(clientId);

      var reopenedTotal = 0.0;
      final batch = FirebaseFirestore.instance.batch();
      for (final id in ids) {
        final settled = await FirebaseFirestore.instance
            .collection(_chargesCollection)
            .where('clientId', isEqualTo: id)
            .where('settlementBookingId', isEqualTo: settlementBookingId)
            .where('status', isEqualTo: 'settled')
            .get();
        for (final doc in settled.docs) {
          reopenedTotal += (doc.data()['amount'] as num?)?.toDouble() ?? 0.0;
          batch.update(doc.reference, {
            'status': 'pending',
            'settledAt': FieldValue.delete(),
            'settlementBookingId': FieldValue.delete(),
            'settlementInvoiceId': FieldValue.delete(),
          });
        }
      }
      if (reopenedTotal <= 0) return;

      final canonical =
          WalletService.canonicalClientWalletId(
            clientId: clientId,
            phoneE164: phoneE164,
          ) ??
          clientId;
      final walletRef = FirebaseFirestore.instance
          .collection(_walletsCollection)
          .doc(canonical);
      final walletSnap = await walletRef.get();
      final current =
          (walletSnap.data()?['outstandingAmount'] as num?)?.toDouble() ?? 0.0;
      batch.set(walletRef, {
        'outstandingAmount': current + reopenedTotal,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await batch.commit();
    } catch (e) {
      debugPrint(
        'ClientOutstandingService reopenChargesSettledByBooking: $e',
      );
    }
  }
}
