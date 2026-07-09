import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'app_analytics_service.dart';
import 'firestore_service.dart';

/// Campagnes push ciblées (quartier, aéroport, réactivation).
class GrowthCampaignService {
  GrowthCampaignService._();

  static final _firestore = FirebaseFirestore.instance;
  static final _firestoreService = FirestoreService();

  /// Vérifie les campagnes actives pour un client (appel au chargement dashboard).
  static Future<void> deliverEligibleCampaigns({
    required String clientId,
    String? clientPhone,
    String? lastNeighborhood,
    bool hasAirportHistory = false,
  }) async {
    if (clientId.isEmpty) return;
    try {
      final snap = await _firestore
          .collection('growthCampaigns')
          .where('status', isEqualTo: 'active')
          .limit(10)
          .get();
      if (snap.docs.isEmpty) return;

      for (final doc in snap.docs) {
        final data = doc.data();
        final audience = data['audience']?.toString() ?? 'all';
        if (!_matchesAudience(
          audience: audience,
          neighborhood: lastNeighborhood,
          hasAirportHistory: hasAirportHistory,
          data: data,
        )) {
          continue;
        }

        final deliveredKey = 'campaignDelivered_${doc.id}';
        final clientDoc = await _firestore
            .collection('clients')
            .doc(clientId)
            .get();
        final delivered = clientDoc.data()?[deliveredKey];
        if (delivered != null) continue;

        final title = data['title']?.toString() ?? 'Taxi Dreba';
        final body = data['body']?.toString() ?? '';
        if (body.isEmpty) continue;

        final phoneKey = clientPhone?.trim().isNotEmpty == true
            ? clientPhone!.trim()
            : await _resolvePhoneE164(clientId);
        if (phoneKey == null) continue;

        await _firestoreService.addClientNotification(
          clientPhoneE164: phoneKey,
          clientId: clientId,
          title: title,
          message: body,
          type: 'promo',
          screen: 'client_bookings',
          notificationUid: 'promo:${doc.id}',
        );
        await _firestore.collection('clients').doc(clientId).set({
          deliveredKey: FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        await AppAnalyticsService.logEvent(
          name: 'growth_campaign_delivered',
          parameters: {'campaign_id': doc.id, 'audience': audience},
        );
      }
    } catch (e) {
      debugPrint('GrowthCampaignService: $e');
    }
  }

  static bool _matchesAudience({
    required String audience,
    required String? neighborhood,
    required bool hasAirportHistory,
    required Map<String, dynamic> data,
  }) {
    switch (audience) {
      case 'all':
        return true;
      case 'airport':
        return hasAirportHistory;
      case 'neighborhood':
        final target = data['neighborhood']?.toString().toLowerCase() ?? '';
        if (target.isEmpty || neighborhood == null) return false;
        return neighborhood.toLowerCase().contains(target);
      case 'reactivation':
        return true;
      default:
        return false;
    }
  }

  static Future<String?> _resolvePhoneE164(String clientId) async {
    try {
      final doc = await _firestore.collection('clients').doc(clientId).get();
      final phone = doc.data()?['phone']?.toString().trim();
      if (phone != null && phone.isNotEmpty) {
        if (phone.startsWith('+')) return phone;
        final digits = phone.replaceAll(RegExp(r'\D'), '');
        if (digits.length >= 8) return '+227$digits';
      }
      if (RegExp(r'^\d{8}$').hasMatch(clientId)) return '+227$clientId';
    } catch (_) {}
    return null;
  }
}
