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

    test('commissionOnAmountSync uses cached default percent', () {
      final sync = PricingService.commissionOnAmountSync(1000);
      final expected = 1000 * (PricingService.commissionPercentCached / 100);
      expect(sync, expected);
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
}
