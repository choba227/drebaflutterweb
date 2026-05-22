import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

import 'firebase_options.dart';

bool _isNativeMobile() {
  if (kIsWeb) return false;
  return defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
}

bool _hasRequiredOptions(FirebaseOptions options) {
  return options.apiKey.trim().isNotEmpty &&
      options.appId.trim().isNotEmpty &&
      options.messagingSenderId.trim().isNotEmpty &&
      options.projectId.trim().isNotEmpty;
}

/// Initialise Firebase de manière robuste :
/// - Android/iOS : priorité à la config native (google-services / plist).
/// - fallback sur `DefaultFirebaseOptions` si nécessaire.
Future<void> initializeFirebaseApp() async {
  if (Firebase.apps.isNotEmpty) return;

  if (_isNativeMobile()) {
    try {
      await Firebase.initializeApp();
      return;
    } catch (_) {
      // Fallback explicite ci-dessous (options Dart).
    }
  }

  final options = DefaultFirebaseOptions.currentPlatform;
  if (!_hasRequiredOptions(options)) {
    throw FirebaseException(
      plugin: 'firebase_core',
      code: 'invalid-options',
      message:
          'Configuration Firebase incomplète pour cette plateforme. Vérifiez '
          'google-services.json / GoogleService-Info.plist ou les --dart-define FIREBASE_*.',
    );
  }

  await Firebase.initializeApp(options: options);

  // Web : persistance locale désactivée par défaut (cache mémoire) — ne pas appeler
  // enablePersistence(). Android/iOS : optionnel via la propriété `settings`.
  if (_isNativeMobile()) {
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
      );
    } catch (_) {}
  }
}
