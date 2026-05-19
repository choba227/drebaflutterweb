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

  group('PricingService - mode normal vs mode seul', () {
    test('mode normal garde le bareme actuel', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideMode: 'normal',
        rideDateTime: DateTime(2026, 1, 1, 10, 0),
      );

      expect(result.finalPrice, 1100);
    });

    test('mode seul applique x3 sur le prix normal', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideMode: 'solo',
        rideDateTime: DateTime(2026, 1, 1, 10, 0),
      );

      expect(result.finalPrice, 3300);
    });

    test('mode seul applique la majoration nuit 00h-05h a +30%', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideMode: 'solo',
        rideDateTime: DateTime(2026, 1, 1, 2, 0),
      );

      expect(result.finalPrice, 4300);
    });

    test('mode seul hors plage nuit a 05h30', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideMode: 'solo',
        rideDateTime: DateTime(2026, 1, 1, 5, 30),
      );

      expect(result.finalPrice, 3300);
    });

    test('mode normal garde la plage nuit 00h-06h', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideMode: 'normal',
        rideDateTime: DateTime(2026, 1, 1, 5, 30),
      );

      expect(result.finalPrice, 1300);
    });

    test('mode seul aeroport ajoute 1000 FCFA apres x3', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 3.0,
        durationMinutes: 10,
        serviceCategory: 'standard',
        rideMode: 'solo',
        isAirportTrip: true,
        rideDateTime: DateTime(2026, 1, 1, 10, 0),
      );

      expect(result.finalPrice, 4300);
    });
  });
}
