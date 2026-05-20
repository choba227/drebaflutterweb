import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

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
  final Set<String> _countedViews = {};
  final Set<String> _countedClicks = {};

  List<AppBanner> _filterAndSort(Iterable<QueryDocumentSnapshot<Object?>> docs) {
    final now = DateTime.now();
    final list = docs
        .map((doc) => AppBanner.fromFirestore(doc))
        .where((b) {
          if (b.startDate != null && now.isBefore(b.startDate!)) return false;
          if (b.endDate != null && now.isAfter(b.endDate!)) return false;
          return true;
        })
        .toList();
    list.sort((a, b) => b.priority.compareTo(a.priority));
    return list;
  }

  Future<List<AppBanner>> _fetchActiveBannersOnce() async {
    final snap = await _firestore
        .collection('appBanners')
        .where('active', isEqualTo: true)
        .limit(10)
        .get();
    return _filterAndSort(snap.docs);
  }

  /// Sur le web : lecture ponctuelle (évite le bug Firestore JS « Unexpected state »
  /// quand updateDoc et snapshots() tournent en parallèle sur les mêmes docs).
  Stream<List<AppBanner>> watchActiveBanners() async* {
    if (kIsWeb) {
      yield await _fetchActiveBannersOnce();
      return;
    }
    yield* _firestore
        .collection('appBanners')
        .where('active', isEqualTo: true)
        .limit(10)
        .snapshots()
        .map((snap) => _filterAndSort(snap.docs));
  }

  Future<void> incrementViews(String bannerId) async {
    if (kIsWeb) return;
    if (!_countedViews.add(bannerId)) return;
    try {
      await _firestore.collection('appBanners').doc(bannerId).set(
        {'views': FieldValue.increment(1)},
        SetOptions(merge: true),
      );
    } catch (e) {
      _countedViews.remove(bannerId);
      debugPrint('BannerService incrementViews: $e');
    }
  }

  Future<void> incrementClicks(String bannerId) async {
    if (kIsWeb) return;
    if (!_countedClicks.add(bannerId)) return;
    try {
      await _firestore.collection('appBanners').doc(bannerId).set(
        {'clicks': FieldValue.increment(1)},
        SetOptions(merge: true),
      );
    } catch (e) {
      _countedClicks.remove(bannerId);
      debugPrint('BannerService incrementClicks: $e');
    }
  }
}
