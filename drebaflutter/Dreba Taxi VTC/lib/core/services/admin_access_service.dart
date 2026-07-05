import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'session_service.dart';

/// Vérifie si l'utilisateur connecté peut accéder à l'admin in-app.
class AdminAccessService {
  AdminAccessService._();

  static final _firestore = FirebaseFirestore.instance;

  static Future<bool> currentUserIsAdmin() async {
    try {
      final doc =
          await _firestore.collection('adminSettings').doc('access').get();
      final data = doc.data() ?? {};
      final phones = (data['operatorPhones'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          [];
      final clientPhone = await SessionService.getClientPhoneE164();
      final driverPhone = await SessionService.getDriverPhoneE164();
      if (clientPhone != null && phones.contains(clientPhone)) return true;
      if (driverPhone != null && phones.contains(driverPhone)) return true;
      return data['openToAllOperators'] == true;
    } catch (e) {
      debugPrint('AdminAccessService: $e');
      return false;
    }
  }
}
