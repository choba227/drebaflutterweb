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
      expect(
        find.text('Entrez votre numéro et votre mot de passe pour continuer'),
        findsOneWidget,
      );
    });

    testWidgets(
        'affiche le champ Mot de passe en même temps que le numéro '
        '(sans étape intermédiaire)', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ClientLoginPage(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Mot de passe'), findsOneWidget);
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

    testWidgets('affiche le lien Pas de compte ? S\'inscrire', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ClientLoginPage(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        find.textContaining('Pas de compte ?', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('S\'inscrire', findRichText: true),
        findsOneWidget,
      );
    });
  });
}
