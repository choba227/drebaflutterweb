import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Service de Sécurité Financière
class FinancialSecurityService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Crée un contrat financier électronique (verrouille le prix)
  Future<String> createFinancialContract({
    required String bookingId,
    required String clientId,
    required String driverId,
    required double agreedPrice,
  }) async {
    if (bookingId.isEmpty || clientId.isEmpty || driverId.isEmpty) {
      throw Exception('Paramètres manquants pour créer le contrat');
    }

    // Générer hash du contrat
    final contractHash = _generateContractHash(bookingId, agreedPrice, clientId, driverId);
    
    final contract = {
      'bookingId': bookingId,
      'clientId': clientId,
      'driverId': driverId,
      'agreedPrice': agreedPrice,
      'contractHash': contractHash,
      'signedAt': FieldValue.serverTimestamp(),
      'immutable': true,
      'status': 'active',
    };

    try {
      // Créer le contrat
      await _firestore.collection('financialContracts').add(contract);
      
      // Verrouiller le prix dans le booking
      await _firestore.collection('bookings').doc(bookingId).update({
        'lockedPrice': agreedPrice,
        'priceLockedAt': FieldValue.serverTimestamp(),
        'contractHash': contractHash,
      });

      // Log de sécurité
      await _logFinancialEvent(bookingId, 'contract_created', {
        'contractHash': contractHash,
        'agreedPrice': agreedPrice,
      });

      debugPrint('✅ Contrat financier créé: $contractHash');
      return contractHash;
    } catch (error) {
      debugPrint('❌ Erreur création contrat: $error');
      rethrow;
    }
  }

  /// Génère un hash SHA-256 du contrat
  String _generateContractHash(String bookingId, double price, String clientId, String driverId) {
    final data = '$bookingId-$price-$clientId-$driverId-${DateTime.now().millisecondsSinceEpoch}';
    final bytes = utf8.encode(data);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Vérifie si un changement de prix est autorisé
  Future<Map<String, dynamic>> verifyPriceChange(String bookingId, double newPrice) async {
    try {
      final contract = await _firestore
          .collection('financialContracts')
          .where('bookingId', isEqualTo: bookingId)
          .where('status', isEqualTo: 'active')
          .limit(1)
          .get();
      
      if (contract.docs.isEmpty) {
        return {'allowed': true, 'reason': 'Aucun contrat trouvé'};
      }
      
      final contractData = contract.docs[0].data();
      final agreedPrice = (contractData['agreedPrice'] as num?)?.toDouble() ?? 0.0;
      
      if ((agreedPrice - newPrice).abs() > 0.01) {
        // Alerte de tentative de modification de prix
        await _firestore.collection('fraudAlerts').add({
          'type': 'price_modification_attempt',
          'bookingId': bookingId,
          'originalPrice': agreedPrice,
          'attemptedPrice': newPrice,
          'severity': 'high',
          'createdAt': FieldValue.serverTimestamp(),
        });
        
        // Notifier l'admin
        await _firestore.collection('adminNotifications').add({
          'type': 'fraud_alert',
          'title': '⚠️ Tentative de fraude',
          'message': 'Tentative de modification de prix détectée. Booking: $bookingId',
          'bookingId': bookingId,
          'originalPrice': agreedPrice,
          'attemptedPrice': newPrice,
          'priority': 'high',
          'createdAt': FieldValue.serverTimestamp(),
          'read': false,
        });

        await _logFinancialEvent(bookingId, 'price_change_attempt', {
          'originalPrice': agreedPrice,
          'attemptedPrice': newPrice,
        });

        // Notifier l'admin
        await _firestore.collection('adminNotifications').add({
          'type': 'fraud_alert',
          'title': '⚠️ Tentative de fraude',
          'message': 'Tentative de modification de prix détectée. Booking: $bookingId',
          'bookingId': bookingId,
          'originalPrice': agreedPrice,
          'attemptedPrice': newPrice,
          'priority': 'high',
          'createdAt': FieldValue.serverTimestamp(),
          'read': false,
        });

        return {
          'allowed': false,
          'reason': 'Le prix ne peut pas être modifié après acceptation',
          'originalPrice': agreedPrice,
        };
      }

      return {'allowed': true, 'originalPrice': agreedPrice};
    } catch (error) {
      debugPrint('❌ Erreur vérification changement prix: $error');
      return {'allowed': false, 'reason': 'Erreur lors de la vérification'};
    }
  }

  /// Détecte les annulations suspectes (même client/chauffeur plusieurs fois)
  Future<void> detectSuspiciousCancellation({
    required String bookingId,
    required String driverId,
    required String clientId,
  }) async {
    try {
      final sevenDaysAgo = DateTime.now().subtract(const Duration(days: 7));

      // Vérifier annulations récentes entre même client/chauffeur
      final recentCancellations = await _firestore
          .collection('bookings')
          .where('driverId', isEqualTo: driverId)
          .where('clientId', isEqualTo: clientId)
          .where('status', isEqualTo: 'cancelled')
          .where('cancelledAt', isGreaterThanOrEqualTo: Timestamp.fromDate(sevenDaysAgo))
          .get();

      if (recentCancellations.docs.length >= 3) {
        // Pattern suspect détecté
        await _firestore.collection('fraudAlerts').add({
          'type': 'suspicious_cancellation_pattern',
          'driverId': driverId,
          'clientId': clientId,
          'bookingId': bookingId,
          'cancellationCount': recentCancellations.docs.length,
          'severity': 'high',
          'message': 'Pattern suspect: ${recentCancellations.docs.length} annulations entre même client/chauffeur en 7 jours',
          'createdAt': FieldValue.serverTimestamp(),
        });

        // Notifier admin
        await _firestore.collection('adminNotifications').add({
          'type': 'fraud_alert',
          'title': '⚠️ Pattern suspect détecté',
          'message': '${recentCancellations.docs.length} annulations entre le même client et chauffeur en 7 jours',
          'category': 'suspicious_cancellation',
          'driverId': driverId,
          'clientId': clientId,
          'bookingId': bookingId,
          'details': {
            'cancellationCount': recentCancellations.docs.length,
            'pattern': 'multiple_cancellations_same_pair',
          },
          'priority': 'high',
          'createdAt': FieldValue.serverTimestamp(),
          'read': false,
        });

        await _logFinancialEvent(bookingId, 'suspicious_cancellation_detected', {
          'cancellationCount': recentCancellations.docs.length,
        });
      }
    } catch (error) {
      debugPrint('❌ Erreur détection annulation suspecte: $error');
    }
  }

  /// Crée une garantie de paiement pour le chauffeur
  Future<void> createPaymentGuarantee({
    required String bookingId,
    required String clientId,
    required String driverId,
    required double amount,
  }) async {
    try {
      final guarantee = {
        'bookingId': bookingId,
        'clientId': clientId,
        'driverId': driverId,
        'amount': amount,
        'status': 'active',
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(DateTime.now().add(const Duration(hours: 24))),
      };

      await _firestore.collection('paymentGuarantees').add(guarantee);
      debugPrint('✅ Garantie de paiement créée pour booking: $bookingId');
    } catch (error) {
      debugPrint('❌ Erreur création garantie: $error');
      rethrow;
    }
  }

  /// Libère une garantie de paiement (course terminée et payée)
  Future<void> releasePaymentGuarantee(String bookingId) async {
    try {
      final guarantee = await _firestore
          .collection('paymentGuarantees')
          .where('bookingId', isEqualTo: bookingId)
          .where('status', isEqualTo: 'active')
          .limit(1)
          .get();

      if (guarantee.docs.isNotEmpty) {
        await guarantee.docs[0].reference.update({
          'status': 'released',
          'releasedAt': FieldValue.serverTimestamp(),
        });
        debugPrint('✅ Garantie libérée pour booking: $bookingId');
      }
    } catch (error) {
      debugPrint('❌ Erreur libération garantie: $error');
    }
  }

  /// Enregistre un événement financier dans les logs
  Future<void> _logFinancialEvent(
    String bookingId,
    String eventType,
    Map<String, dynamic> details,
  ) async {
    try {
      await _firestore.collection('financialLogs').add({
        'bookingId': bookingId,
        'eventType': eventType,
        'details': details,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('❌ Erreur log financier: $error');
    }
  }
}
