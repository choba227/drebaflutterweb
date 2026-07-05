import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Chauffeurs favoris client (pour réactivation « en ligne »).
class ClientFavoriteDriversService {
  ClientFavoriteDriversService._();

  static final _firestore = FirebaseFirestore.instance;

  static Future<List<String>> getFavoriteDriverIds(String clientId) async {
    if (clientId.isEmpty) return [];
    try {
      final doc = await _firestore.collection('clients').doc(clientId).get();
      final raw = doc.data()?['favoriteDriverIds'];
      if (raw is! List) return [];
      return raw.map((e) => e.toString()).where((id) => id.isNotEmpty).toList();
    } catch (e) {
      debugPrint('ClientFavoriteDriversService get: $e');
      return [];
    }
  }

  static Future<bool> isFavorite({
    required String clientId,
    required String driverId,
  }) async {
    final ids = await getFavoriteDriverIds(clientId);
    return ids.contains(driverId);
  }

  static Future<void> addFavorite({
    required String clientId,
    required String driverId,
  }) async {
    if (clientId.isEmpty || driverId.isEmpty) return;
    await _firestore.collection('clients').doc(clientId).set({
      'favoriteDriverIds': FieldValue.arrayUnion([driverId]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> removeFavorite({
    required String clientId,
    required String driverId,
  }) async {
    if (clientId.isEmpty || driverId.isEmpty) return;
    await _firestore.collection('clients').doc(clientId).set({
      'favoriteDriverIds': FieldValue.arrayRemove([driverId]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
