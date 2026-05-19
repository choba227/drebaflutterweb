import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/auth/presentation/pages/client_login_page.dart';
import '../../../../firebase_test_setup.dart' as firebase_setup;

void main() {
  setUpAll(() async {
    await firebase_setup.setupFirebaseForTest();
  });

  group('ClientLoginPage', () {
    testWidgets('affiche le titre Connexion et le sous-titre', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ClientLoginPage(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Connexion'), findsOneWidget);
      expect(find.text('Connectez-vous avec votre numéro'), findsOneWidget);
    });

    testWidgets('affiche les champs Numéro de téléphone et Code PIN', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ClientLoginPage(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Numéro de téléphone'), findsOneWidget);
      expect(find.text('Code PIN'), findsOneWidget);
    });

    testWidgets('affiche le bouton Se connecter et Continuer avec Google', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ClientLoginPage(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Se connecter'), findsOneWidget);
      expect(find.text('Continuer avec Google'), findsOneWidget);
    });
  });
}
