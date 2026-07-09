import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'firestore_service.dart';

/// Notifie les clients quand un chauffeur favori passe en ligne.
class FavoriteDriverNotificationService {
  FavoriteDriverNotificationService._();

  static final _firestore = FirebaseFirestore.instance;
  static final _firestoreService = FirestoreService();
  static const _cooldownHours = 24;

  static Future<void> notifyClientsDriverWentOnline({
    required String driverId,
    required String driverName,
  }) async {
    if (driverId.isEmpty) return;
    try {
      final clientsSnap = await _firestore
          .collection('clients')
          .where('favoriteDriverIds', arrayContains: driverId)
          .limit(50)
          .get();
      if (clientsSnap.docs.isEmpty) return;

      final since = DateTime.now().subtract(
        const Duration(hours: _cooldownHours),
      );
      for (final doc in clientsSnap.docs) {
        final clientId = doc.id;
        final data = doc.data();
        final lastKey = 'lastFavoriteDriverOnlineNotif_$driverId';
        final lastTs = (data[lastKey] as Timestamp?)?.toDate();
        if (lastTs != null && lastTs.isAfter(since)) continue;

        final phoneE164 = _phoneE164FromClientData(data, clientId);
        if (phoneE164 == null) continue;

        await _firestoreService.addClientNotification(
          clientPhoneE164: phoneE164,
          clientId: clientId,
          title: '$driverName est en ligne',
          message:
              'Votre chauffeur favori est disponible. Réservez une course en un clic.',
          type: 'favorite_driver_online',
          screen: 'client_bookings',
          notificationUid: 'favorite_driver_online:$driverId:$clientId',
        );
        await doc.reference.set({
          lastKey: FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('FavoriteDriverNotificationService: $e');
    }
  }

  static String? _phoneE164FromClientData(
    Map<String, dynamic> data,
    String clientId,
  ) {
    final phone = data['phone']?.toString().trim();
    if (phone != null && phone.isNotEmpty) {
      if (phone.startsWith('+')) return phone;
      final digits = phone.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 8) return '+227$digits';
    }
    if (RegExp(r'^\d{8}$').hasMatch(clientId)) {
      return '+227$clientId';
    }
    return null;
  }
}
