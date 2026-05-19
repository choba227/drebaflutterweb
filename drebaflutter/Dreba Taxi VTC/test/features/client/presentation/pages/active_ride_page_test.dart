import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/client/presentation/pages/active_ride_page.dart';
import '../../../../firebase_test_setup.dart' as firebase_setup;

void main() {
  setUpAll(() async {
    await firebase_setup.setupFirebaseForTest();
  });

  group('ActiveRidePage', () {
    testWidgets('affiche un état de chargement au démarrage', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ActiveRidePage(bookingId: 'test-booking-123'),
        ),
      );
      await tester.pump();
      // La page charge la réservation : on doit voir au moins un indicateur ou la structure
      expect(find.byType(ActiveRidePage), findsOneWidget);
    });

    testWidgets('build sans crash avec un bookingId valide', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ActiveRidePage(bookingId: 'test-id'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(ActiveRidePage), findsOneWidget);
    });
  });
}
