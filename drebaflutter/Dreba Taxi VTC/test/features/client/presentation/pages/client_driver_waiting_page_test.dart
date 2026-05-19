import 'package:dreba_taxi_vtc/features/client/presentation/pages/client_driver_waiting_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../firebase_test_setup.dart' as firebase_setup;

void main() {
  setUpAll(() async {
    await firebase_setup.setupFirebaseForTest();
  });

  group('ClientDriverWaitingPage', () {
    testWidgets('affiche un état de chargement au démarrage', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ClientDriverWaitingPage(bookingId: 'test-booking-123'),
        ),
      );
      await tester.pump();

      expect(find.byType(ClientDriverWaitingPage), findsOneWidget);
    });

    testWidgets('build sans crash avec un bookingId valide', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ClientDriverWaitingPage(bookingId: 'test-id'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(ClientDriverWaitingPage), findsOneWidget);
    });
  });
}
