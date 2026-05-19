import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/driver/presentation/pages/driver_active_ride_page.dart';
import '../../../../firebase_test_setup.dart' as firebase_setup;

void main() {
  setUpAll(() async {
    await firebase_setup.setupFirebaseForTest();
  });

  group('DriverActiveRidePage', () {
    testWidgets('affiche un état de chargement quand booking est null', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: DriverActiveRidePage(bookingId: 'test-booking-456'),
        ),
      );
      await tester.pump();
      expect(find.byType(DriverActiveRidePage), findsOneWidget);
      expect(find.text('Chargement...'), findsOneWidget);
    });

    testWidgets('build sans crash avec un bookingId valide', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: DriverActiveRidePage(bookingId: 'test-id'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(DriverActiveRidePage), findsOneWidget);
    });
  });
}
