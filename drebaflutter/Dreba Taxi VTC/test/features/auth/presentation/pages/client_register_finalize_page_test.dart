import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/auth/presentation/pages/client_register_finalize_page.dart';
import 'package:dreba_taxi_vtc/features/auth/presentation/widgets/profile_photo_holder.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../firebase_test_setup.dart' as firebase_setup;

void main() {
  setUpAll(() async {
    await firebase_setup.setupFirebaseForTest();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpFinalize(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ClientRegisterFinalizePage()),
    );
    await tester.pump();
  }

  testWidgets('affiche mot de passe, confirmation et photo optionnelle',
      (tester) async {
    await pumpFinalize(tester);

    expect(find.text('Finaliser'), findsOneWidget);
    expect(find.text('Mot de passe'), findsOneWidget);
    expect(find.text('Confirmer le mot de passe'), findsOneWidget);
    expect(find.text('Photo de profil'), findsOneWidget);
    expect(find.text('Optionnel'), findsOneWidget);
    expect(find.byType(ProfilePhotoHolder), findsOneWidget);
    expect(find.text('Terminer'), findsOneWidget);
    expect(find.text('Passer'), findsNothing);
  });

  testWidgets('refuse deux mots de passe différents', (tester) async {
    await pumpFinalize(tester);

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), 'abcd');
    await tester.enterText(fields.at(1), 'abce');
    await tester.tap(find.text('Terminer'));
    await tester.pump();

    expect(find.text('Les mots de passe ne correspondent pas'), findsOneWidget);
  });

  testWidgets('le holder photo ouvre galerie et appareil', (tester) async {
    await pumpFinalize(tester);

    await tester.ensureVisible(find.byType(ProfilePhotoHolder));
    await tester.tap(find.byType(ProfilePhotoHolder));
    await tester.pumpAndSettle();
    expect(find.text('Galerie'), findsOneWidget);
    expect(find.text('Prendre une photo'), findsOneWidget);
  });
}
