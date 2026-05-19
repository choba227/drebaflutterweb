import 'package:cloud_firestore/cloud_firestore.dart';

/// Type de portefeuille
enum WalletType { client, driver, admin }

/// Portefeuille client - pour paiements wallet, promos, parrainage
class ClientWallet {
  final String clientId;
  final double balance;
  final DateTime? lastUpdated;

  const ClientWallet({
    required this.clientId,
    this.balance = 0.0,
    this.lastUpdated,
  });

  factory ClientWallet.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ClientWallet(
      clientId: doc.id,
      balance: (data['balance'] as num?)?.toDouble() ?? 0.0,
      lastUpdated: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'balance': balance,
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Portefeuille chauffeur - crédits pour accepter courses, gains
class DriverWallet {
  final String driverId;
  final double balance;
  final DateTime? lastUpdated;

  const DriverWallet({
    required this.driverId,
    this.balance = 0.0,
    this.lastUpdated,
  });

  factory DriverWallet.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return DriverWallet(
      driverId: doc.id,
      balance: (data['balance'] as num?)?.toDouble() ?? 0.0,
      lastUpdated: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'balance': balance,
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Commission admin - agrégée côté web
class AdminCommission {
  final double totalCommission;
  final double taxesCollected;
  final double drebaEarnings;
  final DateTime? lastUpdated;

  const AdminCommission({
    this.totalCommission = 0.0,
    this.taxesCollected = 0.0,
    this.drebaEarnings = 0.0,
    this.lastUpdated,
  });

  factory AdminCommission.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return AdminCommission(
      totalCommission:
          (data['totalCommission'] as num?)?.toDouble() ?? 0.0,
      taxesCollected: (data['taxesCollected'] as num?)?.toDouble() ?? 0.0,
      drebaEarnings: (data['drebaEarnings'] as num?)?.toDouble() ?? 0.0,
      lastUpdated: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}
