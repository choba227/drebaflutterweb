import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../models/growth_config_model.dart';
import 'app_analytics_service.dart';

/// Config remote (A/B) : seuil wallet chauffeur, délai annulation gratuite, etc.
class GrowthConfigService {
  GrowthConfigService._();

  static const _docPath = 'appSettings/growth';
  static GrowthConfig _config = const GrowthConfig();
  static DateTime? _cacheTime;
  static const _cacheDuration = Duration(minutes: 5);

  static GrowthConfig get config => _config;

  static Future<void> initialize() async {
    await refresh();
  }

  static Future<GrowthConfig> refresh() async {
    if (_cacheTime != null &&
        DateTime.now().difference(_cacheTime!) < _cacheDuration) {
      return _config;
    }
    if (FirebaseAuth.instance.currentUser == null) return _config;
    try {
      final doc = await FirebaseFirestore.instance.doc(_docPath).get();
      _config = GrowthConfig.fromMap(doc.data());
      _cacheTime = DateTime.now();
      await AppAnalyticsService.setUserProperty(
        'growth_experiment',
        _config.experimentVariant,
      );
    } catch (e) {
      debugPrint('GrowthConfigService: $e');
    }
    return _config;
  }

  static void invalidateCache() => _cacheTime = null;
}
