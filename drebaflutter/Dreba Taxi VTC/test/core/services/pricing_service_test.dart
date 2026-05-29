import 'package:dreba_taxi_vtc/core/services/pricing_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../firebase_test_setup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await setupFirebaseForTest();
  });

  setUp(() {
    PricingService.invalidateCache();
  });

  group('PricingService - mode seul uniquement', () {
    test('tarif standard jour (x2)', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideDateTime: DateTime(2026, 1, 1, 10, 0),
      );

      expect(result.finalPrice, 2200);
    });

    test('ancien rideMode normal est ignoré (même tarif solo)', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideMode: 'normal',
        rideDateTime: DateTime(2026, 1, 1, 10, 0),
      );

      expect(result.finalPrice, 2200);
    });

    test('majoration nuit 00h-05h +30%', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideDateTime: DateTime(2026, 1, 1, 2, 0),
      );

      expect(result.finalPrice, 2900);
    });

    test('hors plage nuit à 05h30', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideDateTime: DateTime(2026, 1, 1, 5, 30),
      );

      expect(result.finalPrice, 2200);
    });

    test('aeroport +1000 FCFA apres x2', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        isAirportTrip: true,
        rideDateTime: DateTime(2026, 1, 1, 10, 0),
      );

      expect(result.finalPrice, 3200);
    });
  });
}
