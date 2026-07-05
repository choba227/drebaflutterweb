import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import 'session_service.dart';

/// Historique local des dernières adresses recherchées / sélectionnées (max 3).
class SearchHistoryEntry {
  final String address;
  final double latitude;
  final double longitude;

  const SearchHistoryEntry({
    required this.address,
    required this.latitude,
    required this.longitude,
  });

  Map<String, dynamic> toJson() => {
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
      };

  factory SearchHistoryEntry.fromJson(Map<String, dynamic> json) {
    return SearchHistoryEntry(
      address: json['address'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
    );
  }
}

class SearchHistoryService {
  SearchHistoryService._();

  static const _maxEntries = 3;
  static const _legacyKey = 'dreba_search_history';

  static Future<String> _storageKey() async {
    final clientId = await SessionService.getClientId();
    if (clientId != null && clientId.isNotEmpty) {
      return 'dreba_search_history_$clientId';
    }
    final phone = await SessionService.getClientPhoneE164();
    if (phone != null && phone.isNotEmpty) {
      return 'dreba_search_history_${phone.replaceAll(RegExp(r'\D'), '')}';
    }
    return _legacyKey;
  }

  static Future<List<SearchHistoryEntry>> getRecent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = await _storageKey();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => SearchHistoryEntry.fromJson(e as Map<String, dynamic>))
          .where((e) => e.address.trim().isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('SearchHistoryService.getRecent: $e');
      return [];
    }
  }

  static Future<void> record({
    required String address,
    required double latitude,
    required double longitude,
  }) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = await _storageKey();
      final current = await getRecent();
      final entry = SearchHistoryEntry(
        address: trimmed,
        latitude: latitude,
        longitude: longitude,
      );
      final filtered = current
          .where((e) =>
              e.address.toLowerCase() != trimmed.toLowerCase() ||
              (e.latitude - latitude).abs() > 1e-5 ||
              (e.longitude - longitude).abs() > 1e-5)
          .toList();
      final next = [entry, ...filtered].take(_maxEntries).toList();
      await prefs.setString(
        key,
        jsonEncode(next.map((e) => e.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('SearchHistoryService.record: $e');
    }
  }
}
