import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/auth/presentation/pages/client_login_page.dart';
import 'firebase_test_setup.dart' as firebase_setup;

void main() {
  setUpAll(() async {
    await firebase_setup.setupFirebaseForTest();
  });

  testWidgets('ClientLoginPage affiche un champ et un bouton de connexion', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: const ClientLoginPage(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(ClientLoginPage), findsOneWidget);
    expect(find.text('Connexion'), findsWidgets);
  });
}
