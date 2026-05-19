import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/utils/price_rounding_helper.dart';

void main() {
  group('PriceRoundingHelper', () {
    test('roundRidePrice arrondit au multiple de 50 le plus proche', () {
      expect(PriceRoundingHelper.roundRidePrice(1398), 1400);
      expect(PriceRoundingHelper.roundRidePrice(5430), 5450);
      expect(PriceRoundingHelper.roundRidePrice(2100), 2100);
      expect(PriceRoundingHelper.roundRidePrice(1425), 1450);
      expect(PriceRoundingHelper.roundRidePrice(1424), 1400);
    });

    test('roundRidePrice retourne 0 pour valeurs invalides', () {
      expect(PriceRoundingHelper.roundRidePrice(double.nan), 0);
      expect(PriceRoundingHelper.roundRidePrice(double.infinity), 0);
      expect(PriceRoundingHelper.roundRidePrice(-100), 0);
    });

    test('roundRidePriceAsInt retourne un int arrondi', () {
      expect(PriceRoundingHelper.roundRidePriceAsInt(1398), 1400);
      // 5430.3 arrondi au multiple de 50 → 5450, puis en int → 5450
      expect(PriceRoundingHelper.roundRidePriceAsInt(5430.3), 5450);
    });
  });
}
