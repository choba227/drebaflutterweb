import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';

/// Initialise Firebase avec des options factices pour les tests widget/unit.
/// À appeler dans [setUpAll] des tests qui montent des widgets utilisant
/// Firebase (Auth, Firestore, etc.).
/// Utilise les mocks de la platform interface pour éviter l'erreur de canal sur VM.
/// Idempotent : si [DEFAULT] existe déjà (autre fichier de test), on ne fait rien.
Future<void> setupFirebaseForTest() async {
  if (Firebase.apps.isNotEmpty) return;
  setupFirebaseCoreMocks();
  try {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'test-api-key',
        appId: 'test-app-id',
        messagingSenderId: 'test-sender-id',
        projectId: 'test-project-id',
        storageBucket: 'test-storage-bucket',
      ),
    );
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') rethrow;
  }
}
