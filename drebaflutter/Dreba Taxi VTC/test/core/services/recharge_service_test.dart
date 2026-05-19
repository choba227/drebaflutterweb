import 'package:dreba_taxi_vtc/core/services/recharge_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RechargeService.extractTransactionCode', () {
    test('reconnait un code DREBA déjà formaté', () {
      final extraction = RechargeService.extractTransactionCode(
        'DREBA-ABCD-EFGH-IJKL',
        5000,
      );

      expect(extraction, isNotNull);
      expect(extraction!.code, 'DREBA-ABCD-EFGH-IJKL');
      expect(extraction.amount, 5000);
      expect(extraction.confidence, greaterThanOrEqualTo(0.99));
    });

    test('normalise un code DREBA sans tirets', () {
      final extraction = RechargeService.extractTransactionCode(
        'drebaabcdefghijkl',
        10000,
      );

      expect(extraction, isNotNull);
      expect(extraction!.code, 'DREBA-ABCD-EFGH-IJKL');
      expect(extraction.amount, 10000);
    });

    test('garde la compatibilité avec les anciens codes DRB', () {
      final extraction = RechargeService.extractTransactionCode(
        'DRB17689855329506516',
        2000,
      );

      expect(extraction, isNotNull);
      expect(extraction!.code, 'DRB17689855329506516');
      expect(extraction.amount, 2000);
    });
  });
}
