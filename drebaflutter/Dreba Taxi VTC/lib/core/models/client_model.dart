import 'package:cloud_firestore/cloud_firestore.dart';

class Client {
  final String clientId;
  final String phone;
  final String firstName;
  final String lastName;
  final String? email;
  /// Hash SHA-256 du mot de passe local (connexion par numéro). Champ Firestore : `pinHash`.
  final String pinHash;
  final String? profilePhotoUrl;
  final String? firebaseUid;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? referralCode;
  final String? referredByClientId;
  final int referralInvites;
  final int referralConversions;
  final double referralRewardsTotal;
  final bool isBlocked;
  final String? blockReason;
  final String? blockMessage;
  final Map<String, dynamic>? blockMeta;

  Client({
    required this.clientId,
    required this.phone,
    required this.firstName,
    required this.lastName,
    this.email,
    required this.pinHash,
    this.profilePhotoUrl,
    this.firebaseUid,
    this.createdAt,
    this.updatedAt,
    this.referralCode,
    this.referredByClientId,
    this.referralInvites = 0,
    this.referralConversions = 0,
    this.referralRewardsTotal = 0,
    this.isBlocked = false,
    this.blockReason,
    this.blockMessage,
    this.blockMeta,
  });

  static ({String firstName, String lastName}) _parseNameFields(
    Map<String, dynamic> data,
  ) {
    var firstName = (data['firstName'] ?? '').toString().trim();
    var lastName = (data['lastName'] ?? '').toString().trim();

    if (firstName.isEmpty && lastName.isEmpty) {
      final legacy = (data['name'] ?? data['fullName'] ?? data['displayName'] ?? '')
          .toString()
          .trim();
      if (legacy.isNotEmpty) {
        final parts = legacy.split(RegExp(r'\s+'));
        firstName = parts.first;
        lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
      }
    } else if (lastName.isEmpty && firstName.contains(' ')) {
      final parts = firstName.split(RegExp(r'\s+'));
      firstName = parts.first;
      lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    }

    return (firstName: firstName, lastName: lastName);
  }

  factory Client.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final fallbackId = doc.id.isNotEmpty ? doc.id : 'client_${doc.id}';
    final rawClientId = data['clientId']?.toString().trim();
    final clientId = (rawClientId != null && rawClientId.isNotEmpty) ? rawClientId : fallbackId;
    final names = _parseNameFields(data);
    return Client(
      clientId: clientId,
      phone: data['phone']?.toString() ?? '',
      firstName: names.firstName,
      lastName: names.lastName,
      email: data['email']?.toString(),
      pinHash: data['pinHash']?.toString() ?? '',
      profilePhotoUrl: data['profilePhotoUrl']?.toString() ?? data['profilePhoto']?.toString(),
      firebaseUid: data['firebaseUid']?.toString(),
      createdAt: (data['createdAt'] is Timestamp) ? (data['createdAt'] as Timestamp).toDate() : null,
      updatedAt: (data['updatedAt'] is Timestamp) ? (data['updatedAt'] as Timestamp).toDate() : null,
      referralCode: data['referralCode']?.toString(),
      referredByClientId: data['referredByClientId']?.toString(),
      referralInvites: (data['referralInvites'] as num?)?.toInt() ?? 0,
      referralConversions: (data['referralConversions'] as num?)?.toInt() ?? 0,
      referralRewardsTotal: (data['referralRewardsTotal'] as num?)?.toDouble() ?? 0.0,
      isBlocked: data['isBlocked'] == true,
      blockReason: data['blockReason']?.toString(),
      blockMessage: data['blockMessage']?.toString(),
      blockMeta: data['blockMeta'] is Map
          ? Map<String, dynamic>.from(data['blockMeta'] as Map)
          : null,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'clientId': clientId,
      'phone': phone,
      'firstName': firstName,
      'lastName': lastName,
      if (email != null) 'email': email,
      'pinHash': pinHash,
      if (profilePhotoUrl != null) 'profilePhotoUrl': profilePhotoUrl,
      if (firebaseUid != null) 'firebaseUid': firebaseUid,
      if (referralCode != null) 'referralCode': referralCode,
      if (referredByClientId != null) 'referredByClientId': referredByClientId,
      'referralInvites': referralInvites,
      'referralConversions': referralConversions,
      'referralRewardsTotal': referralRewardsTotal,
      'createdAt': createdAt ?? FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  String get fullName => '$firstName $lastName';
}
