import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;

/// Timeout pour éviter que le routeur web reste bloqué sur Firestore/Auth.
Future<T?> guardWebAsync<T>(
  Future<T> future, {
  Duration timeout = const Duration(seconds: 6),
  String? debugLabel,
}) async {
  try {
    return await future.timeout(timeout);
  } on TimeoutException {
    if (debugLabel != null) {
      debugPrint('⏱️ Timeout web: $debugLabel');
    }
    return null;
  } catch (e) {
    if (debugLabel != null) {
      debugPrint('⚠️ Erreur web ($debugLabel): $e');
    }
    return null;
  }
}
