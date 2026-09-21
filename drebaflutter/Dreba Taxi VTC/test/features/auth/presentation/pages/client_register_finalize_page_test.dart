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

  testWidgets('affiche le holder photo optionnel et le bouton passer',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ClientRegisterFinalizePage()),
    );
    await tester.pump();

    expect(find.text('Votre photo'), findsOneWidget);
    expect(find.textContaining('Optionnel'), findsOneWidget);
    expect(find.byType(ProfilePhotoHolder), findsOneWidget);
    expect(find.text('Passer'), findsOneWidget);
    expect(find.text('Continuer'), findsOneWidget);

    await tester.tap(find.byType(ProfilePhotoHolder));
    await tester.pumpAndSettle();
    expect(find.text('Galerie'), findsOneWidget);
    expect(find.text('Prendre une photo'), findsOneWidget);
  });
}
