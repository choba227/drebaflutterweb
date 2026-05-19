import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Bannière publicitaire contrôlée par l'admin.
class AppBanner {
  final String id;
  final String title;
  final String? imageUrl;
  final String? videoUrl;
  final String? redirectUrl;
  final int priority;
  final String period; // 'week' | 'month'
  final int displayDelaySeconds;
  final int views;
  final int clicks;
  final bool active;
  final DateTime? startDate;
  final DateTime? endDate;

  AppBanner({
    required this.id,
    required this.title,
    this.imageUrl,
    this.videoUrl,
    this.redirectUrl,
    this.priority = 0,
    this.period = 'month',
    this.displayDelaySeconds = 0,
    this.views = 0,
    this.clicks = 0,
    this.active = true,
    this.startDate,
    this.endDate,
  });

  factory AppBanner.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    return AppBanner(
      id: doc.id,
      title: d['title']?.toString() ?? '',
      imageUrl: d['imageUrl']?.toString(),
      videoUrl: d['videoUrl']?.toString(),
      redirectUrl: d['redirectUrl']?.toString(),
      priority: (d['priority'] as num?)?.toInt() ?? 0,
      period: d['period']?.toString() ?? 'month',
      displayDelaySeconds: (d['displayDelaySeconds'] as num?)?.toInt() ?? 0,
      views: (d['views'] as num?)?.toInt() ?? 0,
      clicks: (d['clicks'] as num?)?.toInt() ?? 0,
      active: d['active'] as bool? ?? true,
      startDate: (d['startDate'] as Timestamp?)?.toDate(),
      endDate: (d['endDate'] as Timestamp?)?.toDate(),
    );
  }
}

/// Service des bannières publicitaires (collection appBanners).
class BannerService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<List<AppBanner>> watchActiveBanners() {
    return _firestore
        .collection('appBanners')
        .where('active', isEqualTo: true)
        .limit(10)
        .snapshots()
        .map((snap) {
      final now = DateTime.now();
      final list = snap.docs
          .map((doc) => AppBanner.fromFirestore(doc))
          .where((b) {
            if (b.startDate != null && now.isBefore(b.startDate!)) return false;
            if (b.endDate != null && now.isAfter(b.endDate!)) return false;
            return true;
          })
          .toList();
      list.sort((a, b) => b.priority.compareTo(a.priority));
      return list;
    });
  }

  Future<void> incrementViews(String bannerId) async {
    try {
      await _firestore.collection('appBanners').doc(bannerId).update({
        'views': FieldValue.increment(1),
      });
    } catch (e) {
      debugPrint('BannerService incrementViews: $e');
    }
  }

  Future<void> incrementClicks(String bannerId) async {
    try {
      await _firestore.collection('appBanners').doc(bannerId).update({
        'clicks': FieldValue.increment(1),
      });
    } catch (e) {
      debugPrint('BannerService incrementClicks: $e');
    }
  }
}
