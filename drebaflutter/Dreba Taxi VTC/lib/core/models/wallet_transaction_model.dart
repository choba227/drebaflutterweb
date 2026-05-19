import 'package:cloud_firestore/cloud_firestore.dart';

/// Transaction portefeuille client (walletTransactions).
class WalletTransaction {
  final String id;
  final String clientId;
  final String type; // debit, credit
  final double amount;
  final String? bookingId;
  final String description;
  final DateTime? timestamp;

  const WalletTransaction({
    required this.id,
    required this.clientId,
    required this.type,
    required this.amount,
    this.bookingId,
    required this.description,
    this.timestamp,
  });

  factory WalletTransaction.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final ts = data['timestamp'];
    return WalletTransaction(
      id: doc.id,
      clientId: data['clientId']?.toString() ?? '',
      type: data['type']?.toString() ?? 'unknown',
      amount: (data['amount'] is num)
          ? (data['amount'] as num).toDouble()
          : 0.0,
      bookingId: data['bookingId']?.toString(),
      description: data['description']?.toString() ?? '',
      timestamp: ts is Timestamp ? ts.toDate() : null,
    );
  }

  bool get isDebit => amount < 0 || type == 'debit';
}
