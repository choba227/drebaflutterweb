import 'package:flutter_test/flutter_test.dart';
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
  });
}
