import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/utils/locked_price_helper.dart';

void main() {
  group('LockedPriceHelper.clientPayableTotal', () {
    test('ne fusionne pas la régularisation dans le prix course', () {
      expect(
        LockedPriceHelper.clientPayableTotal(
          lockedRideFare: 1500,
          outstandingAmount: 100,
        ),
        1600,
      );
      expect(
        LockedPriceHelper.clientPayableTotal(
          lockedRideFare: 1500,
          outstandingAmount: 0,
          tipAmount: 200,
        ),
        1700,
      );
      expect(
        LockedPriceHelper.clientPayableTotal(
          lockedRideFare: 1500,
          outstandingAmount: 300,
          tipAmount: 100,
        ),
        1900,
      );
    });

    test('ignore les montants négatifs', () {
      expect(
        LockedPriceHelper.clientPayableTotal(
          lockedRideFare: -10,
          outstandingAmount: -5,
          tipAmount: -1,
        ),
        0,
      );
    });
  });
}
