import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Service de Partage de Trajet - Sécurité Anti-Kidnapping
/// Permet aux clients de partager leur trajet en temps réel avec des contacts de confiance
class RideSharingService {
  final FirebaseFirestore _firestore;

  RideSharingService() : _firestore = FirebaseFirestore.instance;

  /// Crée un partage de trajet pour une réservation
  Future<Map<String, dynamic>> createRideShare({
    required String bookingId,
    required String clientId,
    required List<Map<String, String>> contacts,
  }) async {
    if (bookingId.isEmpty || clientId.isEmpty) {
      throw Exception('Paramètres manquants pour créer le partage de trajet');
    }

    final shareCode = _generateShareCode();
    final activeUntil = DateTime.now().add(const Duration(hours: 2));

    final shareData = {
      'bookingId': bookingId,
      'clientId': clientId,
      'shareCode': shareCode,
      'sharedWith': contacts.map((c) => {
            'name': c['name'] ?? 'Contact',
            'phone': c['phone'] ?? '',
            'notified': false,
            'notifiedAt': null,
          }).toList(),
      'activeUntil': Timestamp.fromDate(activeUntil),
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'active',
    };

    try {
      final shareRef = await _firestore.collection('rideSharing').add(shareData);
      
      // Notifier les contacts si présents (SMS/WhatsApp optionnel avec API tierce)
      if (contacts.isNotEmpty) {
        await _notifyContacts(contacts, shareCode, bookingId);
        await shareRef.update({
          'sharedWith': contacts.map((c) => {
                'name': c['name'] ?? 'Contact',
                'phone': c['phone'] ?? '',
                'notified': true,
                'notifiedAt': FieldValue.serverTimestamp(),
              }).toList(),
        });
      }

      debugPrint('✅ Partage de trajet créé: ${shareRef.id}');
      return {'shareId': shareRef.id, 'shareCode': shareCode};
    } catch (error) {
      debugPrint('❌ Erreur création partage trajet: $error');
      rethrow;
    }
  }

  /// Génère un code de partage unique (6 caractères alphanumériques, imprévisible)
  String _generateShareCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();
  }

  /// Notifie les contacts par SMS/WhatsApp
  Future<void> _notifyContacts(
    List<Map<String, String>> contacts,
    String shareCode,
    String bookingId,
  ) async {
    // Enregistrer les notifications dans Firestore
    for (final contact in contacts) {
      try {
        await _firestore.collection('rideShareNotifications').add({
          'contactName': contact['name'] ?? 'Contact',
          'contactPhone': contact['phone'] ?? '',
          'shareCode': shareCode,
          'bookingId': bookingId,
          'shareUrl': 'https://taxidrive.org/track-share.html?code=$shareCode&booking=$bookingId',
          'notifiedAt': FieldValue.serverTimestamp(),
          'notificationMethod': 'sms',
        });

        debugPrint('📱 Notification envoyée à ${contact['name']} (${contact['phone']})');
      } catch (error) {
        debugPrint('❌ Erreur notification ${contact['phone']}: $error');
      }
    }
  }

  /// Récupère les informations de partage pour un code donné
  Future<Map<String, dynamic>?> getShareByCode(String shareCode) async {
    try {
      final snapshot = await _firestore
          .collection('rideSharing')
          .where('shareCode', isEqualTo: shareCode.toUpperCase())
          .where('status', isEqualTo: 'active')
          .limit(1)
          .get();

      if (snapshot.docs.isEmpty) {
        return null;
      }

      final shareDoc = snapshot.docs.first;
      final shareData = shareDoc.data();

      // Vérifier si le partage est encore actif
      final now = DateTime.now();
      final activeUntil = (shareData['activeUntil'] as Timestamp?)?.toDate();
      if (activeUntil != null && activeUntil.isBefore(now)) {
        // Désactiver automatiquement
        await shareDoc.reference.update({'status': 'expired'});
        return null;
      }

      return {
        'shareId': shareDoc.id,
        ...shareData,
      };
    } catch (error) {
      debugPrint('❌ Erreur récupération partage: $error');
      return null;
    }
  }

  /// Met à jour la position GPS du trajet partagé (uniquement si le partage est actif).
  Future<void> updateShareLocation({
    required String shareId,
    required double lat,
    required double lng,
  }) async {
    try {
      final doc = await _firestore.collection('rideSharing').doc(shareId).get();
      if (!doc.exists) return;
      final status = doc.data()?['status'] as String?;
      if (status != 'active') return;
      await _firestore.collection('rideSharing').doc(shareId).update({
        'lastLocation': {
          'lat': lat,
          'lng': lng,
        },
        'lastLocationUpdate': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('❌ Erreur mise à jour position: $error');
    }
  }

  /// Désactive un partage de trajet
  Future<void> deactivateShare(String shareId) async {
    try {
      await _firestore.collection('rideSharing').doc(shareId).update({
        'status': 'completed',
        'deactivatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('❌ Erreur désactivation partage: $error');
    }
  }
}
