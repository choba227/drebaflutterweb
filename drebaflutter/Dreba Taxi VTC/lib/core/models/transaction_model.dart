import 'package:cloud_firestore/cloud_firestore.dart';

class Transaction {
  final String? transactionId;
  final String driverId;
  final String type; // recharge, commission, withdrawal
  final double amount;
  /// Montant brut course (avant déduction commission), si applicable.
  final double? grossAmount;
  final String? paymentMethod; // nita, amana, orange, airtel
  final String? transactionCode;
  final String status; // pending, completed, failed
  final bool? autoValidated;
  final bool? isPreGenerated;
  final String? rawInput;
  final Map<String, dynamic>? securityMetadata;
  final double? confidence;
  final DateTime? timestamp;
  final DateTime? createdAt;
  /// Solde portefeuille avant l'opération (retrait, recharge, etc.).
  final double? balanceBefore;
  /// Solde portefeuille après l'opération.
  final double? balanceAfter;
  /// Gains retirables avant l'opération (chauffeur).
  final double? withdrawableBefore;
  /// Gains retirables après l'opération (chauffeur).
  final double? withdrawableAfter;
  /// Identifiant course liée.
  final String? bookingId;
  /// Lien vers `driverWithdrawals/{id}` (retraits).
  final String? withdrawalId;

  Transaction({
    this.transactionId,
    required this.driverId,
    required this.type,
    required this.amount,
    this.grossAmount,
    this.paymentMethod,
    this.transactionCode,
    this.status = 'pending',
    this.autoValidated,
    this.isPreGenerated,
    this.rawInput,
    this.securityMetadata,
    this.confidence,
    this.timestamp,
    this.createdAt,
    this.balanceBefore,
    this.balanceAfter,
    this.withdrawableBefore,
    this.withdrawableAfter,
    this.bookingId,
    this.withdrawalId,
  });

  factory Transaction.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final ts = data['timestamp'];
    final created = data['createdAt'];
    return Transaction(
      transactionId: doc.id,
      driverId: data['driverId']?.toString() ?? '',
      type: data['type']?.toString() ?? 'unknown',
      amount: (data['amount'] is num) ? (data['amount'] as num).toDouble() : 0.0,
      grossAmount: (data['grossAmount'] is num)
          ? (data['grossAmount'] as num).toDouble()
          : null,
      paymentMethod: data['paymentMethod']?.toString(),
      transactionCode: data['transactionCode']?.toString(),
      status: data['status']?.toString() ?? 'pending',
      autoValidated: data['autoValidated'] as bool?,
      isPreGenerated: data['isPreGenerated'] as bool?,
      rawInput: data['rawInput']?.toString(),
      securityMetadata: data['securityMetadata'] is Map<String, dynamic> ? data['securityMetadata'] as Map<String, dynamic> : null,
      confidence: (data['confidence'] is num) ? (data['confidence'] as num).toDouble() : null,
      timestamp: ts is Timestamp ? ts.toDate() : null,
      createdAt: created is Timestamp ? created.toDate() : null,
      balanceBefore: (data['balanceBefore'] is num) ? (data['balanceBefore'] as num).toDouble() : null,
      balanceAfter: (data['balanceAfter'] is num) ? (data['balanceAfter'] as num).toDouble() : null,
      withdrawableBefore: (data['withdrawableBefore'] is num)
          ? (data['withdrawableBefore'] as num).toDouble()
          : (data['withdrawableEarningsBefore'] is num)
              ? (data['withdrawableEarningsBefore'] as num).toDouble()
              : null,
      withdrawableAfter: (data['withdrawableAfter'] is num)
          ? (data['withdrawableAfter'] as num).toDouble()
          : (data['withdrawableEarningsAfter'] is num)
              ? (data['withdrawableEarningsAfter'] as num).toDouble()
              : null,
      bookingId: data['bookingId']?.toString(),
      withdrawalId: data['withdrawalId']?.toString(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'driverId': driverId,
      'type': type,
      'amount': amount,
      if (paymentMethod != null) 'paymentMethod': paymentMethod,
      if (transactionCode != null) 'transactionCode': transactionCode,
      'status': status,
      if (autoValidated != null) 'autoValidated': autoValidated,
      if (isPreGenerated != null) 'isPreGenerated': isPreGenerated,
      if (rawInput != null) 'rawInput': rawInput,
      if (securityMetadata != null) 'securityMetadata': securityMetadata,
      if (confidence != null) 'confidence': confidence,
      'timestamp': timestamp != null
          ? Timestamp.fromDate(timestamp!)
          : FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      if (balanceBefore != null) 'balanceBefore': balanceBefore,
      if (balanceAfter != null) 'balanceAfter': balanceAfter,
      if (withdrawableBefore != null) 'withdrawableBefore': withdrawableBefore,
      if (withdrawableAfter != null) 'withdrawableAfter': withdrawableAfter,
      if (bookingId != null) 'bookingId': bookingId,
      if (withdrawalId != null) 'withdrawalId': withdrawalId,
    };
  }
}
