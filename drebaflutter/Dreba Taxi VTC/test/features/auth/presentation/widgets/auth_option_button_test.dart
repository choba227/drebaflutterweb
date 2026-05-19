import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/auth/presentation/widgets/auth_option_button.dart';

void main() {
  group('AuthOptionButton', () {
    testWidgets('affiche le label et appelle onPressed au tap', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AuthOptionButton(
              label: 'Continuer avec Google',
              icon: Icons.g_mobiledata,
              onPressed: () => tapped = true,
            ),
          ),
        ),
      );

      expect(find.text('Continuer avec Google'), findsOneWidget);
      await tester.tap(find.text('Continuer avec Google'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('affiche un Icon avec la couleur par défaut', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AuthOptionButton(
              label: 'SMS',
              icon: Icons.sms,
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.sms), findsOneWidget);
    });
  });
}
