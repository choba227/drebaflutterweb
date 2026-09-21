import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/auth/presentation/widgets/auth_step_indicator.dart';
import 'package:dreba_taxi_vtc/features/auth/presentation/widgets/profile_photo_holder.dart';

void main() {
  testWidgets('AuthStepIndicator expose l’étape courante', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AuthStepIndicator(currentStep: 2)),
      ),
    );
    expect(find.bySemanticsLabel('Étape 3 sur 3'), findsOneWidget);
  });

  testWidgets('ProfilePhotoHolder affiche le holder rond et le badge caméra',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ProfilePhotoHolder(
              onTap: () => tapped = true,
            ),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.person), findsOneWidget);
    expect(find.byIcon(Icons.camera_alt), findsOneWidget);

    await tester.tap(find.byType(ProfilePhotoHolder));
    await tester.pump();
    expect(tapped, isTrue);
  });
}
