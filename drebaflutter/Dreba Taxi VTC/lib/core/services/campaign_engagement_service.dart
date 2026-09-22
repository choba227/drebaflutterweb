import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ouvertures / dismiss des campagnes admin (stats dashboard).
class CampaignEngagementService {
  CampaignEngagementService._();

  static const _dismissPrefix = 'dreba_campaign_dismissed_';

  static Future<bool> wasDismissed(String campaignId) async {
    if (campaignId.trim().isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('$_dismissPrefix$campaignId') == true;
  }

  static Future<void> markDismissed(String campaignId) async {
    if (campaignId.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_dismissPrefix$campaignId', true);
  }

  static Future<void> recordOpen({
    required String campaignId,
    String? recipientKey,
    bool clicked = false,
  }) async {
    final id = campaignId.trim();
    if (id.isEmpty) return;
    try {
      final db = FirebaseFirestore.instance;
      final campaignRef = db.collection('messagingCampaigns').doc(id);
      await campaignRef.update({
        (clicked ? 'stats.clicked' : 'stats.opened'): FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      final key = (recipientKey ?? '').trim();
      if (key.isNotEmpty) {
        await campaignRef.collection('recipients').doc(key).set({
          'openedAt': FieldValue.serverTimestamp(),
          if (clicked) 'clickedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (_) {}
  }
}
