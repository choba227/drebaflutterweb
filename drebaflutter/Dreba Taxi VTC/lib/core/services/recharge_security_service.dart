import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:crypto/crypto.dart';

/// Service de Sécurité des Recharges
class RechargeSecurityService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Calcule le hash SHA-256 d'une image
  Future<String> calculateImageHash(Uint8List imageBytes) async {
    final digest = sha256.convert(imageBytes);
    return digest.toString();
  }

  /// Vérifie si un reçu (image) est unique
  Future<Map<String, dynamic>> verifyReceiptUnique({
    required String imageHash,
    required String userId,
    required String userType,
  }) async {
    try {
      // Vérifier si hash déjà utilisé
      final existingReceipt = await _firestore
          .collection('rechargeReceipts')
          .where('imageHash', isEqualTo: imageHash)
          .where('status', whereIn: ['verified', 'pending'])
          .limit(1)
          .get();

      if (existingReceipt.docs.isNotEmpty) {
        final existing = existingReceipt.docs[0].data();
        final existingUserId = userType == 'client' 
            ? existing['clientId'] 
            : existing['driverId'];
        
        if (existingUserId != userId) {
          // Blacklist ce hash - tentative de fraude
          await _firestore.collection('rechargeBlacklist').add({
            'type': 'hash',
            'value': imageHash,
            'reason': 'Duplicate receipt image - different user',
            'reportedBy': userId,
            'createdAt': FieldValue.serverTimestamp(),
            'active': true,
          });

          // Alerte admin
          await _firestore.collection('adminNotifications').add({
            'type': 'fraud_attempt',
            'title': '⚠️ Tentative de fraude',
            'message': 'Tentative de réutilisation de reçu détectée',
            'category': 'duplicate_receipt',
            'userId': userId,
            'priority': 'high',
            'read': false,
            'imageHash': imageHash,
            'existingUserId': existingUserId,
            'createdAt': FieldValue.serverTimestamp(),
          });

          return {
            'unique': false,
            'reason': 'Cette image de reçu a déjà été utilisée par un autre utilisateur',
          };
        } else {
          return {
            'unique': false,
            'reason': 'Vous avez déjà soumis ce reçu',
          };
        }
      }

      // Vérifier si hash dans blacklist
      final blacklistCheck = await _firestore
          .collection('rechargeBlacklist')
          .where('type', isEqualTo: 'hash')
          .where('value', isEqualTo: imageHash)
          .where('active', isEqualTo: true)
          .limit(1)
          .get();

      if (blacklistCheck.docs.isNotEmpty) {
        return {
          'unique': false,
          'reason': 'Ce reçu a été signalé comme frauduleux',
        };
      }

      return {'unique': true, 'imageHash': imageHash};
    } catch (error) {
      debugPrint('❌ Erreur vérification unicité reçu: $error');
      return {'unique': false, 'reason': 'Erreur lors de la vérification du reçu'};
    }
  }

  /// Vérifie si un code de recharge est unique
  Future<Map<String, dynamic>> verifyCodeUnique({
    required String code,
    required String userId,
    required String userType,
  }) async {
    try {
      // Normaliser le code (majuscules, espaces supprimés)
      final normalizedCode = code.toUpperCase().replaceAll(RegExp(r'\s+'), '');

      // Vérifier si code déjà utilisé
      final existingCode = await _firestore
          .collection('rechargeCodes')
          .where('code', isEqualTo: normalizedCode)
          .where('status', whereIn: ['used', 'pending'])
          .limit(1)
          .get();

      if (existingCode.docs.isNotEmpty) {
        final existing = existingCode.docs[0].data();
        final existingUserId = userType == 'client' 
            ? existing['clientId'] 
            : existing['driverId'];
        
        if (existingUserId != userId) {
          // Blacklist ce code
          await _firestore.collection('rechargeBlacklist').add({
            'type': 'code',
            'value': normalizedCode,
            'reason': 'Duplicate code - different user',
            'reportedBy': userId,
            'createdAt': FieldValue.serverTimestamp(),
            'active': true,
          });

          // Alerte admin
          await _firestore.collection('adminNotifications').add({
            'type': 'fraud_attempt',
            'title': '⚠️ Tentative de fraude',
            'message': 'Tentative de réutilisation de code de transaction détectée',
            'category': 'duplicate_code',
            'userId': userId,
            'priority': 'high',
            'read': false,
            'code': normalizedCode,
            'existingUserId': existingUserId,
            'createdAt': FieldValue.serverTimestamp(),
          });

          return {
            'unique': false,
            'reason': 'Ce code a déjà été utilisé par un autre utilisateur',
          };
        } else {
          return {
            'unique': false,
            'reason': 'Vous avez déjà utilisé ce code',
          };
        }
      }

      // Vérifier si code dans blacklist
      final blacklistCheck = await _firestore
          .collection('rechargeBlacklist')
          .where('type', isEqualTo: 'code')
          .where('value', isEqualTo: normalizedCode)
          .where('active', isEqualTo: true)
          .limit(1)
          .get();

      if (blacklistCheck.docs.isNotEmpty) {
        return {
          'unique': false,
          'reason': 'Ce code a été signalé comme frauduleux',
        };
      }

      return {'unique': true};
    } catch (error) {
      debugPrint('❌ Erreur vérification unicité code: $error');
      return {'unique': false, 'reason': 'Erreur lors de la vérification du code'};
    }
  }

  /// Vérifie les limites de taux (rate limiting).
  /// Les codes pré-générés admin (DREBA) ne sont pas soumis à cette limite.
  Future<Map<String, dynamic>> checkRateLimit({
    required String userId,
    required String userType,
    bool skipForPreGeneratedCode = false,
  }) async {
    if (skipForPreGeneratedCode) {
      return {'allowed': true};
    }

    try {
      final now = DateTime.now();
      final oneHourAgo = now.subtract(const Duration(hours: 1));
      final oneDayAgo = now.subtract(const Duration(days: 1));

      final collection =
          userType == 'client' ? 'clientTransactions' : 'transactions';
      final userField = userType == 'client' ? 'clientId' : 'driverId';

      // Limite par heure : 5 recharges
      final hourlyRecharges = await _firestore
          .collection(collection)
          .where(userField, isEqualTo: userId)
          .where('type', isEqualTo: 'recharge')
          .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(oneHourAgo))
          .get();

      if (hourlyRecharges.docs.length >= 5) {
        return {
          'allowed': false,
          'reason':
              'Limite de 5 recharges par heure atteinte. Veuillez réessayer plus tard.',
        };
      }

      // Limite par jour : 500 000 FCFA
      final dailyRecharges = await _firestore
          .collection(collection)
          .where(userField, isEqualTo: userId)
          .where('type', isEqualTo: 'recharge')
          .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(oneDayAgo))
          .get();

      double dailyTotal = 0;
      for (final doc in dailyRecharges.docs) {
        dailyTotal += (doc.data()['amount'] as num?)?.toDouble() ?? 0.0;
      }

      if (dailyTotal >= 500000) {
        return {
          'allowed': false,
          'reason':
              'Limite de 500 000 FCFA par jour atteinte. Veuillez réessayer demain.',
        };
      }

      return {'allowed': true};
    } catch (error) {
      debugPrint('❌ Erreur vérification rate limit: $error');
      return {
        'allowed': false,
        'reason': 'Erreur lors de la vérification des limites',
      };
    }
  }
}
