import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/models/pricing_config_model.dart';
import 'package:dreba_taxi_vtc/core/services/pricing_service.dart';

void main() {
  group('PricingService commission helpers', () {
    test('commissionOnAmountWithPercent calculates correctly', () {
      expect(
        PricingService.commissionOnAmountWithPercent(10000, 20),
        2000,
      );
      expect(PricingService.commissionOnAmountWithPercent(0, 20), 0);
      expect(PricingService.commissionOnAmountWithPercent(5000, 0), 0);
    });

    test('commissionOnAmountSync uses Simple 15% when category is unknown', () {
      expect(PricingService.commissionOnAmountSync(1000), 150);
      expect(PricingService.commissionPercentForCategory(null), 15);
      expect(PricingService.commissionPercentForCategory(''), 15);
      expect(PricingService.commissionPercentForCategory('inconnu'), 15);
    });

    test('commission percent is 15% for simple and standard, 20% for VIP', () {
      expect(PricingService.commissionPercentForCategory('simple'), 15);
      expect(PricingService.commissionPercentForCategory('SIMPLE'), 15);
      expect(PricingService.commissionPercentForCategory('standard'), 15);
      expect(PricingService.commissionPercentForCategory('vip'), 20);
      expect(PricingService.commissionPercentForCategory('VIP'), 20);
    });

    test('commissionOnAmountForCategorySync applies category rates', () {
      expect(
        PricingService.commissionOnAmountForCategorySync(10000, 'simple'),
        1500,
      );
      expect(
        PricingService.commissionOnAmountForCategorySync(10000, 'standard'),
        1500,
      );
      expect(
        PricingService.commissionOnAmountForCategorySync(10000, 'vip'),
        2000,
      );
    });

    test('categoryFromBookingFields prefers taxiCategory', () {
      expect(
        PricingService.categoryFromBookingFields(
          taxiCategory: 'vip',
          serviceType: 'simple',
        ),
        'vip',
      );
      expect(
        PricingService.categoryFromBookingFields(
          taxiCategory: null,
          serviceType: 'STANDARD',
        ),
        'standard',
      );
    });
  });

  group('PricingConfig commissionPercentForCategory', () {
    test('uses per-category fields with defaults', () {
      const config = PricingConfig();
      expect(config.commissionPercentForCategory('simple'), 15);
      expect(config.commissionPercentForCategory('standard'), 15);
      expect(config.commissionPercentForCategory('vip'), 20);
      expect(config.commissionPercentForCategory(null), 15);
      expect(config.commissionPercentForCategory('autre'), 15);
    });

    test('fromFirestore reads category overrides', () {
      final config = PricingConfig.fromFirestore({
        'commissionPercent': 20,
        'commissionPercentSimple': 12,
        'commissionPercentStandard': 14,
        'commissionPercentVip': 22,
      });
      expect(config.commissionPercentForCategory('simple'), 12);
      expect(config.commissionPercentForCategory('standard'), 14);
      expect(config.commissionPercentForCategory('vip'), 22);
    });
  });

  group('PricingService barème Niamey D', () {
    test('5 km jour hors aéroport', () async {
      final simple = await PricingService.calculatePrice(
        distanceKm: 5,
        durationMinutes: 15,
        serviceCategory: 'simple',
        rideDateTime: DateTime(2026, 9, 21, 12),
      );
      final standard = await PricingService.calculatePrice(
        distanceKm: 5,
        durationMinutes: 15,
        serviceCategory: 'standard',
        rideDateTime: DateTime(2026, 9, 21, 12),
      );
      final vip = await PricingService.calculatePrice(
        distanceKm: 5,
        durationMinutes: 15,
        serviceCategory: 'vip',
        rideDateTime: DateTime(2026, 9, 21, 12),
      );

      expect(simple.baseFare, 400);
      expect(simple.finalPrice, 1150);
      expect(standard.baseFare, 700);
      expect(standard.finalPrice, 1950);
      expect(vip.baseFare, 1500);
      expect(vip.finalPrice, 4500);
    });

    test('10 km Simple = 1900', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 10,
        durationMinutes: 25,
        serviceCategory: 'simple',
        rideDateTime: DateTime(2026, 9, 21, 14),
      );
      expect(result.finalPrice, 1900);
    });

    test('nuit +25% sur Simple 5 km', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 5,
        durationMinutes: 15,
        serviceCategory: 'simple',
        rideDateTime: DateTime(2026, 9, 21, 2), // 02h
      );
      // 1150 * 1.25 = 1437.5 → arrondi 1450
      expect(result.finalPrice, 1450);
    });

    test('aéroport ajoute 1000 FCFA', () async {
      final result = await PricingService.calculatePrice(
        distanceKm: 5,
        durationMinutes: 15,
        serviceCategory: 'simple',
        isAirportTrip: true,
        rideDateTime: DateTime(2026, 9, 21, 12),
      );
      expect(result.finalPrice, 2150);
    });
  });
}
