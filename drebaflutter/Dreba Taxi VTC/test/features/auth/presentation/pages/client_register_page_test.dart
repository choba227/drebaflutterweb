import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/auth/presentation/pages/client_register_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../firebase_test_setup.dart' as firebase_setup;

void main() {
  setUpAll(() async {
    await firebase_setup.setupFirebaseForTest();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpRegister(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ClientRegisterPage(initialPhone: '96123456'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('affiche le formulaire d’infos sans mot de passe', (tester) async {
    await pumpRegister(tester);

    expect(find.text('Vos infos'), findsOneWidget);
    expect(find.text('Prénom'), findsOneWidget);
    expect(find.text('Nom'), findsOneWidget);
    expect(find.text('Ajouter un email'), findsOneWidget);
    expect(find.text('Continuer'), findsOneWidget);
    expect(find.byType(RichText), findsWidgets);

    expect(find.text('Mot de passe'), findsNothing);
    expect(find.text('Confirmer'), findsNothing);
    expect(find.text('Confirmer le mot de passe'), findsNothing);
    expect(find.textContaining('Domaines autorisés'), findsNothing);
    expect(find.textContaining('Je ne suis pas un robot'), findsNothing);
    expect(find.text('Code parrain (optionnel)'), findsNothing);
    expect(find.textContaining('Étape 1 sur 2'), findsNothing);
    expect(find.text('Créer un compte'), findsNothing);
    expect(find.textContaining('Inscrivez-vous pour réserver'), findsNothing);
  });

  testWidgets('préremplit le numéro Niger depuis la connexion', (tester) async {
    await pumpRegister(tester);
    expect(find.text('96 12 34 56'), findsWidgets);
  });

  testWidgets('le bouton email révèle le champ avec animation', (tester) async {
    await pumpRegister(tester);

    expect(find.text('Email'), findsNothing);
    await tester.tap(find.text('Ajouter un email'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Ajouter un email'), findsNothing);
  });
}
