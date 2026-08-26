import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Firebase options.
///
/// Ce fichier remplace le fichier généré par `flutterfire configure` quand il
/// n’est pas présent dans le repo (ex: secrets non commit).
///
/// Les valeurs sont injectables via `--dart-define` (recommandé) :
/// - `FIREBASE_*_API_KEY`
/// - `FIREBASE_*_APP_ID`
/// - `FIREBASE_*_MESSAGING_SENDER_ID`
/// - `FIREBASE_*_PROJECT_ID`
/// - `FIREBASE_*_STORAGE_BUCKET`
/// - `FIREBASE_*_AUTH_DOMAIN` (web)
/// - `FIREBASE_*_MEASUREMENT_ID` (web, optionnel)
class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        return linux;
      default:
        return android;
    }
  }

  static FirebaseOptions get android => const FirebaseOptions(
        // Fallback natif projet testvtc-3ba2b pour éviter une release sans
        // --dart-define qui casse Auth/Firestore en production.
        apiKey: String.fromEnvironment(
          'FIREBASE_ANDROID_API_KEY',
          defaultValue: 'AIzaSyBavvSTTFFCODF8_YLVVsfKaXgJXhbv3PA',
        ),
        appId: String.fromEnvironment(
          'FIREBASE_ANDROID_APP_ID',
          defaultValue: '1:586452104652:android:6c8bcb301b5374c9915969',
        ),
        messagingSenderId: String.fromEnvironment(
          'FIREBASE_ANDROID_MESSAGING_SENDER_ID',
          defaultValue: '586452104652',
        ),
        projectId: String.fromEnvironment(
          'FIREBASE_ANDROID_PROJECT_ID',
          defaultValue: 'testvtc-3ba2b',
        ),
        storageBucket: String.fromEnvironment(
          'FIREBASE_ANDROID_STORAGE_BUCKET',
          defaultValue: 'testvtc-3ba2b.firebasestorage.app',
        ),
      );

  static FirebaseOptions get ios => const FirebaseOptions(
        apiKey:
            String.fromEnvironment('FIREBASE_IOS_API_KEY', defaultValue: ''),
        appId: String.fromEnvironment('FIREBASE_IOS_APP_ID', defaultValue: ''),
        messagingSenderId: String.fromEnvironment(
            'FIREBASE_IOS_MESSAGING_SENDER_ID',
            defaultValue: ''),
        projectId:
            String.fromEnvironment('FIREBASE_IOS_PROJECT_ID', defaultValue: ''),
        storageBucket: String.fromEnvironment('FIREBASE_IOS_STORAGE_BUCKET',
            defaultValue: ''),
        iosBundleId:
            String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID', defaultValue: ''),
      );

  static FirebaseOptions get web => const FirebaseOptions(
        apiKey: String.fromEnvironment(
          'FIREBASE_WEB_API_KEY',
          // Clé Identity Toolkit du projet (getProjectConfig OK).
          // L’ancienne AIzaSyD0FvBU… est restreinte par HTTP referrer : le
          // handler Google (__/auth/handler) reçoit 403 → « requested action is invalid ».
          defaultValue: 'AIzaSyBavvSTTFFCODF8_YLVVsfKaXgJXhbv3PA',
        ),
        appId: String.fromEnvironment(
          'FIREBASE_WEB_APP_ID',
          defaultValue: '1:586452104652:web:acb46256f960a898915969',
        ),
        messagingSenderId: String.fromEnvironment(
          'FIREBASE_WEB_MESSAGING_SENDER_ID',
          defaultValue: '586452104652',
        ),
        projectId: String.fromEnvironment(
          'FIREBASE_WEB_PROJECT_ID',
          defaultValue: 'testvtc-3ba2b',
        ),
        storageBucket: String.fromEnvironment(
          'FIREBASE_WEB_STORAGE_BUCKET',
          defaultValue: 'testvtc-3ba2b.firebasestorage.app',
        ),
        authDomain: String.fromEnvironment(
          'FIREBASE_WEB_AUTH_DOMAIN',
          defaultValue: 'testvtc-3ba2b.firebaseapp.com',
        ),
        measurementId: String.fromEnvironment(
          'FIREBASE_WEB_MEASUREMENT_ID',
          defaultValue: 'G-NWS7C0M0F2',
        ),
      );

  // Desktop (souvent inutilisé) — valeurs injectables si nécessaire.
  static FirebaseOptions get macos => const FirebaseOptions(
        apiKey:
            String.fromEnvironment('FIREBASE_MACOS_API_KEY', defaultValue: ''),
        appId:
            String.fromEnvironment('FIREBASE_MACOS_APP_ID', defaultValue: ''),
        messagingSenderId: String.fromEnvironment(
            'FIREBASE_MACOS_MESSAGING_SENDER_ID',
            defaultValue: ''),
        projectId: String.fromEnvironment('FIREBASE_MACOS_PROJECT_ID',
            defaultValue: ''),
        storageBucket: String.fromEnvironment('FIREBASE_MACOS_STORAGE_BUCKET',
            defaultValue: ''),
        iosBundleId: String.fromEnvironment('FIREBASE_MACOS_BUNDLE_ID',
            defaultValue: ''),
      );

  static FirebaseOptions get windows => const FirebaseOptions(
        apiKey: String.fromEnvironment('FIREBASE_WINDOWS_API_KEY',
            defaultValue: ''),
        appId:
            String.fromEnvironment('FIREBASE_WINDOWS_APP_ID', defaultValue: ''),
        messagingSenderId: String.fromEnvironment(
            'FIREBASE_WINDOWS_MESSAGING_SENDER_ID',
            defaultValue: ''),
        projectId: String.fromEnvironment('FIREBASE_WINDOWS_PROJECT_ID',
            defaultValue: ''),
        storageBucket: String.fromEnvironment('FIREBASE_WINDOWS_STORAGE_BUCKET',
            defaultValue: ''),
      );

  static FirebaseOptions get linux => const FirebaseOptions(
        apiKey:
            String.fromEnvironment('FIREBASE_LINUX_API_KEY', defaultValue: ''),
        appId:
            String.fromEnvironment('FIREBASE_LINUX_APP_ID', defaultValue: ''),
        messagingSenderId: String.fromEnvironment(
            'FIREBASE_LINUX_MESSAGING_SENDER_ID',
            defaultValue: ''),
        projectId: String.fromEnvironment('FIREBASE_LINUX_PROJECT_ID',
            defaultValue: ''),
        storageBucket: String.fromEnvironment('FIREBASE_LINUX_STORAGE_BUCKET',
            defaultValue: ''),
      );
}
