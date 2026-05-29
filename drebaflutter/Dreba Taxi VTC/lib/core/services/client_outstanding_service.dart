import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Montants à régulariser (ex. frais d'annulation) — réglés sur la prochaine facture course.
/// Plus de solde négatif / blocage « dette » : tout est visible sur la facture.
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

  static Stream<double> watchOutstandingAmount(String clientId) {
    if (clientId.isEmpty) return Stream.value(0.0);
    return FirebaseFirestore.instance
        .collection(_walletsCollection)
        .doc(clientId)
        .snapshots()
        .map((d) => (d.data()?['outstandingAmount'] as num?)?.toDouble() ?? 0.0);
  }

  /// Lignes en attente (affichage facture / admin).
  static Future<List<Map<String, dynamic>>> getPendingCharges(
      String clientId) async {
    if (clientId.isEmpty) return [];
    try {
      final snap = await FirebaseFirestore.instance
          .collection(_chargesCollection)
          .where('clientId', isEqualTo: clientId)
          .where('status', isEqualTo: 'pending')
          .limit(50)
          .get();
      final rows = snap.docs.map((d) {
        final data = d.data();
        return {
          'id': d.id,
          'label': data['label']?.toString() ?? 'Montant à régulariser',
          'amount': (data['amount'] as num?)?.toDouble() ?? 0.0,
          'type': data['type']?.toString(),
          'sourceBookingId': data['sourceBookingId']?.toString(),
        };
      }).toList();
      rows.sort((a, b) {
        final la = a['label']?.toString() ?? '';
        final lb = b['label']?.toString() ?? '';
        return la.compareTo(lb);
      });
      return rows;
    } catch (e) {
      debugPrint('ClientOutstandingService getPendingCharges: $e');
      return [];
    }
  }

  /// Ajoute un montant à régulariser (pas de débit immédiat du portefeuille).
  static Future<void> addOutstandingCharge({
    required String clientId,
    required double amount,
    required String label,
    String? sourceBookingId,
    String type = 'cancellation_fee',
  }) async {
    if (clientId.isEmpty || amount <= 0) return;
    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final walletRef =
            FirebaseFirestore.instance.collection(_walletsCollection).doc(clientId);
        final walletSnap = await tx.get(walletRef);
        final current =
            (walletSnap.data()?['outstandingAmount'] as num?)?.toDouble() ?? 0.0;
        tx.set(
          walletRef,
          {
            'outstandingAmount': current + amount,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        final chargeRef =
            FirebaseFirestore.instance.collection(_chargesCollection).doc();
        tx.set(chargeRef, {
          'clientId': clientId,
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

  /// Marque les lignes en attente comme réglées après paiement d'une course.
  static Future<void> settleAllPendingForClient({
    required String clientId,
    required String settlementBookingId,
    String? invoiceId,
  }) async {
    if (clientId.isEmpty) return;
    try {
      final pending = await FirebaseFirestore.instance
          .collection(_chargesCollection)
          .where('clientId', isEqualTo: clientId)
          .where('status', isEqualTo: 'pending')
          .get();
      if (pending.docs.isEmpty) {
        await FirebaseFirestore.instance
            .collection(_walletsCollection)
            .doc(clientId)
            .set({
          'outstandingAmount': 0.0,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        return;
      }
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in pending.docs) {
        batch.update(doc.reference, {
          'status': 'settled',
          'settledAt': FieldValue.serverTimestamp(),
          'settlementBookingId': settlementBookingId,
          if (invoiceId != null) 'settlementInvoiceId': invoiceId,
        });
      }
      batch.set(
        FirebaseFirestore.instance.collection(_walletsCollection).doc(clientId),
        {
          'outstandingAmount': 0.0,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      await batch.commit();
    } catch (e) {
      debugPrint('ClientOutstandingService settleAllPendingForClient: $e');
    }
  }
}
